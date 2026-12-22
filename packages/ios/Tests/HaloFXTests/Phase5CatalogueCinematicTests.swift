import Foundation
import Testing
import HaloFXCore
import HaloFXLibrary
import HaloFXVisual

@Suite("Phase 5: 34-Effect Cinematic Catalogue Verification & Wire Size Gate")
struct Phase5CatalogueCinematicTests {
    @Test("All 34 upgraded catalogue recipes stay under 128 KB wire limit (W1) and use Phase 1-4 cinematic primitives")
    func all30RecipesUnder128KBAndCinematic() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let libDir = root.appendingPathComponent("recipes/library")

        var cinematicCount = 0
        for id in HaloEmojiCatalogueBook.orderedIDs {
            let fileURL = libDir.appendingPathComponent("\(id).v5.json")
            let rawData = try Data(contentsOf: fileURL)
            #expect(rawData.count < 128 * 1024, "\(id).v5.json is \(rawData.count) bytes (>= 128 KB wire limit W1)")

            let script = EffectScript(effect: id, seed: 42, size: CGSize(width: 390, height: 844), in: .haloEmoji)
            if !script.pointLights.isEmpty && !script.passes.isEmpty {
                cinematicCount += 1
            }
        }
        #expect(cinematicCount == 34, "All 34 official catalogue recipes should have dynamic lighting and shader passes")
    }

    #if canImport(Metal)
    @Test("All 34 upgraded catalogue recipes render deterministically through EffectMetalCompositor with zero GPU leaks")
    func all30RenderOnUnifiedMetalCompositor() throws {
        let compositor = try #require(EffectGPU().flatMap { EffectMetalCompositor(gpu: $0) }, "Metal compositor unavailable on this host")
        let buffersBefore = compositor.gpu.buffers.outstanding
        let texturesBefore = compositor.gpu.textures.outstanding

        for id in HaloEmojiCatalogueBook.orderedIDs {
            let script = EffectScript(effect: id, seed: 7, size: CGSize(width: 390, height: 844), in: .haloEmoji)
            let t = script.posterTime ?? 0.8
            let pxA = try #require(compositor.renderPixels(script, at: t, width: 195, height: 422, scale: 0.5), "\(id) failed to render")
            let pxB = try #require(compositor.renderPixels(script, at: t, width: 195, height: 422, scale: 0.5), "\(id) second render failed")
            #expect(pxA == pxB, "\(id) must be bit-exact deterministic on Metal compositor")
            let visible = stride(from: 3, to: pxA.count, by: 4).filter { pxA[$0] > 10 }.count
            #expect(visible > 200, "\(id) rendered too few visible pixels (\(visible))")
        }

        #expect(compositor.gpu.buffers.outstanding == buffersBefore, "Metal buffer leak across 34-effect sweep")
        #expect(compositor.gpu.textures.outstanding == texturesBefore, "Metal texture leak across 34-effect sweep")
    }
    #endif
}
