import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// `visual.generations`: children with children of their own (registry 22).
@Suite("Generations of sub-emitters")
struct GenerationTests {
    /// A shell whose stars each crackle and whose crackle leaves dust: three generations after the layer.
    static func shell(_ third: String, extra: String = "", count: Int = 3) -> String {
        """
        { "shape": "comet", "layer": "light", "count": \(count), "fixedCount": true, "colors": ["#ffd040"],
          "emitter": { "type": "point", "at": [0.5, 0.8] }, "timing": { "delay": [0, 0.1], "life": [0.6, 0.7] }, "size": [6, 8],
          "velocity": { "speed": [200, 260], "angle": [4.5, 4.9] },
          "subEmitters": [ { "trigger": "onDeath", "count": 8, "shape": "spark", "life": [0.4, 0.6], "subEmitters": [
            { "trigger": "onDeath", "count": 3, "shape": "star", "layer": "front", "life": [0.2, 0.3] \(third) \(extra) } ] } ] }
        """
    }

    private static func compile(_ visual: String, seed: UInt64 = 4) throws -> EffectScript { try CaptureTests.compile(visual, seed: seed) }

    @Test("one entry plays three generations, each born where and when its parent ended")
    func three() throws {
        let script = try Self.compile(#""layers": [ \#(Self.shell(#", "subEmitters": [ { "trigger": "onDeath", "count": 2, "shape": "heart", "life": [0.2, 0.3] } ]"#)) ]"#)
        let shells = script.light.filter { $0.kind == .comet }, sparks = script.light.filter { $0.kind == .spark }
        let stars = script.front.filter { $0.kind == .star }, hearts = script.front.filter { $0.kind == .heart }
        #expect(shells.count == 3 && sparks.count == 24 && stars.count == 72 && hearts.count == 144)
        for (children, parents) in [(sparks, shells), (stars, sparks), (hearts, stars)] {
            for child in children {
                #expect(parents.contains { abs($0.delay + $0.life - child.delay) < 1e-9 && SceneAnchorTests.gap($0.position(at: $0.life), child.origin) < 1e-6 })
            }
        }
    }

    @Test("a new generation moves nothing that was there, and the same seed always gives the same show")
    func streams() throws {
        let without = try Self.compile(#""layers": [ \#(Self.shell("")), \#(CaptureTests.layer()) ]"#)
        let with = try Self.compile(#""layers": [ \#(Self.shell(#", "subEmitters": [ { "trigger": "onDeath", "count": 2, "shape": "heart" } ]"#)), \#(CaptureTests.layer()) ]"#)
        #expect(with.light.map(\.origin) == without.light.map(\.origin) && with.light.map(\.velocity) == without.light.map(\.velocity))
        #expect(with.front.filter { $0.kind == .star }.map(\.velocity) == without.front.map(\.velocity))
        let again = try Self.compile(#""layers": [ \#(Self.shell("")), \#(CaptureTests.layer()) ]"#)
        #expect(again.front.map(\.velocity) == without.front.map(\.velocity))
        #expect(try Self.compile(#""layers": [ \#(Self.shell("")) ]"#, seed: 5).front.map(\.velocity) != without.front.map(\.velocity))
    }

    @Test("children take curves, their own emoji, and a field that can consume them")
    func extras() throws {
        let sub = #""curves": { "sizeOverLife": [[0, 1], [1, 0]] }, "glyphs": ["🌸"], "forceField": "hole", "subEmitters": [ { "trigger": "onCapture", "count": 1, "shape": "heart" } ]"#
        let script = try Self.compile(#"""
        "forceFields": [ { "id": "hole", "attractors": [ { "at": [0.5, 0.5], "strength": 4000, "radius": 400, "capture": 60 } ] } ],
        "layers": [ { "shape": "spark", "layer": "light", "count": 5, "fixedCount": true, "colors": ["#ffd040"], "emitter": { "type": "point", "at": [0.5, 0.2] },
          "timing": { "delay": 0, "life": 0.3 }, "size": [4, 6],
          "subEmitters": [ { "trigger": "onDeath", "count": 4, "shape": "glyph", "layer": "front", "life": [2, 2.5], \#(sub) } ] } ]
        """#)
        let petals = script.front.filter { $0.kind == .glyph }
        #expect(petals.count == 20 && petals.allSatisfy { $0.sizeCurve.count == 2 && script.glyphs[Int($0.trail)] == "🌸" })
        let taken = petals.filter { $0.captured != nil }
        #expect(!taken.isEmpty && script.front.filter { $0.kind == .heart }.count == taken.count)
    }

    @Test("too many are refused, not thinned, and both validators count the same")
    func budget() throws {
        let url = ExpressiveProbes.directory.appendingPathComponent("families.json")
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for item in try #require(root["cases"] as? [[String: Any]]) {
            var layer = try #require(item["layer"] as? [String: Any])
            layer.merge(["shape": "spark", "layer": "light", "colors": ["#ffd040"], "size": 4, "emitter": ["type": "point", "at": [0.5, 0.5]]]) { own, _ in own }
            let text = String(decoding: try JSONSerialization.data(withJSONObject: layer), as: UTF8.self)
                .replacingOccurrences(of: #""shape":"star""#, with: #""shape":"star","layer":"front""#)
            let problems = try SceneAnchorTests.problems(#""layers": [ \#(text) ]"#)
            #expect(problems.contains { $0.contains("(S22)") } == (item["refused"] as? Bool ?? false), "\(item["name"] ?? "") \(problems)")
            if item["refused"] as? Bool == true { #expect(problems.contains { $0.contains("about \(item["live"] ?? 0) ") }) }
        }
        let deep = Self.shell(#", "subEmitters": [ { "trigger": "onDeath", "count": 1, "shape": "heart", "subEmitters": [ { "trigger": "onDeath", "count": 1, "shape": "heart" } ] } ]"#, count: 1)
        #expect(try SceneAnchorTests.problems(#""layers": [ \#(deep) ]"#).contains { $0.contains("at most 3 generations") })
    }
}
