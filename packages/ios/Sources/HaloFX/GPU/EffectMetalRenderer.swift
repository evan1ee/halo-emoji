import SwiftUI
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
final class EffectMetalRenderer: @unchecked Sendable {
    let gpu: EffectGPU
    private let over: any MTLRenderPipelineState
    private let additive: any MTLRenderPipelineState
    static let pixelFormat = MTLPixelFormat.bgra8Unorm

    /// The GPU layout of one shape: 64 bytes (two float4 at 16-byte alignment), matching `Shape` in `source`.
    struct Instance {
        var from: SIMD2<Float>
        var to: SIMD2<Float>
        var radius: Float
        var radial: Float
        var pad: SIMD2<Float> = .zero
        var inner: SIMD4<Float>
        var mid: SIMD4<Float>
    }

    static let shared: EffectMetalRenderer? = EffectGPU.shared.flatMap { EffectMetalRenderer(gpu: $0) }

    init?(gpu: EffectGPU) {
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
        self.over = over
        self.additive = additive
    }

    /// Straight (non-premultiplied) sRGB-encoded components; the shader premultiplies after interpolating, as Core Graphics
    /// gradients do.
    static func components(_ stop: EffectSoftShape.Stop) -> SIMD4<Float> {
        let c = stop.color.resolve(in: EnvironmentValues())
        return SIMD4(c.red, c.green, c.blue, c.opacity * Float(stop.alpha))
    }

    static func instances(_ shapes: [EffectSoftShape], offset: CGVector, scale: Double) -> [Instance] {
        shapes.map { shape in
            func point(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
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
            case let .soft(stop, _), let .lens(stop):
                // One colour, alpha through two movable stops: `inner` carries the colour and centre alpha, `mid` the stops.
                let p = shape.fill.profile ?? (0, 0.5, 0, 0.5, 0)
                var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
                let opacity = Double(c.w)
                c.w = Float(p.alpha * opacity)
                return Instance(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 2,
                                inner: c, mid: SIMD4(Float(p.at1), Float(p.alpha1 * opacity), Float(p.at2), Float(p.alpha2 * opacity)))
            }
        }
    }

    /// Encodes `plan` into `target` (cleared to transparent first). Returns the borrowed buffers, to recycle when the command
    /// buffer completes.
    func encode(_ plan: EffectFramePlan, scale: Double, into target: any MTLTexture,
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
            let items = Self.instances(shapes, offset: shaken ? plan.offset : .zero, scale: scale)
            let length = items.count * MemoryLayout<Instance>.stride
            guard let buffer = gpu.buffer(length: length) else { continue }
            items.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress { buffer.contents().copyMemory(from: base, byteCount: length) }
            }
            borrowed.append(buffer)
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setFragmentBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: items.count)
        }
        encoder.endEncoding()
        return borrowed
    }

    /// Renders `plan` offscreen and reads the pixels back (premultiplied RGBA8, row-major). For tests and parity tooling; the
    /// on-screen path encodes into a drawable instead.
    func renderPixels(_ plan: EffectFramePlan, width: Int, height: Int, scale: Double) -> [UInt8]? {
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
    static let source = """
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

    fragment float4 haloSoftFragment(Varying in [[stage_in]], const device Shape *shapes [[buffer(0)]]) {
        Shape s = shapes[in.shape];
        float2 ab = s.to - s.from;
        float h = dot(ab, ab) > 0 ? clamp(dot(in.pixel - s.from, ab) / dot(ab, ab), 0.0, 1.0) : 0.0;
        float d = length(in.pixel - (s.from + ab * h));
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

extension EffectMetalRenderer {
    /// Off until device timing passes the plan's step 4 gate. Launch with `-HaloEffectsMetal` to try it (development builds,
    /// UI tests, the profiling harness).
    static let onScreenEnabled = ProcessInfo.processInfo.arguments.contains("-HaloEffectsMetal")
}
#endif
