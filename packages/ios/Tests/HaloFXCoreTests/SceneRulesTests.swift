import Foundation
import HaloFXCore
import Testing

/// The reader and `tools/spec-check` refuse the same recipes at the same places (`scene-rules.json`, also read by
/// `v5-cinematic-semantic.test.mjs`).
@Suite("Scene rules")
struct SceneRulesTests {
    @Test("what cannot play as written is refused, where the specification's validator refuses it")
    func verdicts() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../spec/conformance/expressive/scene-rules.json").standardized
        let file = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let head = try #require(file["head"] as? [String: Any]), cases = try #require(file["cases"] as? [[String: Any]])
        #expect(cases.count > 25)
        for one in cases {
            let body = try #require(one["body"] as? [String: Any]), expected = try #require(one["problems"] as? [String])
            let recipe = head.merging(body) { $1 }
            var found: [String] = []
            if case let .failure(refusal) = EffectRecipeReader.readV5(json: recipe) { found = refusal.problems }
            // "/path: message (S5)" → "S5 /path". Paths into `audio` and `haptics` count events across tracks here.
            for want in expected {
                let parts = want.split(separator: " "), path = parts[1].replacing("/tracks/0/events/", with: "/")
                #expect(found.contains { $0.hasPrefix(path + ":") && $0.contains("(\(parts[0]))") }, "\(one["name"] ?? ""): \(want), not \(found)")
            }
            #expect(found.count == expected.count, "\(one["name"] ?? ""): \(found)")
        }
    }
}
