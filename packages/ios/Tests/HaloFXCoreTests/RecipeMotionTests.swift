import Foundation
import Testing
@testable import HaloFXCore

@Suite("Recipe motion capabilities (homing, bounce, figureEight, bezier, gust)")
struct RecipeMotionTests {
    private let stage = CGSize(width: 390, height: 844)

    private func makeRecipe(
        id: String,
        capability: String,
        motion: [String: Any],
        gravity: Double? = nil,
        emitter: [String: Any] = ["type": "area", "x": [0.2, 0.8], "y": [0.2, 0.4]],
        velocity: [String: Any] = ["x": [-20, 20], "y": [0, 20]]
    ) -> [String: Any] {
        var layer: [String: Any] = [
            "shape": "spark",
            "layer": "light",
            "count": 8,
            "emitter": emitter,
            "velocity": velocity,
            "colors": ["#FFAA33"],
            "timing": ["delay": [0, 0.2], "life": [1.0, 1.4]],
            "size": [4, 6],
            "motion": motion,
        ]
        if let gravity {
            layer["forces"] = ["gravity": gravity]
        }
        return [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": id,
            "meta": ["name": "Motion Test \(id)", "category": "reaction", "revision": 1, "origin": "human"],
            "requires": [
                "runtime": ">=0.2",
                "registry": EffectCapabilities.registryRevision,
                "capabilities": ["emoji.character", "shape.spark", "audio.space.studio", capability],
                "fallback": "none",
            ],
            "stage": ["space": "studio"],
            "characters": [["id": "hero", "emoji": "✨", "at": [0.5, 0.5]]],
            "visual": ["layers": [layer]],
        ]
    }

    private func compile(_ definition: EffectDefinition, seed: UInt64) -> EffectScript {
        EffectScript(effect: definition.id, seed: seed, size: stage, intensity: .normal,
                     in: EffectLibrary(definitions: [definition]))
    }

    @Test("All five motion capabilities are playable from recipes")
    func capabilitiesArePlayable() {
        for cap in ["motion.homing", "motion.bounce", "motion.figureEight", "motion.bezier", "motion.gust"] {
            #expect(EffectCapabilities.playable.contains(cap), "Expected \(cap) to be recipe-playable on iOS")
        }
    }

    @Test("motion.homing lowers to .homing and reaches target with arc")
    func homingMotion() throws {
        let json = makeRecipe(
            id: "test_homing",
            capability: "motion.homing",
            motion: ["type": "homing", "to": [0.5, 0.2], "arcHeight": 60]
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let script = compile(recipe, seed: 42)
        #expect(script.light.count == 8)
        let scale = min(stage.width, stage.height) / EffectLimits.designWidth
        for p in script.light {
            guard case let .homing(target, arcHeight) = p.motion else {
                Issue.record("Expected .homing motion, got \(String(describing: p.motion))")
                return
            }
            #expect(abs(target.x - stage.width * 0.5) < 0.001)
            #expect(abs(target.y - stage.height * 0.2) < 0.001)
            #expect(abs(arcHeight - 60 * scale) < 0.001)
            let endPos = p.position(at: p.life)
            #expect(abs(endPos.x - target.x) < 0.01)
            #expect(abs(endPos.y - target.y) < 0.01)
        }
    }

    @Test("motion.bounce lowers to .bounce and stays above floor")
    func bounceMotion() throws {
        let json = makeRecipe(
            id: "test_bounce",
            capability: "motion.bounce",
            motion: ["type": "bounce", "floor": 0.88, "restitution": 0.65],
            gravity: 600
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let script = compile(recipe, seed: 7)
        #expect(script.light.count == 8)
        let floorY = stage.height * 0.88
        for p in script.light {
            guard case let .bounce(fY, rest) = p.motion else {
                Issue.record("Expected .bounce motion, got \(String(describing: p.motion))")
                return
            }
            #expect(abs(fY - floorY) < 0.001)
            #expect(abs(rest - 0.65) < 0.001)
            for sampleT in stride(from: 0.0, through: p.life, by: 0.1) {
                #expect(p.position(at: sampleT).y <= floorY + 0.01)
            }
        }
    }

    @Test("motion.figureEight lowers to .figureEight with explicit or default center")
    func figureEightMotion() throws {
        let json = makeRecipe(
            id: "test_fig8",
            capability: "motion.figureEight",
            motion: ["type": "figureEight", "center": [0.5, 0.5], "radiusX": 80, "radiusY": 40, "rate": 2.0]
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let script = compile(recipe, seed: 11)
        #expect(script.light.count == 8)
        let scale = min(stage.width, stage.height) / EffectLimits.designWidth
        for p in script.light {
            guard case let .figureEight(center, rx, ry, rate) = p.motion else {
                Issue.record("Expected .figureEight motion, got \(String(describing: p.motion))")
                return
            }
            #expect(abs(center.x - stage.width * 0.5) < 0.001)
            #expect(abs(center.y - stage.height * 0.5) < 0.001)
            #expect(abs(rx - 80 * scale) < 0.001)
            #expect(abs(ry - 40 * scale) < 0.001)
            #expect(abs(rate - 2.0) < 0.001)
        }
    }

    @Test("motion.bezier lowers to .bezier and ends at target")
    func bezierMotion() throws {
        let json = makeRecipe(
            id: "test_bezier",
            capability: "motion.bezier",
            motion: ["type": "bezier", "control1": [0.25, 0.1], "control2": [0.75, 0.9], "to": [0.85, 0.5]]
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let script = compile(recipe, seed: 19)
        #expect(script.light.count == 8)
        for p in script.light {
            guard case let .bezier(c1, c2, target) = p.motion else {
                Issue.record("Expected .bezier motion, got \(String(describing: p.motion))")
                return
            }
            #expect(abs(c1.x - stage.width * 0.25) < 0.001)
            #expect(abs(c2.y - stage.height * 0.9) < 0.001)
            #expect(abs(target.x - stage.width * 0.85) < 0.001)
            let endPos = p.position(at: p.life)
            #expect(abs(endPos.x - target.x) < 0.01)
            #expect(abs(endPos.y - target.y) < 0.01)
        }
    }

    @Test("motion.gust lowers to .gust with scale-invariant lag")
    func gustMotion() throws {
        let json = makeRecipe(
            id: "test_gust",
            capability: "motion.gust",
            motion: ["type": "gust", "strength": 60, "rate": 1.25, "lag": 0.006]
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let script = compile(recipe, seed: 23)
        #expect(script.light.count == 8)
        let scale = min(stage.width, stage.height) / EffectLimits.designWidth
        for p in script.light {
            guard case let .gust(strength, rate, lag) = p.motion else {
                Issue.record("Expected .gust motion, got \(String(describing: p.motion))")
                return
            }
            #expect(abs(strength - 60 * scale) < 0.001)
            #expect(abs(rate - 1.25) < 0.001)
            #expect(abs(lag - 0.006 / scale) < 0.0001)
        }
    }

    @Test("Determinism: identical seed produces identical positions; different seeds vary")
    func determinismAndSeedVariation() throws {
        let json = makeRecipe(
            id: "test_det",
            capability: "motion.gust",
            motion: ["type": "gust", "strength": 50, "rate": 1.5]
        )
        let recipe = try EffectRecipeReader.readAny(json: json).get()
        let a = compile(recipe, seed: 101)
        let b = compile(recipe, seed: 101)
        let c = compile(recipe, seed: 202)
        for i in 0..<a.light.count {
            #expect(a.light[i].position(at: 0.5) == b.light[i].position(at: 0.5))
        }
        let anyDiff = zip(a.light, c.light).contains { $0.position(at: 0.5) != $1.position(at: 0.5) }
        #expect(anyDiff)
    }

    @Test("Invalid motion parameters are rejected deterministically")
    func rejectsInvalidMotionParams() {
        let badCases: [(String, String, [String: Any])] = [
            ("bad_restitution", "motion.bounce", ["type": "bounce", "floor": 0.9, "restitution": 0.99]),
            ("bad_floor", "motion.bounce", ["type": "bounce", "floor": -0.1, "restitution": 0.5]),
            ("bad_fig8_radius", "motion.figureEight", ["type": "figureEight", "radiusX": 0, "radiusY": 40, "rate": 2]),
            ("bad_gust_rate", "motion.gust", ["type": "gust", "strength": 40, "rate": 0]),
            ("bad_gust_lag", "motion.gust", ["type": "gust", "strength": 40, "rate": 1.5, "lag": -0.01]),
            ("bad_bezier_missing", "motion.bezier", ["type": "bezier", "control1": [0.2, 0.2], "to": [0.8, 0.8]]),
            ("bad_homing_arc", "motion.homing", ["type": "homing", "to": [0.5, 0.5], "arcHeight": 5000]),
        ]
        for (id, cap, motion) in badCases {
            let result = EffectRecipeReader.readAny(json: makeRecipe(id: id, capability: cap, motion: motion))
            if case .success = result {
                Issue.record("Expected \(id) to be refused")
            }
        }
    }
}
