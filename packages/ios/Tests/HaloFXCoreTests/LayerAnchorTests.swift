import Foundation
import HaloFXCore
import Testing

/// `visual.layerAnchors`: layers born at, carried by, or drawn to a character or an event (registry 21).
@Suite("Layers attached to characters and events")
struct LayerAnchorTests {
    private static let size = CGSize(width: 390, height: 844)
    private typealias Particle = EffectScript.Particle

    private static let cast = """
    "characters": [ { "id": "hero", "emoji": "🦊", "at": [0.2, 0.6], "start": 0, "duration": 3, "enter": { "style": "none" },
                      "keyframes": [ { "t": 0, "at": [0.2, 0.6] }, { "t": 1, "at": [0.8, 0.3], "ease": "easeInOut" },
                                     { "t": 2, "at": [0.3, 0.5], "ease": "outBack" } ] } ],
    "actions": [ { "id": "hit", "kind": "interaction.action.celebrate", "actor": "hero", "start": 2.2, "duration": 0.4, "emits": "boom" } ]
    """

    /// One light layer; `extra` overrides or adds to its fields.
    private static func layer(at: String, follow: String = "", motion: String = "", extra: String = "") -> String {
        """
        { "shape": "spark", "layer": "light", "count": 24, "fixedCount": true, "colors": ["#ffd040"],
          "emitter": { "type": "point", "at": \(at) \(follow) }, "timing": { "delay": [0, 0.8], "life": [0.6, 1.2] },
          "size": [6, 9] \(motion) \(extra) }
        """
    }

    private static let still = #", "velocity": { "speed": 0, "angle": 0 }"#
    private static let drifting = #", "velocity": { "speed": [20, 60], "angle": [0, 6.2] }, "forces": { "gravity": 80, "drag": 1 }"#
    private static let hero = #"{ "character": "hero" }"#
    private static let carried = #", "follow": true"#

    private static func read(_ visual: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.anchors", "meta": { "name": "Anchors", "origin": "ai" }, \(cast), \(visual) }
        """
        return EffectRecipeReader.readV5(json: try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]))
    }

    private static func script(_ layer: String, seed: UInt64 = 9, size: CGSize = size) throws -> EffectScript {
        var stage = EffectStage(seed: seed, size: size)
        try read(#""visual": { "layers": [\#(layer)] }"#).get().compile(into: &stage)
        return stage.script
    }

    private static func problems(_ visual: String) throws -> [String] {
        guard case let .failure(refusal) = try read(visual) else { return [] }
        return refusal.problems
    }

    private static func hero(_ script: EffectScript, _ time: Double, _ size: CGSize = size) throws -> CGPoint {
        let track = try #require(script.characters.first)
        let pose = try #require(track.pose(at: min(time, 3)))
        return CGPoint(x: pose.x * size.width, y: pose.y * size.height)
    }

    private static func gap(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    @Test("particles are born where the character is at that moment, and stay behind when it moves on")
    func birth() throws {
        let script = try Self.script(Self.layer(at: Self.hero, extra: Self.still))
        #expect(script.light.count == 24)
        for p in script.light {
            let birth = try Self.hero(script, p.delay)
            #expect(Self.gap(p.position(at: 0), birth) < 0.5)
            #expect(p.motion == .ballistic, "a birth place needs no baked track")
            #expect(Self.gap(p.position(at: p.life), birth) < 0.5)
        }
    }

    @Test("an offset is kept, on every screen size", arguments: [CGSize(width: 390, height: 844), CGSize(width: 1024, height: 768)])
    func offset(size: CGSize) throws {
        let script = try Self.script(Self.layer(at: #"{ "character": "hero", "offset": [0.1, -0.05] }"#, follow: Self.carried, extra: Self.still), size: size)
        for p in script.light {
            let home = try Self.hero(script, p.delay + 0.3, size), at = p.position(at: 0.3)
            #expect(abs(at.x - home.x - 0.1 * size.width) < 1.5 && abs(at.y - home.y + 0.05 * size.height) < 1.5)
        }
    }

    @Test("a followed particle moves exactly as it would around a still character, plus the character's own movement")
    func follow() throws {
        let free = try Self.script(Self.layer(at: "[0.5, 0.5]", extra: Self.drifting)), kept = try Self.script(Self.layer(at: Self.hero, follow: Self.carried, extra: Self.drifting))
        // The hero leaves its keys at 1 s and 2 s at full speed; a track sampled at 60 Hz rounds that corner for one frame.
        var smooth = 0.0, corner = 0.0
        for (a, b) in zip(free.light, kept.light) {
            #expect((a.delay, a.life, a.size) == (b.delay, b.life, b.size), "attaching draws no random numbers")
            for step in 0...40 {
                let age = a.life * Double(step) / 40, here = try Self.hero(kept, a.delay + age)
                let alone = a.position(at: age)
                let expected = CGPoint(x: here.x + alone.x - 195, y: here.y + alone.y - 422)
                let off = Self.gap(b.position(at: age), expected)
                if [0, 1, 2].contains(where: { abs(a.delay + age - $0) < 1.0 / 30 }) { corner = max(corner, off) } else { smooth = max(smooth, off) }
            }
        }
        #expect(smooth < 0.3 && corner < 2.5, "furthest from where it belongs: \(smooth) points, \(corner) at a corner")
    }

    @Test("orbits, waves, figure-eights and gusts follow", arguments: [
        #"{ "type": "orbit", "radius": [40, 60], "spinRate": [2, 3] }"#, #"{ "type": "wave", "amplitude": [8, 12], "frequency": [2, 3] }"#,
        #"{ "type": "figureEight", "radiusX": 60, "radiusY": 30, "rate": 3 }"#, #"{ "type": "gust", "strength": 40, "rate": 2 }"#,
    ])
    func followingMotions(motion: String) throws {
        let script = try Self.script(Self.layer(at: Self.hero, follow: Self.carried, motion: #", "motion": \#(motion)"#))
        for p in script.light {
            for share in [0.0, 0.5, 1] {
                #expect(try Self.gap(p.position(at: p.life * share), Self.hero(script, p.delay + p.life * share)) < 90, "left behind")
            }
        }
    }

    @Test("homing and bezier particles arrive on the character wherever it has gone", arguments: [
        #"{ "type": "homing", "to": { "character": "hero" }, "arcHeight": 40 }"#,
        #"{ "type": "bezier", "control1": [0.1, 0.2], "control2": [0.9, 0.2], "to": { "character": "hero" } }"#,
    ])
    func arrival(motion: String) throws {
        let script = try Self.script(Self.layer(at: "[0.5, 0.9]", motion: #", "motion": \#(motion)"#))
        for p in script.light {
            #expect(Self.gap(p.position(at: 0), CGPoint(x: 195, y: 759.6)) < 1)
            #expect(try Self.gap(p.position(at: p.life), Self.hero(script, p.delay + p.life)) < 2)
        }
    }

    @Test("a spring settles on the character and stays with it")
    func spring() throws {
        let script = try Self.script(Self.layer(at: "[0.5, 0.9]", motion: #", "motion": { "type": "spring", "to": { "character": "hero" }, "stiffness": 14, "damping": 12 }"#))
        for p in script.light { #expect(try Self.gap(p.position(at: p.life), Self.hero(script, p.delay + p.life)) < 3) }
    }

    @Test("an event is a fixed place: births and targets need no track")
    func event() throws {
        let script = try Self.script(Self.layer(at: #"{ "event": "boom" }"#, motion: #", "motion": { "type": "homing", "to": { "event": "boom", "offset": [0, -0.2] } }"#))
        let there = try Self.hero(script, 2.4)
        for p in script.light {
            if case .homing = p.motion {} else { Issue.record("baked for nothing") }
            #expect(Self.gap(p.position(at: 0), there) < 40)
            #expect(abs(p.position(at: p.life).y - p.position(at: 0).y + 0.2 * 844) < 1)
        }
    }

    @Test("sub-emitters and emission curves ride on the attachment")
    func composition() throws {
        let extra = #", "curves": { "emissionRate": [[0, 1], [1, 0]] }, "subEmitters": [ { "trigger": "onDeath", "count": 1, "shape": "star", "layer": "front" } ]"#
        let script = try Self.script(Self.layer(at: Self.hero, follow: Self.carried, extra: Self.still + extra))
        for p in script.light { #expect(try Self.gap(p.position(at: 0), Self.hero(script, p.delay)) < 0.5, "born where the hero is at its remapped birth") }
        #expect(script.front.count == 24)
        for child in script.front { #expect(try Self.gap(child.position(at: 0), Self.hero(script, child.delay)) < 1) }
    }

    @Test("a force field takes over from a birth at a character")
    func forceField() throws {
        let field = #""forceFields": [ { "id": "wind", "wind": [60, 0] } ]"#
        var stage = EffectStage(seed: 9, size: Self.size)
        try Self.read(#""visual": { \#(field), "layers": [\#(Self.layer(at: Self.hero, extra: Self.still + #", "forceField": "wind""#))] }"#).get().compile(into: &stage)
        for p in stage.script.light {
            #expect(try Self.gap(p.position(at: 0), Self.hero(stage.script, p.delay)) < 0.5)
            #expect(p.position(at: p.life).x > p.position(at: 0).x + 10)
        }
    }

    @Test("the same seed plays the same whatever was built or drawn before, and in any order of time")
    func determinism() throws {
        let source = Self.layer(at: Self.hero, follow: Self.carried, extra: Self.drifting)
        let times = (0...60).map { Double($0) / 60 }
        func trace(_ s: EffectScript, _ order: [Double]) -> [Double: [CGPoint]] {
            Dictionary(uniqueKeysWithValues: order.map { u in (u, s.light.map { $0.position(at: $0.life * u) }) })
        }
        let first = try Self.script(source)
        let forward = trace(first, times)
        _ = try Self.script(source, seed: 10)
        let again = try Self.script(source)
        #expect("\(first.light)" == "\(again.light)")
        #expect(trace(again, times.reversed()) == forward && trace(again, [0.5]) == forward.filter { $0.key == 0.5 })
        #expect(trace(try Self.script(source, seed: 10), times) != forward)
    }

    @Test("an attachment that could not play as written refuses the recipe", arguments: [
        (layer(at: #"{ "character": "ghost" }"#), "/emitter/at"), (layer(at: #"{ "event": "ghost" }"#), "/emitter/at"),
        (layer(at: "[0.5, 0.5]", motion: #", "motion": { "type": "homing", "to": { "character": "ghost" } }"#), "/motion/to"),
        (layer(at: "[0.5, 0.5]", follow: carried), "/emitter/follow"), (layer(at: #"{ "event": "boom" }"#, follow: carried), "/emitter/follow"),
        (layer(at: hero, follow: carried, motion: #", "motion": { "type": "bounce", "floor": 0.8, "restitution": 0.5 }"#), "/emitter/follow"),
        (layer(at: hero, follow: carried, motion: #", "motion": { "type": "homing", "to": [0.5, 0.1] }"#), "/emitter/follow"),
        (layer(at: hero, follow: carried, extra: #", "forceField": "wind""#), "/emitter/follow"),
        (layer(at: hero, motion: #", "motion": { "type": "homing", "to": { "character": "hero" } }"#, extra: #", "forceField": "wind""#), "/motion/to"),
        (layer(at: hero, motion: #", "motion": { "type": "figureEight", "center": [0.5, 0.5], "radiusX": 20, "radiusY": 20, "rate": 2 }"#), "/emitter/at"),
    ])
    func refusals(layer: String, path: String) throws {
        let found = try Self.problems(#""visual": { "forceFields": [ { "id": "wind", "wind": [60, 0] } ], "layers": [\#(layer)] }"#)
        #expect(found.contains { $0.hasPrefix("/visual/layers/0\(path)") }, "\(found)")
    }

    @Test("layers inside fields, environments and gestures are refused rather than played at the centre")
    func elsewhere() throws {
        let attached = Self.layer(at: Self.hero)
        #expect(try !Self.problems(#""visual": { "fields": [ { "wind": [10, 0], "layer": \#(attached) } ] }"#).isEmpty)
        #expect(try !Self.problems(#""visual": { "environment": [ { "kind": "accumulate", "layer": \#(attached) } ] }"#).isEmpty)
        #expect(try !Self.problems(#""interaction": [ { "on": "tap", "layer": \#(attached) } ]"#).isEmpty)
    }

    @Test("a layer with no anchor compiles exactly as before")
    func untouched() throws {
        let plain = try Self.script(Self.layer(at: "[0.2, 0.6]", extra: Self.drifting))
        for p in plain.light { #expect(p.motion == .ballistic && p.origin == CGPoint(x: 0.2 * 390, y: 0.6 * 844)) }
    }
}
