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
        #expect(cases.count > 130)
        for one in cases {
            let body = try #require(one["body"] as? [String: Any]), expected = try #require((one["runtime"] ?? one["problems"]) as? [String])
            let recipe = head.merging(body) { $1 }
            var found: [String] = []
            if case let .failure(refusal) = EffectRecipeReader.readV5(json: recipe) { found = refusal.problems }
            // "/path: message (S5)" → "S5 /path"; a problem that names no rule stays as it is, and fails.
            let verdicts = found.map { problem -> String in
                guard let rule = problem.split(separator: "(").last?.dropLast(), rule.first == "S", let path = problem.split(separator: ":").first else { return problem }
                return "\(rule) \(path)"
            }
            #expect(Set(verdicts).sorted() == expected.sorted(), "\(one["name"] ?? ""): \(found)")
        }
    }
}
