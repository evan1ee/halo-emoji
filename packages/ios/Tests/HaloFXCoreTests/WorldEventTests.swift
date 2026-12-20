import Foundation
import HaloFXCore
import Testing

/// `timeline.events`: keys, FX cues, landings, captures and passing waves announce events (registry 22).
@Suite("Events from more than actions")
struct WorldEventTests {
    private static func read(_ body: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        let json = #"""
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.events", "meta": { "name": "Events", "origin": "ai" }, \#(body) }
        """#
        return EffectRecipeReader.readV5(json: try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]))
    }

    private static func play(_ body: String, seed: UInt64 = 5) throws -> (script: EffectScript, events: [String: InteractionEvent]) {
        var stage = EffectStage(seed: seed, size: SceneAnchorTests.size)
        let events = try read(body).get().compile(into: &stage)
        return (stage.script, events)
    }

    private static func problems(_ body: String) throws -> [String] {
        guard case let .failure(refusal) = try read(body) else { return [] }
        return refusal.problems
    }

    static let pair = #"""
    "characters": [ { "id": "hero", "emoji": "🦊", "at": [0.2, 0.6], "start": 0, "duration": 3, "keyframes": [ { "t": 0 }, { "t": 1, "at": [0.6, 0.4], "emits": "there" } ] },
                    { "id": "friend", "emoji": "🐻", "at": [0.8, 0.6], "start": 0, "duration": 3 } ]
    """#

    @Test("a key and a moment of an FX cue fire where and when they are, and time an action")
    func timed() throws {
        let (script, events) = try Self.play(#"""
        \#(Self.pair),
        "fx": [ { "fx": "fx.impact.sparks", "at": { "event": "there" }, "start": { "on": "there", "offset": 0.1 }, "duration": 0.6, "emits": "spark", "emitsAt": 0.5 } ],
        "actions": [ { "id": "joy", "kind": "interaction.action.celebrate", "actor": "friend", "start": { "on": "spark" }, "duration": 0.5 } ]
        """#)
        #expect(abs(events["there"]!.time - 1) < 1e-9 && abs(events["spark"]!.time - 1.4) < 1e-9 && abs(events["joy.start"]!.time - 1.4) < 1e-9)
        #expect(abs(events["there"]!.x - 0.6) < 0.01 && abs(events["there"]!.y - 0.4) < 0.01)
        #expect(events["spark"]!.x == events["there"]!.x)
        #expect(script.timeline.events["spark"] == events["spark"]!.time)
    }

    static func rain(_ delay: String = "[0, 0.4]") -> String {
        """
        { "shape": "spark", "layer": "light", "count": 12, "fixedCount": true, "colors": ["#ffd040"], "emitter": { "type": "area", "x": [0.3, 0.7], "y": [0.1, 0.3] },
          "timing": { "delay": \(delay), "life": [1.6, 2] }, "size": 6, "forces": { "gravity": 900 }, "motion": { "type": "bounce", "floor": 0.8, "restitution": 0.5, "emits": "landed" } }
        """
    }

    static let reply = ##"{ "shape": "star", "layer": "front", "count": 4, "fixedCount": true, "colors": ["#ffffff"], "emitter": { "type": "point", "at": { "event": "landed" } }, "timing": { "start": { "on": "landed" }, "delay": 0, "life": 0.5 }, "size": 8 }"##

    @Test("the first landing fires at the floor, and the same seed always gives the same moment")
    func landing() throws {
        let body = #""visual": { "layers": [ \#(Self.rain()), \#(Self.reply) ] }"#
        let (script, events) = try Self.play(body)
        let hit = try #require(events["landed"])
        #expect(abs(hit.y - 0.8) < 1e-6)
        let before = script.light.filter { $0.delay <= hit.time - 0.002 }.map { $0.position(at: hit.time - 0.002 - $0.delay).y }
        #expect(before.allSatisfy { $0 < 0.8 * 844 }, "nothing has landed yet")
        #expect(script.light.contains { abs($0.position(at: hit.time - $0.delay).y - 0.8 * 844) < 0.5 })
        #expect(script.front.count == 4 && script.front.allSatisfy { abs($0.delay - hit.time) < 1e-9 && abs($0.origin.y - 0.8 * 844) < 0.01 })
        #expect(try Self.play(body).events["landed"] == hit)
        // When something lands depends on the show's own seed: documented, and the only kind of event that does.
        #expect(try Self.play(body, seed: 6).events["landed"]?.time != hit.time)
        // Watching changes nothing it watches.
        let quiet = Self.rain().replacingOccurrences(of: ", \"emits\": \"landed\"", with: "")
        let plain = try Self.play(#""visual": { "layers": [ \#(quiet) ] }"#)
        #expect(plain.script.light.map(\.origin) == script.light.map(\.origin) && plain.script.light.map(\.delay) == script.light.map(\.delay))
    }

    @Test("one event may wait for another: a landing starts a fall into a field, whose capture starts a key")
    func chain() throws {
        let carried = Self.reply.replacingOccurrences(of: "\"life\": 0.5", with: "\"life\": 2").replacingOccurrences(of: "\"size\": 8", with: "\"size\": 8, \"forceField\": \"hole\"")
        let (script, events) = try Self.play(#"""
        "characters": [ { "id": "hero", "emoji": "🦊", "at": [0.5, 0.5], "start": 0, "duration": 5, "keyframes": [ { "t": { "on": "eaten" }, "scale": 2, "emits": "full" } ] } ],
        "visual": { "forceFields": [ { "id": "hole", "attractors": [ { "at": [0.5, 0.5], "strength": 4000, "radius": 400, "capture": 30, "emits": "eaten" } ] } ],
          "layers": [ \#(Self.rain("0")), \#(carried) ] }
        """#)
        let landed = events["landed"]!.time, eaten = events["eaten"]!.time
        let first = try #require(script.front.filter { $0.captured != nil }.map { $0.delay + $0.life }.min())
        #expect(landed > 0 && eaten > landed && abs(eaten - first) < 1e-9 && events["full"]!.time == eaten)
    }

    @Test("what never happens fires at the end, so the rest still plays")
    func never() throws {
        let high = Self.rain("0").replacingOccurrences(of: #""gravity": 900"#, with: #""gravity": 1"#)
        let (script, events) = try Self.play(#""visual": { "layers": [ \#(high), \#(Self.reply) ] }"#)
        #expect(abs(events["landed"]!.time - script.light.map { $0.delay + $0.life }.max()!) < 1e-9 && script.front.count == 4)
    }

    @Test("a wave reaches the near character first, each within a step of the moment its radius covers them")
    func wave() throws {
        let (script, events) = try Self.play(#"""
        \#(Self.pair), "expressions": [ { "character": "friend", "expression": "expression.happy.joy", "start": { "on": "wave.friend" }, "duration": 0.5 } ],
        "visual": { "passes": [ { "kind": "shockwave", "at": [0.2, 0.6], "radius": { "curve": [[0.5, 0], [1.5, 400]] }, "strength": 1, "emits": "wave" } ] }
        """#)
        let pass = try #require(script.passes.first), near = events["wave.hero"]!, far = events["wave.friend"]!
        #expect(near.time < far.time)
        let distance = SceneAnchorTests.gap(CGPoint(x: 0.8 * 390, y: 0.6 * 844), pass.center)
        #expect(abs(pass.radius.value(at: far.time) - distance) < 400.0 / 240 + 0.01)
        #expect(abs(far.x - 0.8) < 1e-6)
        #expect(script.characters.first { $0.id == "friend" }?.expressions.first?.start == far.time)
    }

    @Test("characters may react to the wave that reaches them, and set each other off")
    func reactions() throws {
        // Each is pushed away by the other's event: whoever is nearer goes first, and that decides when the other is reached.
        let (script, events) = try Self.play(#"""
        "characters": [ { "id": "near", "emoji": "🦆", "at": [0.5, 0.45], "start": 0, "duration": 4 }, { "id": "far", "emoji": "🦆", "at": [0.5, 0.25], "start": 0, "duration": 4 } ],
        "actions": [ { "kind": "interaction.move.fly", "actor": "far", "to": [0.5, 0.05], "start": { "on": "wave.near" }, "duration": 0.3 },
                     { "kind": "interaction.move.jump", "actor": "near", "start": { "on": "wave.far" }, "duration": 0.4 } ],
        "visual": { "passes": [ { "kind": "ring", "at": [0.5, 0.6], "radius": { "curve": [[0, 0], [3, 600]] }, "strength": 1, "emits": "wave" } ] }
        """#)
        let pass = try #require(script.passes.first)
        for (id, y) in [("near", 0.45), ("far", 0.05)] {
            let event = try #require(events["wave.\(id)"])
            #expect(abs(event.y - y) < 0.01, "\(id) is met where it has gone")
            #expect(abs(pass.radius.value(at: event.time) - SceneAnchorTests.gap(CGPoint(x: event.x * 390, y: event.y * 844), pass.center)) < 1.5)
        }
        #expect(events["wave.near"]!.time < events["wave.far"]!.time)
    }

    @Test("a loop, an event announced twice and an emitter that can never fire are refused")
    func refusals() throws {
        func has(_ body: String, _ rule: String, _ text: String) throws {
            let found = try Self.problems(body)
            #expect(found.contains { $0.contains(rule) && $0.contains(text) }, "\(found)")
        }
        let itself = Self.rain("0, \"start\": { \"on\": \"landed\" }")
        try has(#""visual": { "layers": [ \#(itself) ] }"#, "(S20)", "waits for itself")
        // Reacting to it is fine, but starting before it, or a key that bends the way there, would change what it waits for.
        let cast = #""characters": [ { "id": "hero", "emoji": "🦊", "at": [0.5, 0.2] } ]"#
        let onHero = Self.rain().replacingOccurrences(of: "\"type\": \"area\", \"x\": [0.3, 0.7], \"y\": [0.1, 0.3]", with: "\"type\": \"point\", \"at\": { \"character\": \"hero\" }")
        func jump(_ offset: Double) -> String { #"\#(cast), "actions": [ { "kind": "interaction.move.jump", "actor": "hero", "start": { "on": "landed", "offset": \#(offset) }, "duration": 0.5 } ], "visual": { "layers": [ \#(onHero) ] }"# }
        #expect(try Self.problems(jump(0)).isEmpty)
        try has(jump(-0.2), "(S20)", "waits for itself")
        let early = #""actions": [ { "kind": "interaction.move.jump", "actor": "hero", "start": { "on": "landed", "offset": -0.2 }, "duration": 0.2 }, "#
        try has(jump(0).replacingOccurrences(of: #""actions": [ "#, with: early), "(S20)", "waits for itself")
        let keyed = cast.replacingOccurrences(of: "[0.5, 0.2]", with: "[0.5, 0.2], \"keyframes\": [ { \"t\": { \"on\": \"landed\", \"offset\": 0.5 }, \"at\": [0.2, 0.2] } ]")
        try has(#"\#(keyed), "visual": { "layers": [ \#(onHero) ] }"#, "(S20)", "waits for itself")
        try has(#""actions": [ { "id": "a", "kind": "interaction.move.jump", "actor": "hero", "start": { "on": "b.end" }, "duration": 0.5 }, { "id": "b", "kind": "interaction.move.jump", "actor": "hero", "start": { "on": "a.end" }, "duration": 0.5 } ], \#(cast)"#, "(S20)", "a.end")
        try has(#""fx": [ { "fx": "fx.impact.sparks", "at": [0.5, 0.5], "start": 0, "duration": 1, "emits": "landed" } ], "visual": { "layers": [ \#(Self.rain()) ] }"#, "(S20)", "twice")
        try has(#""visual": { "passes": [ { "kind": "tint", "strength": 1, "emits": "wave" } ] }"#, "(S5)", "emits")
        try has(#""visual": { "fields": [ { "layer": \#(CaptureTests.layer()), "attractors": [ { "at": [0.5, 0.5], "strength": 900, "radius": 90, "emits": "eaten" } ] } ] }"#, "(S5)", "needs `capture`")
        try has(#""visual": { "fields": [ { "layer": \#(Self.rain()), "wind": [10, 0] } ] }"#, "(S5)", "landing")
    }
}
