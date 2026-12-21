import Foundation
import Testing
@testable import HaloFXCore

/// Capability C6, depth (`modifiers.depth`): drawn from its own stream, so the spatial draws and every recipe without it
/// are unchanged; near particles are larger, faster and opaque, far ones smaller, slower and dimmer, and drawn behind.
@Suite("Depth")
struct EffectDepthTests {
    static func recipe(depth: Any?) throws -> EffectRecipeV5 {
        var layer: [String: Any] = [
            "shape": "confetti", "layer": "front", "count": 40, "colors": ["#FF8800"],
            "emitter": ["type": "area", "x": [0, 1], "y": [-0.1, 0]], "velocity": ["x": [-20, 20], "y": [80, 120]],
            "timing": ["delay": [0, 0.5], "life": 2], "size": 10,
        ]
        var caps = ["emoji.character", "shape.confetti"]
        if let depth { layer["modifiers"] = ["depth": depth]; caps.append("modifier.depth") }
        let json: [String: Any] = [
            "format": "halo-emoji.recipe", "schema": 5, "id": "test.depth",
            "meta": ["name": "Depth", "category": "reaction", "revision": 1],
            "requires": ["registry": EffectCapabilities.registryRevision, "capabilities": caps, "fallback": "none"],
            "characters": [["id": "hero", "emoji": "✨", "at": [0.5, 0.5]]],
            "visual": ["layers": [layer]],
        ]
        return try EffectRecipeReader.readV5(json: json).get()
    }

    static func front(_ recipe: EffectRecipeV5, seed: UInt64 = 7) -> [EffectScript.Particle] {
        var stage = EffectStage(seed: seed, size: CGSize(width: 390, height: 844))
        recipe.compile(into: &stage)
        return stage.script.front
    }

    @Test("depth changes size, motion and opacity together, and orders far to near")
    func depthScales() throws {
        let deep = Self.front(try Self.recipe(depth: [0, 1]))
        #expect(deep.count == 40)
        let sizes = deep.map(\.size)
        #expect(sizes == sizes.sorted(), "far particles are drawn first")
        #expect((sizes.min() ?? 0) < 10 * 0.6 && (sizes.max() ?? 0) > 10 * 1.4)
        for p in deep {
            let d = (p.size / 10 - 0.45) / 1.1
            #expect(abs(p.color.opacity - (0.45 + 0.55 * d)) < 1e-9)
        }
    }

    @Test("depth draws its own stream: origins, delays and lives match the layer without depth")
    func ownStream() throws {
        let plain = Self.front(try Self.recipe(depth: nil))
        let deep = Self.front(try Self.recipe(depth: [0, 1]))
        func key(_ p: EffectScript.Particle) -> String { "\(p.origin.x),\(p.origin.y),\(p.delay),\(p.life)" }
        #expect(Set(plain.map(key)) == Set(deep.map(key)))
        #expect(plain.map(\.size).allSatisfy { $0 == 10 })
    }

    @Test("depth is deterministic and follows the seed")
    func deterministic() throws {
        let recipe = try Self.recipe(depth: [0.2, 0.9])
        #expect(Self.front(recipe).map(\.size) == Self.front(recipe).map(\.size))
        #expect(Self.front(recipe).map(\.size) != Self.front(recipe, seed: 8).map(\.size))
    }

    @Test("a depth outside 0…1, or on an interaction layer, is refused")
    func bounds() throws {
        #expect((try? Self.recipe(depth: [0, 1.5])) == nil)
        #expect((try? Self.recipe(depth: 0.5)) != nil)
        let json: [String: Any] = [
            "format": "halo-emoji.recipe", "schema": 5, "id": "test.depth.touch",
            "meta": ["name": "Touch depth", "category": "reaction", "revision": 1],
            "requires": ["registry": EffectCapabilities.registryRevision, "capabilities": ["emoji.character", "shape.spark", "interaction.tap", "modifier.depth"], "fallback": "none"],
            "characters": [["id": "hero", "emoji": "✨", "at": [0.5, 0.5]]],
            "visual": ["layers": []],
            "interaction": [["on": "tap", "layer": [
                "shape": "spark", "layer": "light", "count": 5, "colors": ["#FFFFFF"], "emitter": ["type": "touch"],
                "velocity": ["speed": 50, "angle": [0, 6.28]], "timing": ["delay": 0, "life": 1], "size": 2,
                "modifiers": ["depth": [0, 1]],
            ]]],
        ]
        guard case let .failure(refusal) = EffectRecipeReader.readV5(json: json) else { Issue.record("read"); return }
        #expect(refusal.problems.contains { $0.contains("depth") }, "\(refusal.problems)")
    }
}
