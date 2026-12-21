import Foundation
@testable import HaloFXCore
import HaloFXTestSupport
import Testing

/// Verifies `RecipeSchemaValidator.v5` matches Ajv (`tools/spec-check`) on the shared Schema 5 structural fixtures
/// in `spec/conformance/schema_v5_validation_v1.json`.
@Suite("RecipeSchemaValidator Schema 5 parity")
struct RecipeSchemaValidatorParityTests {
    static let fixtureURL = GoldenPlans.url
        .deletingLastPathComponent()
        .appendingPathComponent("schema_v5_validation_v1.json")

    @Test("matches Ajv on every shared Schema 5 structural validation fixture")
    func sharedFixtures() throws {
        let data = try Data(contentsOf: Self.fixtureURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cases = try #require(root["cases"] as? [[String: Any]])
        #expect(cases.count >= 6)

        for entry in cases {
            let id = try #require(entry["id"] as? String)
            let expectedValid = try #require(entry["valid"] as? Bool)
            let recipe = try #require(entry["recipe"] as? [String: Any])
            let problems = RecipeSchemaValidator.v5.problems(recipe)
            #expect(
                problems.isEmpty == expectedValid,
                "\(id): expected valid=\(expectedValid), got problems=\(problems)",
            )
        }
    }
}
