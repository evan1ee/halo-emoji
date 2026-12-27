import Foundation
import HaloFXRuntime
import Testing

/// Holds iOS to the answers of the Node reference (`tools/spec-check/src/integrity.mjs`) through the vectors both are tested against,
/// `spec/conformance/integrity_v1.json`. A file, because the Simulator cannot run Node.
@Suite("Integrity vectors shared with Node (ADR-0022, ADR-0023)")
struct IntegrityVectorTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func vectors() throws -> [String: Any] {
        try object(Data(contentsOf: root.appending(path: "spec/conformance/integrity_v1.json")))
    }

    @Test("canonical JSON and content hashes are Node's, for every way a number can be written")
    func canonical() throws {
        let cases = try #require(try Self.vectors()["canonical"] as? [[String: String]])
        #expect(cases.count > 25)
        for c in cases {
            let value = try Self.object(Data(try #require(c["json"]).utf8))
            #expect(try RecipeIntegrity.canonicalJSON(value) == c["canonical"], "\(c["name"] ?? "")")
            #expect(try RecipeIntegrity.contentHash(recipeJSON: value) == c["contentHash"], "\(c["name"] ?? "")")
        }
    }

    @Test("every catalogue recipe has the content hash Node gives it")
    func catalogue() throws {
        let hashes = try #require(try Self.vectors()["catalogue"] as? [String: String])
        #expect(hashes.count == 34)
        for (file, hash) in hashes {
            let recipe = try Self.object(Data(contentsOf: Self.root.appending(path: "recipes/library/\(file)")))
            #expect(try RecipeIntegrity.contentHash(recipeJSON: recipe) == hash, "\(file)")
        }
    }

    @Test("the blocklist reaches every hash a recipe names, an ancestor's own parent and root included")
    func blocklist() throws {
        let cases = try #require(try Self.vectors()["blocklist"] as? [[String: Any]])
        #expect(cases.count == 9)
        for c in cases {
            let name = c["name"] as? String ?? "", recipe = try #require(c["recipe"] as? [String: Any])
            let entries = try JSONDecoder().decode([RecipeBlocklistEntry].self, from: JSONSerialization.data(withJSONObject: try #require(c["entries"])))
            let result = try HaloFXAttribution.verifyImport(recipeJSON: recipe, directory: [:], blocklist: RecipeBlocklist(revision: 1, entries: entries))
            #expect(result.blockedBy?.hash == c["blockedBy"] as? String, "\(name)")
            #expect(result.allowed == (c["blockedBy"] is NSNull), "\(name)")
        }
    }

    @Test("signatures verify as in Node, and a date inside the recipe is never trusted")
    func attribution() async throws {
        let attribution = try #require(try Self.vectors()["attribution"] as? [String: Any])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let keys = try decoder.decode([String: RecipeAttribution.CreatorKeyRecord].self,
                                      from: JSONSerialization.data(withJSONObject: try #require(attribution["keyDirectory"])))
        let directory = CreatorDirectoryCache(initial: CreatorDirectorySnapshot(revision: 1, keys: keys))
        let cases = try #require(attribution["cases"] as? [[String: Any]])
        #expect(cases.count == 9)
        for c in cases {
            let name = c["name"] as? String ?? "", json = try #require(c["json"] as? String)
            let dates = (c["ancestorSignedAt"] as? [String: String] ?? [:]).compactMapValues { ISO8601DateFormatter().date(from: $0) }
            let result = try await HaloFXAttribution.verifyImport(data: Data(json.utf8), directory: directory, ancestorSignedAt: dates)
            func answer(_ r: RecipeAttribution.VerificationResult) -> [String] { [r.status.rawValue, r.reason ?? ""] }
            func expected(_ r: [String: String]) -> [String] { [r["status"] ?? "", r["reason"] ?? ""] }
            #expect(result.allowed == c["ok"] as? Bool, "\(name)")
            #expect(answer(result.attribution.top) == expected(try #require(c["top"] as? [String: String])), "\(name)")
            #expect(result.attribution.lineage.map(answer) == (try #require(c["lineage"] as? [[String: String]])).map(expected), "\(name)")
        }
    }
}
