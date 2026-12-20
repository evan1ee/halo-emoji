import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// `recipe.scenes`, `recipe.repeat` and `timeline.tempo`: what a template becomes before it is parsed (registry 22).
@Suite("Templates, repeats and beats")
struct ExpansionTests {
    private static func object(_ text: String) throws -> [String: Any] { try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) }

    /// Where two JSON values differ, numbers compared within a billionth.
    static func difference(_ a: Any?, _ b: Any?, _ path: String = "") -> String? {
        switch (a, b) {
        case let (a as [String: Any], b as [String: Any]):
            for key in Set(a.keys).union(b.keys).sorted() { if let found = difference(a[key], b[key], "\(path)/\(key)") { return found } }
            return nil
        case let (a as [Any], b as [Any]):
            if a.count != b.count { return "\(path): \(a.count) entries, not \(b.count)" }
            for i in a.indices { if let found = difference(a[i], b[i], "\(path)/\(i)") { return found } }
            return nil
        case let (a as String, b as String): return a == b ? nil : "\(path): \(a), not \(b)"
        case let (a as NSNumber, b as NSNumber): return abs(a.doubleValue - b.doubleValue) < 1e-9 ? nil : "\(path): \(a), not \(b)"
        case (nil, nil): return nil
        default: return "\(path): \(a ?? "nothing"), not \(b ?? "nothing")"
        }
    }

    @Test("both expanders give the same recipe, to the billionth of a second")
    func vectors() throws {
        let url = ExpressiveProbes.directory.appendingPathComponent("expansions.json")
        let book = try Self.object(String(contentsOf: url, encoding: .utf8))
        let cases = try #require(book["cases"] as? [[String: Any]])
        #expect(cases.count >= 4)
        for item in cases {
            var expanded = EffectRecipeV5.expandTemplates(in: try #require(item["recipe"] as? [String: Any]))
            expanded["templates"] = nil
            expanded["instances"] = nil
            #expect(Self.difference(expanded, item["expanded"]) == nil, "\(item["name"] ?? "")")
        }
    }

    private static func recipe(_ body: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        EffectRecipeReader.readV5(json: try object(#"{ "format": "halo-emoji.recipe", "schema": 5, "id": "ai.expand", "meta": { "name": "Expand", "origin": "ai" }, \#(body) }"#))
    }

    private static func problems(_ body: String) throws -> [String] {
        guard case let .failure(refusal) = try recipe(body) else { return [] }
        return refusal.problems
    }

    static let scene = #"""
    "templates": { "bump": {
      "characters": [ { "id": "a", "emoji": "🦊", "at": [0.3, 0.5], "duration": 1 }, { "id": "b", "emoji": "🐻", "at": [0.7, 0.5], "duration": 1 } ],
      "actions": [ { "kind": "interaction.action.attack", "actor": "a", "target": "b", "start": 0.2, "duration": 0.4, "emits": "hit" } ],
      "layers": [ { "shape": "spark", "layer": "light", "count": 5, "colors": ["#ffd040"], "emitter": { "type": "point", "at": { "event": "hit" } }, "timing": { "start": { "on": "hit" }, "delay": 0, "life": 0.4 }, "size": 5 } ] } }
    """#

    @Test("each copy of a scene plays with its own characters and its own events")
    func copies() throws {
        var stage = EffectStage(seed: 3, size: SceneAnchorTests.size)
        try Self.recipe(#"\#(Self.scene), "instances": [ { "template": "bump", "start": 0, "scale": 0.5, "repeat": { "count": 3, "every": 0.8, "stagger": [0, 0.1] } } ]"#).get().compile(into: &stage)
        let script = stage.script
        #expect(script.characters.map(\.id) == ["a", "b", "a_2", "b_2", "a_3", "b_3"])
        let born = script.light.map(\.delay)
        #expect(born.count == 15)
        for copy in 0..<3 {
            let own = script.light[(copy * 5)..<(copy * 5 + 5)]
            #expect(own.allSatisfy { abs($0.delay - own.first!.delay) < 1e-9 && abs($0.delay - born[0] - 0.8 * Double(copy)) < 1e-9 })
            #expect(abs(own.first!.origin.y - script.light[0].origin.y - 84.4 * Double(copy)) < 0.01)
        }
    }

    @Test("a repeat cannot pass what a recipe may hold, and beats need a tempo")
    func refusals() throws {
        #expect(try Self.problems(#"\#(Self.scene), "instances": [ { "template": "bump", "start": 0, "repeat": { "count": 7, "every": 0.1 } } ]"#).contains { $0.contains("expand `characters` to 14") })
        let fx = #""fx": [ { "fx": "fx.impact.sparks", "at": [0.5, 0.5], "start": { "beat": 2 }, "duration": 0.4 } ]"#
        #expect(try Self.problems(fx).contains { $0.contains("/fx/0/start") && $0.contains("(S3)") })
        #expect(try Self.problems(#"\#(fx), "timeline": { "tempo": { "bpm": 120 } }"#).isEmpty)
        #expect(try Self.problems(#""templates": { "t": { "camera": { "zoom": 1.2 } } }, "instances": [ { "template": "t", "start": 0 } ]"#).contains { $0.contains("(S21)") })
    }
}
