import Foundation
import HaloFXCore
import Testing

/// `visual.sceneAnchors`: passes and grown shapes on a character or an event (registry 22).
@Suite("Passes and shapes attached to characters and events")
struct SceneAnchorTests {
    static let size = CGSize(width: 390, height: 844)

    static let cast = """
    "characters": [ { "id": "hero", "emoji": "🦊", "at": [0.2, 0.6], "start": 0, "duration": 3, "enter": { "style": "none" },
                      "keyframes": [ { "t": 0, "at": [0.2, 0.6] }, { "t": 1, "at": [0.8, 0.3], "ease": "easeInOut" },
                                     { "t": 2, "at": [0.3, 0.5], "ease": "outBack" } ] },
                    { "id": "friend", "emoji": "🐻", "at": [0.8, 0.7], "start": 0, "duration": 3 } ],
    "actions": [ { "id": "hit", "kind": "interaction.action.celebrate", "actor": "hero", "start": 2.2, "duration": 0.4, "emits": "boom" } ]
    """

    static func read(_ visual: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.scene", "meta": { "name": "Scene", "origin": "ai" }, \(cast), "visual": { \(visual) } }
        """
        return EffectRecipeReader.readV5(json: try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]))
    }

    static func script(_ visual: String, size: CGSize = size) throws -> EffectScript {
        var stage = EffectStage(seed: 9, size: size)
        try read(visual).get().compile(into: &stage)
        return stage.script
    }

    static func problems(_ visual: String) throws -> [String] {
        guard case let .failure(refusal) = try read(visual) else { return [] }
        return refusal.problems
    }

    static func hero(_ script: EffectScript, _ time: Double, _ size: CGSize = size) throws -> CGPoint {
        let pose = try #require(script.characters.first { $0.id == "hero" }?.pose(at: min(time, 3)))
        return CGPoint(x: pose.x * size.width, y: pose.y * size.height)
    }

    static func gap(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    @Test("a pass stays within a point of the character it is on, at every moment and screen size",
          arguments: ["swirl", "lens", "shockwave", "ripple", "shimmer", "fog", "ring"])
    func passFollows(_ kind: String) throws {
        for size in [Self.size, CGSize(width: 1024, height: 768)] {
            let script = try Self.script(#""passes": [ { "kind": "\#(kind)", "at": { "character": "hero" }, "radius": 80, "strength": 0.6, "start": 0.3, "end": 2.8 } ]"#, size: size)
            let pass = try #require(script.passes.first)
            for k in 0...1000 {
                let t = 0.3 + 2.5 * Double(k) / 1000
                #expect(Self.gap(pass.center(at: t), try Self.hero(script, t, size)) < 1)
            }
        }
    }

    @Test("a ring shape stays on the character; a pass on an event stays where it happened")
    func ringAndEvent() throws {
        let ring = try #require(try Self.script(#""shapes": [ { "shape": "ring", "at": { "character": "hero" }, "size": { "curve": [[0.2, 20], [2, 200]] } } ]"#).passes.first)
        let script = try Self.script(#""shapes": [ { "shape": "ring", "at": { "character": "hero" }, "size": { "curve": [[0.2, 20], [2, 200]] } } ]"#)
        for t in stride(from: 0.2, through: 2, by: 0.05) { #expect(Self.gap(ring.center(at: t), try Self.hero(script, t)) < 1) }

        let wave = try Self.script(#""passes": [ { "kind": "shockwave", "at": { "event": "boom" }, "radius": 80, "start": { "on": "boom" }, "end": 2.9 } ]"#)
        let pass = try #require(wave.passes.first)
        #expect(pass.centerPath == nil)
        #expect(Self.gap(pass.center, try Self.hero(wave, 2.4)) < 4)
    }

    @Test("branches and helices run between characters, and fragments start on one, as they are when the shape appears")
    func shapes() throws {
        let branch = try Self.script(#""shapes": [ { "shape": "branch", "from": { "character": "hero" }, "to": { "character": "friend" }, "generations": 0, "delay": 1 } ]"#)
        let bolt = try #require(branch.light.first { $0.kind == .bolt })
        #expect(Self.gap(bolt.points[0], try Self.hero(branch, 1)) < 0.5)
        #expect(Self.gap(try #require(bolt.points.last), CGPoint(x: 0.8 * 390, y: 0.7 * 844)) < 0.5)

        let helix = try Self.script(#""shapes": [ { "shape": "helix", "from": { "character": "hero" }, "to": [0.5, 0.1], "delay": 1 } ]"#)
        #expect(Self.gap(try #require(helix.light.first).points[0], try Self.hero(helix, 1)) < 0.5)

        let fragments = try Self.script(#""shapes": [ { "shape": "fragments", "at": { "character": "hero" }, "radius": 40, "cells": 60, "release": 1.5 } ]"#)
        let centre = try Self.hero(fragments, 1.5)
        #expect(fragments.light.allSatisfy { Self.gap($0.origin, centre) < 41 })
    }

    @Test("naming a character changes nothing else: the same shape at the same fixed place is the same plan")
    func sameStream() throws {
        let anchored = try Self.script(#""shapes": [ { "shape": "branch", "from": { "character": "friend" }, "to": [0.2, 0.2] } ], "layers": []"#)
        let fixed = try Self.script(#""shapes": [ { "shape": "branch", "from": [0.8, 0.7], "to": [0.2, 0.2] } ], "layers": []"#)
        #expect(anchored.light.count == fixed.light.count)
        for (a, b) in zip(anchored.light, fixed.light) { for (p, q) in zip(a.points, b.points) { #expect(Self.gap(p, q) < 1e-6) } }
        let plain = try Self.script(#""passes": [ { "kind": "lens", "at": [0.3, 0.3], "radius": 60, "end": 2 } ]"#)
        #expect(plain.passes[0].centerPath == nil)
    }

    @Test("a tier that cannot run the pass draws its rings on the character too")
    func substitute() throws {
        var script = try Self.script(#""passes": [ { "kind": "shockwave", "at": { "character": "hero" }, "radius": 80, "start": 0.2, "end": 1.8, "substitute": "rings" } ]"#)
        script.fitPasses(to: .mobile, shadersAvailable: false)
        let rings = script.light.filter { $0.kind == .ring }
        #expect(rings.count == 3)
        for ring in rings { for k in 0...10 {
            let age = ring.life * Double(k) / 10
            #expect(Self.gap(ring.position(at: age), try Self.hero(script, ring.delay + age)) < 1)
        } }
    }

    @Test("what could not play as written is refused")
    func refusals() throws {
        #expect(try Self.problems(#""passes": [ { "kind": "sky", "at": { "character": "hero" } } ]"#).contains { $0.contains("(S5)") })
        #expect(try Self.problems(#""passes": [ { "kind": "fog", "at": { "character": "hero" } } ]"#).contains { $0.contains("(S5)") })
        #expect(try Self.problems(#""passes": [ { "kind": "lens", "at": { "character": "nobody" }, "radius": 9 } ]"#).contains { $0.contains("(S19)") })
        #expect(try Self.problems(#""shapes": [ { "shape": "helix", "at": { "character": "hero" } } ]"#).contains { $0.contains("(S5)") })
        #expect(try Self.problems(#""shapes": [ { "shape": "branch", "to": { "event": "never" } } ]"#).contains { $0.contains("(S20)") })
    }
}
