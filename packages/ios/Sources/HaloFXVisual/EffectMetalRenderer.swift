import SwiftUI
import HaloFXCore
#if canImport(Metal)
import Metal

/// The Metal rasteriser for soft fills ([GPU Implementation Plan](docs/effects/gpu/HALO_GPU_IMPLEMENTATION_PLAN.md) step 4):
/// draws an `EffectFramePlan` as one instanced draw per layer, each shape a quad whose fragment shader evaluates the shape's
/// signed distance: the backdrop, screen flashes, glows, smoke and bokeh with normal blending, then the light layer
/// additively in colour and alpha (`plusLighter`, saturating). The texture is the bottom of the frame exactly as
/// `EffectRenderer` draws it, so the layer composites over the content behind like the Canvas would.
///
/// The shaders live in `Shaders/EffectSoftFill.metal` and are precompiled into `Bundle.module`'s `default.metallib`.
/// It borrows the shared device, queue, buffers and textures from `EffectGPU` and owns nothing else.
///
/// Colour: shapes are drawn into `bgra8Unorm` (a format `CAMetalLayer` accepts) with sRGB-encoded components and blended in that encoding, as Core Graphics
/// does for the Canvas renderer, so the two agree pixel for pixel up to edge antialiasing.
///
/// `@unchecked Sendable` justification: the pipelines are immutable after init and thread-safe to use; per-frame resources
/// come from `EffectGPU`'s locked pools.
package final class EffectMetalRenderer: @unchecked Sendable {
    package let gpu: EffectGPU
    private let over: any MTLRenderPipelineState
    private let additive: any MTLRenderPipelineState
    /// `EffectPuffSprites`, as a texture array the puff fill samples.
    private let puffs: any MTLTexture
    package static let pixelFormat = MTLPixelFormat.bgra8Unorm

    /// The GPU layout of one shape: 64 bytes (two float4 at 16-byte alignment), matching `Shape` in `source`.
    package struct Instance {
        package var from: SIMD2<Float>
        package var to: SIMD2<Float>
        package var radius: Float
        package var radial: Float
        /// A polyline's first point and point count in the frame's point buffer; count 0 for the other shapes.
        package var pad: SIMD2<Float> = .zero
        package var inner: SIMD4<Float>
        package var mid: SIMD4<Float>
    }

    package static let shared: EffectMetalRenderer? = EffectGPU.shared.flatMap { EffectMetalRenderer(gpu: $0) }

    package init?(gpu: EffectGPU) {
        self.gpu = gpu
        guard let library = try? gpu.device.makeDefaultLibrary(bundle: Bundle.module),
              let vertex = library.makeFunction(name: "haloSoftVertex"),
              let fragment = library.makeFunction(name: "haloSoftFragment") else { return nil }
        func pipeline(additive: Bool) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            let attachment = descriptor.colorAttachments[0]
            attachment?.pixelFormat = Self.pixelFormat
            attachment?.isBlendingEnabled = true
            attachment?.rgbBlendOperation = .add
            attachment?.alphaBlendOperation = .add
            attachment?.sourceRGBBlendFactor = .one
            attachment?.sourceAlphaBlendFactor = .one
            attachment?.destinationRGBBlendFactor = additive ? .one : .oneMinusSourceAlpha
            attachment?.destinationAlphaBlendFactor = additive ? .one : .oneMinusSourceAlpha
            return try? gpu.device.makeRenderPipelineState(descriptor: descriptor)
        }
        guard let over = pipeline(additive: false), let additive = pipeline(additive: true) else { return nil }
        let side = EffectPuffSprites.side
        let texture = MTLTextureDescriptor()
        texture.textureType = .type2DArray
        texture.pixelFormat = .rgba8Unorm
        texture.width = side
        texture.height = side
        texture.arrayLength = EffectPuffSprites.count
        texture.usage = .shaderRead
        guard let puffs = gpu.device.makeTexture(descriptor: texture) else { return nil }
        EffectPuffSprites.bytes.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            for layer in 0..<EffectPuffSprites.count {
                puffs.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, slice: layer,
                              withBytes: base + layer * side * side * 4, bytesPerRow: side * 4, bytesPerImage: side * side * 4)
            }
        }
        self.over = over
        self.additive = additive
        self.puffs = puffs
    }

    /// Straight (non-premultiplied) sRGB-encoded components; the shader premultiplies after interpolating, as Core Graphics
    /// gradients do.
    package static func components(_ stop: EffectSoftShape.Stop) -> SIMD4<Float> {
        let c = stop.color.resolve(in: EnvironmentValues())
        return SIMD4(c.red, c.green, c.blue, c.opacity * Float(stop.alpha))
    }

    /// The instances of `shapes`, and the points of their polylines (appended to `points`).
    package static func instances(_ shapes: [EffectSoftShape], offset: CGVector, scale: Double, points: inout [SIMD2<Float>]) -> [Instance] {
        func point(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        return shapes.map { shape in
            if !shape.points.isEmpty, case let .solid(stop) = shape.fill {
                // The quad spans the outline's bounds: `from` and `to` carry the corners. A polygon has no stroke radius.
                let mapped = shape.points.map(point)
                let lo = mapped.reduce(mapped[0]) { pointwiseMin($0, $1) }, hi = mapped.reduce(mapped[0]) { pointwiseMax($0, $1) }
                let c = components(stop)
                var item = Instance(from: lo, to: hi, radius: shape.closed ? 0 : Float(shape.radius * scale),
                                    radial: shape.closed ? 4 : 0, inner: c, mid: c)
                item.pad = SIMD2(Float(points.count), Float(mapped.count))
                points += mapped
                return item
            }
            return instance(shape, point: point, scale: scale)
        }
    }

    private static func instance(_ shape: EffectSoftShape, point: (CGPoint) -> SIMD2<Float>, scale: Double) -> Instance {
        switch shape.fill {
        case let .solid(stop):
            let c = components(stop)
            return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 0, inner: c, mid: c)
        case let .radial(inner, mid):
            return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 1,
                            inner: components(inner), mid: components(mid))
        case let .night(stop):
            // Fixed stops: `inner` carries the colour and the first alpha, `mid` the other three and the start radius.
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            let a = Double(c.w) * stop.alpha
            c.w = Float(a * 0.92)
            return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 3,
                            inner: c, mid: SIMD4(Float(a * 0.64), Float(a * 0.22), Float(a * 0.08), 0.08))
        case let .puff(stop, sprite, rotation):
            // `inner` carries the colour at the stop's alpha, `mid` the sprite layer and the rotation.
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            c.w *= Float(stop.alpha)
            return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 5,
                            inner: c, mid: SIMD4(Float(EffectPuffSprites.layer(sprite)), Float(rotation), 0, 0))
        case let .soft(stop, _), let .lens(stop), let .fade(stop):
            // One colour, alpha through two movable stops: `inner` carries the colour and centre alpha, `mid` the stops.
            let p = shape.fill.profile ?? (0, 0.5, 0, 0.5, 0)
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            let opacity = Double(c.w)
            c.w = Float(p.alpha * opacity)
            return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 2,
                            inner: c, mid: SIMD4(Float(p.at1), Float(p.alpha1 * opacity), Float(p.at2), Float(p.alpha2 * opacity)))
        }
    }

    /// Encodes `plan` into `target` (cleared to transparent first). Returns the borrowed buffers, to recycle when the command
    /// buffer completes.
    package func encode(_ plan: EffectFramePlan, scale: Double, into target: any MTLTexture,
                commandBuffer: any MTLCommandBuffer) -> [any MTLBuffer] {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return [] }
        var viewport = SIMD2<Float>(Float(target.width), Float(target.height))
        encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        var borrowed: [any MTLBuffer] = []
        for (shapes, pipeline, shaken) in [(plan.below, over, false), (plan.back, over, true), (plan.light, additive, true)]
            where !shapes.isEmpty {
            var points: [SIMD2<Float>] = []
            let items = Self.instances(shapes, offset: shaken ? plan.offset : .zero, scale: scale, points: &points)
            if points.isEmpty {
                var none = SIMD2<Float>.zero
                encoder.setFragmentBytes(&none, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            } else {
                let pointBytes = points.count * MemoryLayout<SIMD2<Float>>.stride
                guard let pointBuffer = gpu.buffer(length: pointBytes) else { continue }
                points.withUnsafeBytes { bytes in
                    if let base = bytes.baseAddress { pointBuffer.contents().copyMemory(from: base, byteCount: pointBytes) }
                }
                borrowed.append(pointBuffer)
                encoder.setFragmentBuffer(pointBuffer, offset: 0, index: 1)
            }
            let length = items.count * MemoryLayout<Instance>.stride
            guard let buffer = gpu.buffer(length: length) else { continue }
            items.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress { buffer.contents().copyMemory(from: base, byteCount: length) }
            }
            borrowed.append(buffer)
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setFragmentBuffer(buffer, offset: 0, index: 0)
            encoder.setFragmentTexture(puffs, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: items.count)
        }
        encoder.endEncoding()
        return borrowed
    }

    /// Renders `plan` offscreen and reads the pixels back (premultiplied RGBA8, row-major). For tests and parity tooling; the
    /// on-screen path encodes into a drawable instead.
    package func renderPixels(_ plan: EffectFramePlan, width: Int, height: Int, scale: Double) -> [UInt8]? {
        guard let target = gpu.texture(width: width, height: height, format: Self.pixelFormat, usage: [.renderTarget, .shaderRead]),
              let readback = gpu.device.makeBuffer(length: width * height * 4, options: .storageModeShared),
              let commandBuffer = gpu.queue.makeCommandBuffer() else { return nil }
        defer { gpu.recycle(target) }
        let borrowed = encode(plan, scale: scale, into: target, commandBuffer: commandBuffer)
        guard let blit = commandBuffer.makeBlitCommandEncoder() else { return nil }
        blit.copy(from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: width, height: height, depth: 1), to: readback, destinationOffset: 0,
                  destinationBytesPerRow: width * 4, destinationBytesPerImage: width * height * 4)
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        borrowed.forEach(gpu.recycle)
        guard commandBuffer.status == .completed else { return nil }
        var pixels = Array(UnsafeBufferPointer(start: readback.contents().assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        for index in stride(from: 0, to: pixels.count, by: 4) { pixels.swapAt(index, index + 2) }  // BGRA → RGBA
        return pixels
    }

}

#endif
