import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXTestSupport
import Testing

/// Plan conformance for the shipped Halo Emoji v1.0 catalogue: the 30 Schema 5 recipes in `EffectLibrary.haloEmoji`,
/// each compiled for the `PlanVectors` seed set (48 configurations), in canonical quantised form, hashed with SHA-256,
/// in `spec/conformance/plan_vectors_halo_emoji_v1.json`. Canonical form is the cross-platform contract
/// (`CanonicalPlan`), so this runs on macOS and Linux, and `@halo-fx/core` (planned, Web M3) can check the same file.
///
/// Regenerate only after a deliberate, reviewed plan change, with an engineering explanation in the commit:
/// `HALO_WRITE_HALO_EMOJI_PLAN_VECTORS=1 swift test --filter HaloEmojiPlanVectorTests`.
@Suite("Plan vectors: Halo Emoji v1.0 catalogue (Schema 5)")
struct HaloEmojiPlanVectorTests {
    static func computed() -> [String: [String: String]] {
        var hashes: [String: [String: String]] = [:]
        for effect in HaloEmojiPlanVectors.recipeIDs {
            var row: [String: String] = [:]
            for (name, build) in HaloEmojiPlanVectors.configurations(effect) { row[name] = CanonicalPlan.sha256(build()) }
            hashes[effect] = row
        }
        return hashes
    }

    @Test("every catalogue recipe loads, so none is silently missing from the vectors")
    func catalogueLoads() {
        #expect(HaloEmojiCatalogueBook.loadErrors.isEmpty, "\(HaloEmojiCatalogueBook.loadErrors)")
        #expect(HaloEmojiPlanVectors.recipeIDs.count == 30)
        for id in HaloEmojiPlanVectors.recipeIDs {
            #expect(EffectLibrary.haloEmoji.definition(id) != nil, "\(id) is not in EffectLibrary.haloEmoji")
        }
    }

    @Test("every v5 plan sets customTextProfile (visual.text), and the canonical plan carries it")
    func textProfileHashed() {
        for id in HaloEmojiPlanVectors.recipeIDs {
            let script = EffectScript(effect: id, seed: 1, size: GoldenPlans.phone, in: .haloEmoji)
            #expect(script.customTextProfile != nil, "\(id) has no visual.text profile")
            #expect(CanonicalPlan.text(script).contains(#""customTextProfile":{"#), "\(id)")
        }
    }

    @Test("every Halo Emoji recipe's plan matches the committed vectors")
    func vectors() throws {
        let hashes = Self.computed()
        #expect(hashes.count == 30)
        if ProcessInfo.processInfo.environment["HALO_WRITE_HALO_EMOJI_PLAN_VECTORS"] == "1" {
            let file: [String: Any] = [
                "format": "halo-fx.plan-vectors",
                "version": 1,
                "library": "EffectLibrary.haloEmoji (spec/catalogue/v1.json, recipes/library/<id>.v5.json)",
                "canonical": "docs/quality/CROSS_PLATFORM_VALIDATION.md#plan-comparison (Swift: packages/ios/Tests/HaloFXTestSupport/CanonicalPlan.swift)",
                "quantum": Int(CanonicalPlan.quantum),
                "effects": hashes,
            ]
            let options: JSONSerialization.WritingOptions = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            try (JSONSerialization.data(withJSONObject: file, options: options) + Data("\n".utf8)).write(to: HaloEmojiPlanVectors.url)
            return
        }
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: HaloEmojiPlanVectors.url)) as? [String: Any]
        let golden = stored?["effects"] as? [String: [String: String]] ?? [:]
        #expect(Set(golden.keys) == Set(hashes.keys), "the set of recipes changed")
        var changed: [String] = []
        for (effect, row) in hashes.sorted(by: { $0.key < $1.key }) {
            #expect(Set(golden[effect].map { Array($0.keys) } ?? []) == Set(row.keys), "\(effect): the set of configurations changed")
            for (name, hash) in row.sorted(by: { $0.key < $1.key }) where golden[effect]?[name] != hash { changed.append("\(effect)/\(name)") }
        }
        #expect(changed.isEmpty, "\(changed.count) plans changed: \(changed.prefix(10).joined(separator: ", "))")
    }
}
