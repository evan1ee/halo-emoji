import Foundation
import HaloFXVisual
import Testing

#if canImport(Metal)
import Metal

/// Exact light through the real last pass: what is brighter than the screen keeps its colour, and slow gradients do not band.
@Suite("Highlights that keep their colour", .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
struct EffectHighlightsTests {
    /// The picture the last pass makes of `light`, one row of pixels of linear RGB with full alpha, `rows` times over.
    private func shown(_ light: [SIMD3<Float>], rows: Int = 1) throws -> [SIMD3<Int>] {
        let compositor = try #require(EffectMetalCompositor.shared), device = compositor.gpu.device, width = light.count
        func texture(_ format: MTLPixelFormat) throws -> any MTLTexture {
            let of = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: rows, mipmapped: false)
            (of.usage, of.storageMode) = ([.renderTarget, .shaderRead], .shared)
            return try #require(device.makeTexture(descriptor: of))
        }
        let source = try texture(.rgba32Float), target = try texture(EffectMetalCompositor.outputFormat)
        let all = MTLRegionMake2D(0, 0, width, rows)
        let pixels = (0..<rows).flatMap { _ in light.map { SIMD4<Float>($0, 1) } }
        pixels.withUnsafeBytes { source.replace(region: all, mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: width * 16) }
        let pass = MTLRenderPassDescriptor()
        (pass.colorAttachments[0].texture, pass.colorAttachments[0].storeAction) = (target, .store)
        let commands = try #require(compositor.gpu.queue.makeCommandBuffer()), encoder = try #require(commands.makeRenderCommandEncoder(descriptor: pass))
        var post = EffectMetalCompositor.PostUniforms(texelSize: [1 / Float(width), 1 / Float(rows)])
        encoder.setRenderPipelineState(compositor.toneMapPipeline)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentTexture(source, index: 1)
        encoder.setFragmentBytes(&post, length: MemoryLayout<EffectMetalCompositor.PostUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * rows * 4)
        target.getBytes(&bytes, bytesPerRow: width * 4, from: all, mipmapLevel: 0)
        return stride(from: 0, to: bytes.count, by: 4).map { [Int(bytes[$0 + 2]), Int(bytes[$0 + 1]), Int(bytes[$0])] }
    }

    @Test("an ordinary colour is shown exactly as it is")
    func faithful() throws {
        let colours: [SIMD3<Int>] = [[0, 0, 0], [12, 40, 200], [216, 150, 30], [128, 128, 128], [1, 2, 3], [216, 216, 216]]
        #expect(try shown(colours.map { SIMD3<Float>($0) / 255 }) == colours)
    }

    @Test("hot fire is golden and hot ice is icy, where both used to be white; hot grey is still grey")
    func colour() throws {
        let hot = try shown([[6, 3, 1.4], [1.4, 3, 6], [6, 6, 6]])
        #expect(hot[0].x > 245 && hot[0].y > 215 && hot[0].z < 225 && hot[0].z > 100, "\(hot[0])")
        #expect(hot[1].z > 245 && hot[1].y > 215 && hot[1].x < 225 && hot[1].x > 100, "\(hot[1])")
        #expect(hot[2].min() > 248 && hot[2].max() - hot[2].min() <= 1, "\(hot[2])")
    }

    @Test("more light never makes a channel darker, up to the brightest a half float holds",
          arguments: [[1, 0.5, 0.2], [0.3, 0.6, 1], [1, 0, 0], [1, 0.1, 0.8], [1, 1, 1], [0.9, 1, 0.05]] as [SIMD3<Float>])
    func rising(colour: SIMD3<Float>) throws {
        let light = (0..<96).map { colour * Float(pow(2, Double($0) / 6)) } + [colour * 65504]
        for (a, b) in zip(try shown(light), try shown(light).dropFirst()) {
            #expect(b.x >= a.x - 1 && b.y >= a.y - 1 && b.z >= a.z - 1, "\(a) then \(b)")
        }
    }

    @Test("a gradient slower than one level a pixel is grain around the right value, not bands")
    func gradient() throws {
        let width = 256, rows = 64
        let light = (0..<width).map { SIMD3<Float>(repeating: (20 + 4 * Float($0) / Float(width)) / 255) }
        let picture = try shown(light, rows: rows)
        for x in stride(from: 0, to: width, by: 32) {
            let block = (0..<rows).flatMap { y in (x..<x + 32).map { Double(picture[y * width + $0].x) } }
            let mean = block.reduce(0, +) / Double(block.count), want = 20 + 4 * (Double(x) + 15.5) / Double(width)
            #expect(abs(mean - want) < 0.1, "\(mean), wants \(want)")
        }
    }
}
#endif
