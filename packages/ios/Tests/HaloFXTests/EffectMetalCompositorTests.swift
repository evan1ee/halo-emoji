import Foundation
import Testing
import HaloFXCore
import HaloFXVisual

#if canImport(Metal)
@Suite("Unified Metal HDR Compositor & Kawase Bloom (Phase 2)")
struct EffectMetalCompositorTests {
    private func sampleCinematicScript(includeBloom: Bool = true, includeShockwave: Bool = true) throws -> EffectScript {
        var passes: [String] = []
        if includeShockwave {
            passes.append("""
            { "kind": "shockwave", "target": "effect", "at": [0.5, 0.5], "radius": 70, "strength": 16, "width": 22, "start": 0, "end": 1.5, "identity": true }
            """)
        }
        if includeBloom {
            passes.append("""
            { "kind": "bloom", "target": "effect", "at": [0.5, 0.5], "radius": 20, "strength": 1.0, "start": 0, "end": 1.5, "identity": false }
            """)
        }
        let json = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "ai.compositor_test",
          "meta": { "name": "Compositor Test", "origin": "ai" },
          "stage": { "backdrop": { "opacity": 0.35, "color": "#0a1024" } },
          "characters": [
            { "id": "hero", "emoji": "⚡", "at": [0.5, 0.5], "scale": 1.2, "start": 0, "duration": 2.0 }
          ],
          "fx": [
            { "fx": "fx.energy.lightning", "at": [0.5, 0.1], "target": { "character": "hero" }, "start": 0.0, "duration": 1.0, "intensity": 1.0 },
            { "fx": "fx.impact.explosion", "at": [0.5, 0.5], "start": 0.0, "duration": 1.0, "intensity": 0.9 }
          ],
          "visual": {
            "passes": [\(passes.joined(separator: ","))]
          }
        }
        """
        let data = try #require(json.data(using: .utf8))
        guard case let .success(def) = EffectRecipeReader.readAny(data) else {
            Issue.record("Failed to parse compositor test recipe")
            throw CancellationError()
        }
        var stage = EffectStage(seed: 42, size: CGSize(width: 390, height: 844))
        def.compose(&stage)
        return stage.script
    }

    @Test("Unified Metal compositor renders emoji + FX + shockwave + HDR bloom deterministically with zero GPU leaks")
    func rendersDeterministicallyWithZeroLeaks() throws {
        let compositor = try #require(EffectGPU().flatMap { EffectMetalCompositor(gpu: $0) }, "Metal compositor unavailable on this host")
        let script = try sampleCinematicScript(includeBloom: true, includeShockwave: true)
        let buffersBefore = compositor.gpu.buffers.outstanding
        let texturesBefore = compositor.gpu.textures.outstanding

        let pixelsA = try #require(compositor.renderPixels(script, at: 0.12, width: 195, height: 422, scale: 0.5))
        let pixelsB = try #require(compositor.renderPixels(script, at: 0.12, width: 195, height: 422, scale: 0.5))

        #expect(pixelsA.count == 195 * 422 * 4)
        #expect(pixelsA == pixelsB, "Unified Metal compositor must be bit-exact deterministic for identical (script, t)")
        let nonZeroAlpha = stride(from: 3, to: pixelsA.count, by: 4).filter { pixelsA[$0] > 0 }.count
        #expect(nonZeroAlpha > 2000, "Rendered scene should contain visible emoji and FX pixels")
        #expect(compositor.gpu.buffers.outstanding == buffersBefore, "Pooled Metal buffers leaked")
        #expect(compositor.gpu.textures.outstanding == texturesBefore, "Pooled Metal textures leaked")
    }

    @Test("HDR Kawase bloom adds measurable luminous energy around emissive cores")
    func hdrBloomAddsGlowEnergy() throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        let script = try sampleCinematicScript(includeBloom: true, includeShockwave: false)
        let withBloom = try #require(compositor.renderPixels(script, at: 0.08, width: 195, height: 422, scale: 0.5, optionalPasses: true))
        let withoutBloom = try #require(compositor.renderPixels(script, at: 0.08, width: 195, height: 422, scale: 0.5, optionalPasses: false))

        let sumRGB: ([UInt8]) -> Int64 = { px in
            var total: Int64 = 0
            for i in stride(from: 0, to: px.count, by: 4) {
                total += Int64(px[i]) + Int64(px[i + 1]) + Int64(px[i + 2])
            }
            return total
        }
        #expect(sumRGB(withBloom) > sumRGB(withoutBloom), "HDR Kawase bloom should increase total luminous halo energy")
    }

    @Test("Ping-pong distortion pass visibly warps scene in Metal without Canvas fallback")
    func distortionPassWarpsScene() throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        let warped = try #require(compositor.renderPixels(try sampleCinematicScript(includeBloom: false, includeShockwave: true),
                                                          at: 0.12, width: 195, height: 422, scale: 0.5))
        let plain = try #require(compositor.renderPixels(try sampleCinematicScript(includeBloom: false, includeShockwave: false),
                                                         at: 0.12, width: 195, height: 422, scale: 0.5))
        #expect(warped != plain, "Shockwave distortion pass must visibly transform the rendered frame")
    }
}
#endif
