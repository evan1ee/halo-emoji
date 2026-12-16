import Foundation
import Testing
@testable import HaloFXCore

@Suite("Schema 5 recipe-driven visual.text formation")
struct RecipeV5TextTests {
    private struct StubGlyphRasterizer: GlyphRasterizer {
        func rasterize(_ text: String, width: Int, height: Int, maxLines: Int) -> [UInt8]? {
            var pixels = [UInt8](repeating: 0, count: width * height)
            let y0 = height / 4, y1 = (height * 3) / 4
            let x0 = width / 6, x1 = (width * 5) / 6
            for y in y0..<y1 {
                for x in x0..<x1 {
                    pixels[y * width + x] = 255
                }
            }
            return pixels
        }
    }

    @Test("Inline visual.text parameters override shape, spawn, hold, disperse, colors, and additive mode")
    func inlineCustomTextProfile() throws {
        let json: [String: Any] = [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": "test.custom_text",
            "meta": ["name": "Custom Text", "origin": "human"],
            "requires": [
                "registry": EffectCapabilities.registryRevision,
                "capabilities": ["emoji.character", "text.formation"],
                "fallback": "none",
            ],
            "characters": [
                ["id": "hero", "emoji": "🎉", "at": [0.5, 0.5], "scale": 1.1, "start": 0.0, "duration": 2.5],
            ],
            "visual": [
                "text": [
                    "shape": "heart",
                    "spawn": "swirl",
                    "hold": "heartbeat",
                    "disperse": "floatUp",
                    "colors": ["#FF3366", "#FF99BB"],
                    "additive": false,
                    "minBackdrop": 0.42,
                    "position": "bottom",
                    "anchorY": 0.72,
                    "delay": 0.5,
                ],
            ],
        ]
        let recipe = try EffectRecipeReader.readV5(json: json).get()
        let lib = EffectLibrary(definitions: [.recipeV5(recipe, as: recipe.id)])
        let stage = CGSize(width: 390, height: 844)
        let scriptA = EffectScript(effect: recipe.id, seed: 42, size: stage, message: "HI", glyphs: StubGlyphRasterizer(), in: lib)
        let scriptB = EffectScript(effect: recipe.id, seed: 42, size: stage, message: "HI", glyphs: StubGlyphRasterizer(), in: lib)

        #expect(!scriptA.textParticles.isEmpty)
        #expect(scriptA.textAdditive == false)
        #expect(scriptA.backdrop >= 0.42)
        #expect(scriptA.textParticles.allSatisfy { $0.shape == .heart })
        let avgY = scriptA.textParticles.map { Double($0.target.y) }.reduce(0, +) / Double(scriptA.textParticles.count)
        #expect(avgY > Double(stage.height) * 0.58, "Expected bottom-anchored text (avgY=\(avgY))")
        #expect(scriptA.textParticles.allSatisfy { $0.delay >= 0.5 }, "Expected start delay >= 0.5s")
        #expect(scriptA.textParticles.count == scriptB.textParticles.count)
        for (a, b) in zip(scriptA.textParticles, scriptB.textParticles) {
            #expect(a.target == b.target && a.origin == b.origin)
        }
    }

    @Test("Profile borrow + partial override merges cleanly")
    func profileBorrowWithPartialOverride() throws {
        let json: [String: Any] = [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": "test.borrowed_text",
            "meta": ["name": "Borrowed Text", "origin": "human"],
            "requires": [
                "registry": EffectCapabilities.registryRevision,
                "capabilities": ["emoji.character", "text.formation"],
                "fallback": "none",
            ],
            "characters": [
                ["id": "hero", "emoji": "❄️", "at": [0.5, 0.5], "scale": 1.1, "start": 0.0, "duration": 2.5],
            ],
            "visual": [
                "text": [
                    "profile": "fireworks",
                    "shape": "crystal",
                ],
            ],
        ]
        let recipe = try EffectRecipeReader.readV5(json: json).get()
        let lib = EffectLibrary(definitions: [.recipeV5(recipe, as: recipe.id)])
        let script = EffectScript(effect: recipe.id, seed: 7, size: CGSize(width: 390, height: 844), message: "ICE", glyphs: StubGlyphRasterizer(), in: lib)
        #expect(!script.textParticles.isEmpty)
        #expect(script.textParticles.allSatisfy { $0.shape == .crystal })
    }
}
