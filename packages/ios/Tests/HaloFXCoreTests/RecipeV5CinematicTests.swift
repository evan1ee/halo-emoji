import Foundation
import HaloFXCore
import Testing

/// Templates, force fields and references of the cinematic blocks: what a recipe says is what plays, or the recipe is refused.
@Suite("Schema 5 cinematic blocks: times, force fields, references")
struct RecipeV5CinematicTests {
    private static let size = CGSize(width: 390, height: 844)

    private func read(_ body: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.cinematic", "meta": { "name": "Cinematic", "origin": "ai" },
          "characters": [ { "id": "hero", "emoji": "💥", "at": [0.2, 0.5], "start": 0, "duration": 3,
                            "keyframes": [ { "t": 0, "at": [0.2, 0.5] }, { "t": 2, "at": [0.8, 0.5], "ease": "linear" } ] } ],
          "actions": [ { "id": "hit", "kind": "interaction.action.celebrate", "actor": "hero", "start": 1, "duration": 0.4, "emits": "boom" } ],
          "timeline": { "acts": [ { "id": "mid", "start": 1, "end": 2 } ], "beats": [ { "id": "drop", "t": 0.4 } ] },
          \(body) }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        return EffectRecipeReader.readV5(json: object)
    }

    private func script(_ body: String) throws -> EffectScript {
        let recipe = try read(body).get()
        var stage = EffectStage(seed: 9, size: Self.size)
        recipe.compile(into: &stage)
        return stage.script
    }

    private func problems(_ body: String) throws -> [String] {
        guard case let .failure(refusal) = try read(body) else { return [] }
        return refusal.problems
    }

    // MARK: Templates

    private static let template = """
    "templates": { "t": {
      "washes": { "flashes": [ { "t": 0.1, "color": "#ffffff", "strength": 0.2, "life": 0.1 },
                               { "t": { "at": "drop", "offset": 0.1 }, "color": "#ffffff", "strength": 0.2, "life": 0.1 },
                               { "t": { "act": "mid", "u": 0.5 }, "color": "#ffffff", "strength": 0.2, "life": 0.1 } ] },
      "lights": [ { "at": [0.5, 0.5], "color": "#ffffff", "radius": 100, "start": 0,
                    "intensity": { "curve": [[0, 0], [0.2, 1]] }, "end": 0.4 } ],
      "audio": [ { "t": 0, "sound": "fizz", "loop": { "until": 0.3 } } ]
    } }
    """

    @Test("an instance adds its start to every time in its template, whether either is seconds, a beat, an act or an event",
          arguments: [("0.5", 0.5), (#"{ "at": "drop" }"#, 0.4), (#"{ "act": "mid", "u": 0.5 }"#, 1.5), (#"{ "on": "boom", "offset": 0.1 }"#, 1.3)])
    func templateTimes(start: String, base: Double) throws {
        let script = try script("\(Self.template), \"instances\": [ { \"template\": \"t\", \"start\": \(start) } ]")
        let flashes = script.flashes.map(\.time)
        #expect(flashes.count == 3)
        for (found, offset) in zip(flashes, [0.1, 0.5, 1.5]) { #expect(abs(found - (base + offset)) < 0.001) }
        let light = try #require(script.pointLights.first)
        #expect(abs(light.start - base) < 0.001 && abs(light.end - base - 0.4) < 0.001)
        #expect(abs(light.intensity.value(at: base + 0.1) - 0.5) < 0.01, "the light's own curve moves with the instance")
        let until = try #require(script.cues.first?.shape?.loopUntil)
        #expect(abs(until - base - 0.3) < 0.001)
    }

    @Test("an instance that cannot play as written refuses the recipe")
    func templateProblems() throws {
        #expect(try problems(#""templates": { "t": { "fx": [] } }, "instances": [ { "template": "nope", "start": 0 } ]"#)
            .contains { $0.contains("/instances/0/template") })
        let twoEvents = """
        "templates": { "t": { "fx": [ { "fx": "fx.light.glow", "at": [0.5, 0.5], "start": { "on": "boom" }, "duration": 0.2 } ] } },
        "instances": [ { "template": "t", "start": { "on": "boom" } } ]
        """
        #expect(try problems(twoEvents).contains { $0.contains("/instances/0/start") })
        let light = ##"{ "at": [0.5, 0.5], "color": "#ffffff", "intensity": 1, "radius": 90, "start": 0, "end": 0.1 }"##
        let instances = (0..<9).map { #"{ "template": "t", "start": 0.\#($0) }"# }.joined(separator: ",")
        #expect(try problems(#""templates": { "t": { "lights": [\#(light)] } }, "instances": [\#(instances)]"#)
            .contains { $0.contains("visual.lights") }, "nine lights would lose one, so the recipe is refused")
    }

    // MARK: Force fields

    private func smoke(strength: String?, field: String = #""wind": [300, 0]"#, anchor: String? = nil, speed: Double = 0) throws -> EffectScript.Particle {
        let extra = (strength.map { ", \"strength\": \($0)" } ?? "") + (anchor.map { ", \"anchor\": \($0)" } ?? "")
        let script = try script("""
        "visual": { "forceFields": [ { "id": "f", \(field)\(extra) } ],
          "layers": [ { "shape": "smoke", "layer": "back", "count": 1, "fixedCount": true, "colors": ["#888888"], "forceField": "f",
            "emitter": { "type": "point", "at": [0.5, 0.5] }, "velocity": { "speed": \(speed), "angle": 1.5707963 },
            "timing": { "delay": 0, "life": 2 }, "size": 40 } ] }
        """)
        return try #require(script.back.first)
    }

    @Test("strength scales the field, not the particle: at 0 it keeps its own flight, and more strength blows it further")
    func strengthScalesTheField() throws {
        let off = try smoke(strength: "0", speed: 100), on = try smoke(strength: nil, speed: 100)
        let half = try smoke(strength: "0.5", speed: 100), double = try smoke(strength: "2", speed: 100)
        let origin = off.position(at: 0)
        func travel(_ p: EffectScript.Particle) -> EffectVector {
            let end = p.position(at: 1)
            return EffectVector(dx: end.x - origin.x, dy: end.y - origin.y)
        }
        #expect(abs(travel(off).dx) < 0.5)
        #expect(travel(off).dy > 60, "with the field off the particle still falls at its own speed")
        #expect(travel(half).dx > 20)
        #expect(travel(on).dx > travel(half).dx * 1.5)
        #expect(abs(travel(double).dx - travel(on).dx * 2) < travel(on).dx * 0.05)
        #expect(abs(travel(double).dy - travel(on).dy) < 2, "a stronger wind does not stretch the particle's own fall")
    }

    @Test("strength is read at every moment, so a field that starts late leaves the start of the flight alone")
    func strengthVariesInFlight() throws {
        let p = try smoke(strength: #"{ "curve": [[0, 0], [1, 0], [1.1, 1]] }"#)
        let start = p.position(at: 0)
        #expect(abs(p.position(at: 0.95).x - start.x) < 0.5)
        #expect(p.position(at: 1.9).x - start.x > 80)
    }

    @Test("an anchored field follows its character")
    func anchoredFieldFollows() throws {
        // The hero crosses from 0.2 to 0.8 in two seconds; the particle starts between.
        let p = try smoke(strength: nil, field: #""attractors": [ { "at": [0, 0], "strength": 900, "radius": 400 } ], "coupling": 4"#,
                          anchor: #"{ "character": "hero" }"#)
        let x0 = p.position(at: 0).x
        #expect(p.position(at: 0.5).x < x0 - 5, "pulled left while the hero is on the left")
        #expect(p.position(at: 1.9).x > x0 + 5, "pulled right once the hero has crossed")
    }

    @Test("a force field the runtime would read differently is refused, not emptied", arguments: [
        #""curl": { "scale": 100, "strength": 40, "rate": 1 }"#, #""curl": { "scale": 100 }"#,
        #""attractors": [ { "at": [0.5, 0.5], "strength": 100 } ]"#,
    ])
    func malformedField(field: String) throws {
        #expect(try !problems(#""visual": { "forceFields": [ { "id": "f", \#(field) } ] }"#).isEmpty)
    }

    // MARK: References

    @Test("lights, layers and sub-emitters that point at nothing refuse the recipe")
    func references() throws {
        let light = { (at: String, start: String) in
            ##""visual": { "lights": [ { "at": \##(at), "color": "#ffffff", "intensity": 1, "radius": 90, "start": \##(start) } ] }"##
        }
        #expect(try problems(light("[0.5, 0.5]", "0")).isEmpty)
        #expect(try problems(light(#"{ "character": "ghost" }"#, "0")).contains { $0.contains("/visual/lights/0/at") })
        #expect(try problems(light("[0.5, 0.5]", #"{ "on": "ghost" }"#)).contains { $0.contains("/visual/lights/0/start") })
        let layer = { (extra: String) in
            """
            "visual": { "layers": [ { "shape": "smoke", "layer": "back", "count": 1, "colors": ["#888888"], \(extra),
              "emitter": { "type": "point", "at": [0.5, 0.5] }, "timing": { "delay": 0, "life": 1 }, "size": 40 } ] }
            """
        }
        #expect(try problems(layer(#""forceField": "ghost""#)).contains { $0.contains("unknown force field") })
        for (sub, word) in [(#""trigger": "onDeath", "shape": "ghost""#, "unknown shape"), (#""trigger": "onBounce", "shape": "spark""#, "onBounce"),
                            (#""trigger": "pathHead", "shape": "spark""#, "pathHead"), (#""trigger": "onDeath", "shape": "confetti""#, "not drawn")] {
            let found = try problems(layer(#""subEmitters": [ { "count": 2, "layer": "light", \#(sub) } ]"#))
            #expect(found.contains { $0.contains(word) }, "\(sub): \(found)")
        }
    }
}
