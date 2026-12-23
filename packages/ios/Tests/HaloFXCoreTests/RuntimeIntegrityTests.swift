import Foundation
@testable import HaloFXCore
import HaloFXLibrary
import Testing

/// One regression test per P0 defect of the expressive capability audit (ADR-0033): what a recipe asks for is what plays, or it
/// is refused. The drawing half is `RuntimeIntegrityPixelTests`.
@Suite("Runtime integrity")
struct RuntimeIntegrityTests {
    private static let plain = #"""
    {"shape": "spark", "layer": "light", "count": 8, "colors": ["#ffd040"], "emitter": {"type": "point", "at": [0.5, 0.5]},
     "timing": {"delay": [0.2, 0.4], "life": [1, 1.4]}, "size": [6, 9], "velocity": {"speed": [60, 120], "angle": [0, 6.2]} /*extra*/ }
    """#
    static func layer(_ more: String = "") -> String { plain.replacingOccurrences(of: "/*extra*/", with: more.isEmpty ? "" : ", \(more)") }

    static let hero = #"{"id": "hero", "emoji": "💥", "at": [0.4, 0.5], "scale": 2, "start": 0, "duration": 2.4}"#
    static let friend = #"{"id": "friend", "emoji": "🐻", "at": [0.7, 0.5], "scale": 2, "start": 0, "duration": 2.4}"#
    static let celebrate = #"{"id": "hit", "kind": "interaction.action.celebrate", "actor": "friend", "start": 0.75, "duration": 0.5, "emits": "boom"}"#

    static func read(_ body: String, id: String = "probe.integrity") -> Result<EffectDefinition, EffectRecipeReader.Refusal> {
        EffectRecipeReader.readAny(Data(#"{"format": "halo-emoji.recipe", "schema": 5, "id": "\#(id)", "meta": {"name": "Probe", "origin": "ai"}, \#(body)}"#.utf8))
    }

    static func script(_ body: String, seed: UInt64 = 7, tier: EffectTier = .high) throws -> EffectScript {
        let definition = try read(body).get()
        return try EffectScript(effect: definition.id, seed: seed, size: CGSize(width: 390, height: 844), tier: tier, in: library(definition))
    }

    static func library(_ definitions: EffectDefinition...) throws -> EffectLibrary {
        var library = EffectLibrary.empty
        for definition in definitions { try library.register(definition) }
        return library
    }

    static func refusal(_ body: String) -> String {
        if case let .failure(refusal) = read(body) { refusal.description } else { "" }
    }

    // MARK: fix.time-refs

    @Test("a character starts and moves on a beat, in an act and on another character's event", arguments: [
        (#"{"at": "drop"}"#, 1.0), (#"{"act": "mid", "u": 0.5}"#, 1.0), (#"{"on": "boom", "offset": 0.1}"#, 1.1),
    ])
    func characterTimes(_ ref: String, _ seconds: Double) throws {
        func track(_ time: String) throws -> [CharacterKeyframe] {
            let body = #"""
            "timeline": {"acts": [{"id": "mid", "start": 0.5, "end": 1.5}], "beats": [{"id": "drop", "t": 1}]}, "actions": [\#(Self.celebrate)],
            "characters": [{"id": "hero", "emoji": "💥", "at": [0.4, 0.5], "start": \#(time), "duration": 1.5,
              "keyframes": [{"t": \#(time), "at": [0.4, 0.5]}, {"t": 2, "at": [0.6, 0.3]}]}, \#(Self.friend)]
            """#
            return try #require(try Self.script(body).characters.first { $0.id == "hero" }).keyframes
        }
        let named = try track(ref)
        #expect(named == (try track("\(seconds)")))
        #expect(abs((named.first?.time ?? 0) - seconds) < 1e-9)
    }

    @Test("a recipe with nothing to show, or nested too deeply to be one, is refused")
    func empty() {
        #expect(Self.refusal(#""stage": {}"#).contains("S18"))
        #expect(Self.refusal(#""stage": \#(String(repeating: "[", count: 40) + String(repeating: "]", count: 40))"#).contains("deeper"))
    }

    @Test("an unknown label on a character is refused")
    func characterLabels() {
        #expect(Self.refusal(#""characters": [{"id": "hero", "emoji": "💥", "at": [0.4, 0.5], "start": {"at": "nowhere"}}]"#).contains("nowhere"))
    }

    // MARK: fix.curves

    @Test("every ease of the schema shapes a camera, a light and a force field", arguments: ["elastic", "bounce", "anticipate", "outExpo", "inOutBack"])
    func eases(_ ease: String) throws {
        func show(_ ease: String) throws -> EffectScript {
            try Self.script(#"""
            "characters": [\#(Self.hero)], "stage": {"camera": {"zoom": {"curve": [[0, 1], [1, 2, "\#(ease)"]]}}},
            "visual": {"lights": [{"at": [0.5, 0.5], "color": "#ffffff", "intensity": {"curve": [[0, 0], [1, 1, "\#(ease)"]]}, "radius": 100, "start": 0, "end": 1.5}],
              "forceFields": [{"id": "f", "strength": {"curve": [[0, 0], [1, 2, "\#(ease)"]]}, "wind": [200, 0]}], "layers": [\#(Self.layer(#""forceField": "f""#))]}
            """#)
        }
        let a = try show("linear"), b = try show(ease)
        #expect(abs(try #require(a.camera?.zoom).value(at: 0.3) - (try #require(b.camera?.zoom).value(at: 0.3))) > 0.01)
        #expect(abs(a.pointLights[0].intensity.value(at: 0.3) - b.pointLights[0].intensity.value(at: 0.3)) > 0.01)
        #expect(a.light.map { "\($0.motion)" } != b.light.map { "\($0.motion)" })
    }

    @Test("a camera curve follows an event, and a force field a named ring")
    func curvesFollow() throws {
        func zoom(_ t: String) throws -> Double {
            let script = try Self.script(#""characters": [\#(Self.friend)], "actions": [\#(Self.celebrate)], "stage": {"camera": {"zoom": {"curve": [[0, 1], [\#(t), 2], [2.2, 1]]}}}"#)
            return try #require(script.camera?.zoom).value(at: 1.0)
        }
        #expect(abs(try zoom(#"{"on": "boom"}"#) - (try zoom("1.0"))) < 1e-9)
        #expect(try zoom("1.0") > 1.9)
        func field(_ strength: String) throws -> [String] {
            try Self.script(#"""
            "characters": [\#(Self.hero)], "visual": {"shapes": [{"shape": "ring", "name": "halo", "at": [0.5, 0.5], "size": 3}],
              "forceFields": [{"id": "f", "strength": \#(strength), "wind": [200, 0]}], "layers": [\#(Self.layer(#""forceField": "f""#))]}
            """#).light.map { "\($0.motion)" }
        }
        #expect(try field(#"{"ref": "halo"}"#) != (try field("0")))
    }

    // MARK: fix.nested-layers

    @Test("a carried or touched layer keeps its curves, stretch and glyphs", arguments: ["fields", "environment", "interaction"])
    func nestedLayers(_ host: String) throws {
        func particles(_ layer: String) throws -> (script: EffectScript, all: [EffectScript.Particle]) {
            let block = switch host {
            case "fields": #""visual": {"fields": [{"layer": \#(layer), "wind": [40, 0]}]}"#
            case "environment": #""visual": {"environment": [{"kind": "accumulate", "layer": \#(layer)}]}"#
            default: #""interaction": [{"on": "tap", "layer": \#(layer)}]"#
            }
            var script = try Self.script(#""characters": [\#(Self.hero)], \#(block)"#)
            if host == "interaction" {
                script = try #require(script.interactions.first).respond(at: CGPoint(x: 100, y: 100), strength: 1, start: 0, index: 0, seed: 7,
                                                                         size: CGSize(width: 390, height: 844), tier: .high).script
            }
            return (script, script.back + script.light + script.front)
        }
        func own(_ more: String) -> String {
            let layer = Self.layer(more)
            return host == "interaction" ? layer.replacingOccurrences(of: #"{"type": "point", "at": [0.5, 0.5]}"#, with: #"{"type": "touch"}"#) : layer
        }
        let shaped = try particles(own(#""curves": {"sizeOverLife": [[0, 0.2], [1, 3]]}, "stretch": 3"#))
        #expect(!shaped.all.isEmpty && shaped.all.allSatisfy { !$0.sizeCurve.isEmpty && $0.stretch == 3 })
        let glyphs = try particles(own(#""glyphs": ["🌸", "🍀"]"#).replacingOccurrences(of: "spark", with: "glyph").replacingOccurrences(of: #""layer": "light""#, with: #""layer": "front""#))
        #expect(glyphs.script.glyphs.suffix(2) == ["🌸", "🍀"])
        #expect(glyphs.all.allSatisfy { $0.kind == .glyph && glyphs.script.glyphs.indices.contains(Int($0.trail)) })
    }

    @Test("lettering is refused wherever a recipe lists glyphs", arguments: ["A", "★"])
    func letteringGlyphs(_ bad: String) {
        let layer = Self.layer(#""glyphs": ["🌸", "\#(bad)"]"#).replacingOccurrences(of: "spark", with: "glyph").replacingOccurrences(of: #""layer": "light""#, with: #""layer": "front""#)
        let touch = layer.replacingOccurrences(of: #"{"type": "point", "at": [0.5, 0.5]}"#, with: #"{"type": "touch"}"#)
        let sub = Self.layer(#""subEmitters": [{"trigger": "onDeath", "count": 2, "shape": "glyph", "layer": "front", "glyphs": ["\#(bad)"]}]"#)
        for (block, path) in [(#""visual": {"glyphs": ["\#(bad)"], "layers": [\#(Self.layer())]}"#, "/visual/glyphs/0"),
                              (#""visual": {"layers": [\#(layer)]}"#, "/visual/layers/0/glyphs/1"),
                              (#""visual": {"fields": [{"layer": \#(layer), "wind": [40, 0]}]}"#, "/visual/fields/0/layer/glyphs/1"),
                              (#""visual": {"layers": [\#(sub)]}"#, "/visual/layers/0/subEmitters/0/glyphs/0"),
                              (#""interaction": [{"on": "tap", "layer": \#(touch)}]"#, "/interaction/0/layer/glyphs/1")] {
            let refused = Self.refusal(#""characters": [\#(Self.hero)], \#(block)"#)
            #expect(refused.contains("\(path): `\(bad)` is not a single native emoji (S18)"), "\(refused)")
        }
    }

    @Test("a layer carried by a block starts on an event, and refuses a second source of motion")
    func carriedLayers() throws {
        func delays(_ start: String) throws -> [Double] {
            let layer = Self.layer().replacingOccurrences(of: #""timing": {"#, with: #""timing": {"start": \#(start), "#)
            return try Self.script(#""characters": [\#(Self.friend)], "actions": [\#(Self.celebrate)], "visual": {"fields": [{"layer": \#(layer), "wind": [40, 0]}]}"#).light.map(\.delay)
        }
        let named = try delays(#"{"on": "boom"}"#), written = try delays("1.0")
        #expect(named.count == 8 && zip(named, written).allSatisfy { abs($0 - $1) < 1e-9 })
        for more in [#""motion": {"type": "gust", "strength": 200, "rate": 2}"#, #""forceField": "f""#] {
            #expect(Self.refusal(#""characters": [\#(Self.hero)], "visual": {"forceFields": [{"id": "f", "wind": [9, 0]}], "fields": [{"layer": \#(Self.layer(more)), "wind": [40, 0]}]}"#).contains("S5"))
        }
    }

    // MARK: fix.haptics

    static func touch(_ events: String, gain: String = "") throws -> EffectScript {
        try script(#""characters": [\#(hero)], "haptics": {\#(gain) "tracks": [{"events": [\#(events)]}]}"#)
    }

    @Test("the five impact styles feel different, and every kind differs from its neighbour")
    func hapticVocabulary() throws {
        let styles = try ["light", "medium", "heavy", "rigid", "soft"].map { try Self.touch(#"{"t": 0.4, "kind": "impact", "style": "\#($0)"}"#).haptics.map { "\($0)" } }
        #expect(Set(styles).count == 5)
        let kinds = try ["tap", "thud", "swell", "flutter", "pulse", "impact", "rumble", "ramp", "pattern"].map { try Self.touch(#"{"t": 0.4, "kind": "\#($0)"}"#).haptics.map { "\($0)" } }
        #expect(Set(kinds).count == 9)
    }

    @Test("a pattern repeats `count` times `every` seconds, tapering")
    func hapticPattern() throws {
        let taps = try Self.touch(#"{"t": 0.4, "kind": "pattern", "every": 0.2, "count": 5, "intensity": 0.8}"#).haptics
        #expect(taps.count == 5)
        for (k, tap) in taps.enumerated() { #expect(abs(tap.time - (0.4 + 0.2 * Double(k))) < 1e-9) }
        #expect(zip(taps, taps.dropFirst()).allSatisfy { $0.intensity > $1.intensity })
    }

    @Test("an intensity range is drawn per send, and optional touch yields to the comfort budget")
    func hapticRangeAndBudget() throws {
        let body = #""characters": [\#(Self.hero)], "haptics": {"tracks": [{"events": [{"t": 0.4, "kind": "thud", "intensity": [0.3, 0.9]}]}]}"#
        let levels = try (1...6).map { try Self.script(body, seed: $0).haptics[0].intensity }
        #expect(Set(levels).count > 3 && levels.allSatisfy { (0.3...0.9).contains($0) })
        let long = #"{"t": 0.1, "kind": "swell", "intensity": 1, "duration": 1.1}"#
        #expect(try Self.touch(long + #", {"t": 1.4, "kind": "rumble", "intensity": 0.5, "duration": 0.6, "optional": true}"#).haptics.count == 1)
        #expect(try Self.touch(long + #", {"t": 1.4, "kind": "tap", "optional": true}"#).haptics.count == 2)
    }

    // MARK: fix.gains

    @Test("a recipe's own mix, motifs and default jitter play")
    func mix() throws {
        func sound(_ audio: String, _ more: String = "", seed: UInt64 = 7) throws -> EffectScript {
            try Self.script(#""characters": [\#(Self.hero)], "audio": {\#(audio)} \#(more)"#, seed: seed)
        }
        #expect(try sound(#""gain": 0.25, "cues": [{"t": 0.4, "sound": "boom", "intensity": 0.6}]"#).defaults.soundGain == 0.25)
        #expect(try Self.touch(#"{"t": 0.4, "kind": "tap"}"#, gain: #""gain": 0.5,"#).defaults.hapticGain == 0.5)
        let tune = try sound(#""motifs": [{"sound": "bell", "notes": [[0.2, 1, 0.8], [0.5, 1.5, 0.6]]}]"#).cues
        #expect(tune.map(\.time) == [0.2, 0.5] && tune.map(\.pitch) == [1, 1.5] && tune.map(\.pan) == [-0.5, 0.5])
        let event = #""tracks": [{"events": [{"t": 0.4, "sound": "boom", "gain": 0.6}]}]"#
        let varied = try (1...4).map { try sound(event, #", "variation": {"pitch": 0.1, "timing": 0.02, "gain": 0.2}"#, seed: $0).cues[0] }
        #expect(Set(varied.map(\.pitch)).count == 4 && Set(varied.map(\.time)).count == 4 && Set(varied.map(\.intensity)).count == 4)
        #expect(varied.allSatisfy { abs($0.pitch - 1) <= 0.1 + 1e-9 && abs($0.time - 0.4) <= 0.02 + 1e-9 })
    }

    @Test("below `quality.minimumTier` the fallback plays, or nothing")
    func minimumTier() throws {
        let body = #""characters": [\#(Self.hero)], "quality": {"minimumTier": "high"}, "requires": {"capabilities": ["emoji.character"], "fallback": "probe.simple"}"#
        let rich = try Self.read(body).get(), simple = try Self.read(#""characters": [\#(Self.friend)]"#, id: "probe.simple").get()
        func play(_ tier: EffectTier, _ library: EffectLibrary) -> [String] {
            EffectScript(effect: rich.id, seed: 1, size: CGSize(width: 390, height: 844), tier: tier, in: library).characters.map(\.id)
        }
        let alone = try Self.library(rich), both = try Self.library(rich, simple)
        #expect(play(.high, both) == ["hero"])
        #expect(play(.mobile, both) == ["friend"])
        #expect(play(.mobile, alone).isEmpty)
    }

    @Test("a Schema 5 effect stored under another id still plays")
    func renamed() throws {
        var library = EffectLibrary.empty
        try library.register(try Self.read(#""characters": [\#(Self.hero)]"#).get(), as: "other.name")
        #expect(EffectScript(effect: "other.name", seed: 1, size: CGSize(width: 390, height: 844), in: library).characters.count == 1)
    }

    // MARK: fix.casting

    @Test("a group springs apart")
    func repel() throws {
        func gap(_ actions: String) throws -> Double {
            let tracks = try Self.script(#""characters": [\#(Self.hero), \#(Self.friend)], "actions": [\#(actions)]"#).characters
            let xs = try ["hero", "friend"].map { id in try #require(tracks.first { $0.id == id }?.pose(at: 1.6)).x }
            return xs[1] - xs[0]
        }
        #expect(abs(try gap("") - 0.3) < 1e-6)
        #expect(try gap(#"{"kind": "interaction.relation.repel", "actors": ["hero", "friend"], "start": 0.3, "duration": 1}"#) > 0.5)
    }

    @Test("an action without the cast it needs is refused", arguments: [
        #""kind": "interaction.relation.group", "actor": "hero""#, #""kind": "interaction.action.attack", "actors": ["hero", "friend"]"#,
        #""kind": "interaction.action.hug", "target": "hero""#, #""kind": "interaction.force.impulse", "from": "hero""#,
    ])
    func missingCast(_ action: String) {
        #expect(Self.refusal(#""characters": [\#(Self.hero), \#(Self.friend)], "actions": [{\#(action), "start": 0.3, "duration": 1}]"#).contains("S19"))
    }

    // MARK: fix.output and fix.units (what the plan carries)

    @Test("coloured sparks are not embers, and a `bolt` layer has a path as long as its size")
    func output() throws {
        func sparks(_ colors: String) throws -> [EffectScript.Particle] {
            let script = try Self.script(#""characters": [\#(Self.hero)], "fx": [{"fx": "fx.impact.sparks", "at": [0.5, 0.5], "start": 0.2, "duration": 1 \#(colors)}]"#)
            return (script.light + script.front).filter { $0.kind == .spark }
        }
        #expect(try sparks("").allSatisfy { $0.material == .ember })
        let blue = try sparks(#", "colors": ["\u00232050ff"]"#)
        #expect(!blue.isEmpty && blue.allSatisfy { $0.material != .ember })
        let bolts = try Self.script(#""characters": [\#(Self.hero)], "visual": {"layers": [\#(Self.layer().replacingOccurrences(of: "spark", with: "bolt").replacingOccurrences(of: "[6, 9]", with: "[120, 120]"))]}"#).light
        #expect(!bolts.isEmpty)
        for bolt in bolts {
            let points = bolt.points
            #expect(points.count > 4)
            #expect(abs(hypot(points[0].x - points[points.count - 1].x, points[0].y - points[points.count - 1].y) - 120) < 1)
        }
    }

    @Test("every vortex and attractor in the library reaches further than a point")
    func units() {
        for id in HaloEmojiCatalogueBook.orderedIDs {
            for block in EffectLibrary.haloEmoji.definition(id)?.recipeV5?.visualFields.map(\.block) ?? [] {
                for radius in (block.vortices ?? []).map(\.radius) + (block.attractors ?? []).map(\.radius) { #expect(radius >= 4, "\(id)") }
            }
        }
    }
}
