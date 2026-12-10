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
/// The shader is compiled from source at runtime by the OS's Metal compiler (`makeLibrary(source:)`), so this path needs no
/// offline Metal Toolchain. It borrows the shared device, queue, buffers and textures from `EffectGPU` and owns nothing else.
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
        guard let library = try? gpu.device.makeLibrary(source: Self.source, options: nil),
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

    /// Metal Shading Language source, compiled at runtime.
    // l10n:exempt: Metal shader source, not user-facing text
    package static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Shape { float2 from; float2 to; float radius; float radial; float2 pad; float4 inner; float4 mid; };
    struct Varying { float4 position [[position]]; float2 pixel; uint shape [[flat]]; };

    vertex Varying haloSoftVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                  const device Shape *shapes [[buffer(0)]], constant float2 &viewport [[buffer(1)]]) {
        Shape s = shapes[iid];
        float pad = s.radius + 1.5;
        float2 lo = min(s.from, s.to) - pad, hi = max(s.from, s.to) + pad;
        float2 corner = float2(vid & 1 ? hi.x : lo.x, vid & 2 ? hi.y : lo.y);
        Varying out;
        out.position = float4(corner / viewport * float2(2, -2) + float2(-1, 1), 0, 1);
        out.pixel = corner;
        out.shape = iid;
        return out;
    }

    float segment(float2 p, float2 a, float2 b) {
        float2 ab = b - a;
        float h = dot(ab, ab) > 0 ? clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0) : 0.0;
        return length(p - (a + ab * h));
    }

    fragment float4 haloSoftFragment(Varying in [[stage_in]], const device Shape *shapes [[buffer(0)]],
                                     const device float2 *points [[buffer(1)]],
                                     texture2d_array<float> puffs [[texture(0)]]) {
        Shape s = shapes[in.shape];
        if (s.radial > 4.5) {
            // A puff sprite: the pixel turned back by the rotation into the sprite's square, its premultiplied grey light
            // multiplied by the colour, at the colour's alpha.
            constexpr sampler linear(filter::linear, address::clamp_to_zero);
            float2 q = in.pixel - s.from;
            float cr = cos(s.mid.y), sr = sin(s.mid.y);
            float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
            float2 uv = local / max(2 * s.radius, 1e-4) + 0.5;
            float4 t = puffs.sample(linear, uv, uint(s.mid.x));
            return float4(t.rgb * s.inner.rgb * s.inner.a, t.a * s.inner.a);
        }
        float d;
        uint count = uint(s.pad.y);
        if (count > 0 && s.radial > 3.5) {
            // A closed polygon, filled (nonzero and even-odd agree for the simple outlines drawn): signed distance to its
            // edges, negative inside.
            uint first = uint(s.pad.x);
            float2 p = in.pixel, v0 = points[first];
            float nearest = dot(p - v0, p - v0), sign = 1;
            for (uint i = 0, j = count - 1; i < count; j = i, i++) {
                float2 vi = points[first + i], vj = points[first + j];
                float2 e = vj - vi, w = p - vi;
                float2 b = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-8), 0.0, 1.0);
                nearest = min(nearest, dot(b, b));
                bool3 crossing = bool3(p.y >= vi.y, p.y < vj.y, e.x * w.y > e.y * w.x);
                if (all(crossing) || all(!crossing)) { sign = -sign; }
            }
            float coverage = clamp(0.5 - sign * sqrt(nearest), 0.0, 1.0);
            float a = s.inner.a * coverage;
            return float4(s.inner.rgb * a, a);
        }
        if (count > 0) {
            // A polyline: the nearest of its segments, so overlaps fill once, as a stroked path does.
            uint first = uint(s.pad.x);
            d = segment(in.pixel, points[first], points[first]);
            for (uint i = 1; i < count; i++) { d = min(d, segment(in.pixel, points[first + i - 1], points[first + i])); }
        } else {
            d = segment(in.pixel, s.from, s.to);
        }
        float coverage = clamp(s.radius - d + 0.5, 0.0, 1.0);
        float4 c;
        if (s.radial > 2.5) {
            // Night backdrop: from mid.w of the radius out, inner.a, mid.x at 55%, mid.y at 88%, mid.z at the rim and beyond.
            float r0 = s.radius * s.mid.w;
            float t = clamp((d - r0) / max(s.radius - r0, 1e-4), 0.0, 1.0);
            float a = t < 0.55 ? mix(s.inner.a, s.mid.x, t / 0.55)
                    : t < 0.88 ? mix(s.mid.x, s.mid.y, (t - 0.55) / 0.33)
                    : mix(s.mid.y, s.mid.z, (t - 0.88) / 0.12);
            c = float4(s.inner.rgb, a);
        } else if (s.radial > 1.5) {
            // Profile: alpha inner.a at the centre, mid.y at mid.x, mid.w at mid.z, 0 at the rim.
            float t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
            float a = t < s.mid.x ? mix(s.inner.a, s.mid.y, t / max(s.mid.x, 1e-4))
                    : t < s.mid.z ? mix(s.mid.y, s.mid.w, (t - s.mid.x) / max(s.mid.z - s.mid.x, 1e-4))
                    : mix(s.mid.w, 0.0, (t - s.mid.z) / max(1.0 - s.mid.z, 1e-4));
            c = float4(s.inner.rgb, a);
        } else if (s.radial > 0.5) {
            float t = d / max(s.radius, 1e-4);
            float4 outer = float4(s.mid.rgb, 0);
            c = t < 0.5 ? mix(s.inner, s.mid, t * 2) : mix(s.mid, outer, clamp(t * 2 - 1, 0.0, 1.0));
        } else {
            c = s.inner;
        }
        float a = c.a * coverage;
        return float4(c.rgb * a, a);
    }
    """
}

#endif
