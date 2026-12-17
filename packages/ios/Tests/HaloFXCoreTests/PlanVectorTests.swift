import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// Cross-platform plan conformance (CROSS_PLATFORM_VALIDATION level 2): every shipped recipe's canonical, quantised plan
/// for the seed set, hashed with SHA-256, in `spec/conformance/plan_vectors_v1.json`; the release recipes' whole canonical
/// plans for one configuration in `plan_samples_v1.json`, so a mismatch can be located. `@halo-fx/core` checks the same file.
/// Regenerate after an intended plan change with `HALO_WRITE_PLAN_VECTORS=1 swift test --filter PlanVectorTests`.
@Suite("Plan vectors (cross-platform level 2)")
struct PlanVectorTests {
    static func computed() -> (hashes: [String: [String: String]], samples: [String: String]) {
        var hashes: [String: [String: String]] = [:], samples: [String: String] = [:]
        for effect in PlanVectors.recipeIDs {
            var row: [String: String] = [:]
            for (name, build) in PlanVectors.configurations(effect) {
                let plan = build()
                let text = CanonicalPlan.text(plan)
                row[name] = SHA256.hex(Array(text.utf8))
                if name == PlanVectors.sampleConfiguration, PlanVectors.releaseIDs.contains(effect) { samples[effect] = text }
            }
            hashes[effect] = row
        }
        return (hashes, samples)
    }

    @Test("SHA-256 matches the FIPS 180-4 examples")
    func sha() {
        #expect(SHA256.hex(Array("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256.hex([]) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        let long = Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)
        #expect(SHA256.hex(long) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test("canonical form: quantised floats, sorted keys, string seeds")
    func canonical() {
        struct Sample { var b = 1.5; var a: UInt64 = 18_446_744_073_709_551_615; var c: Double? = nil; var d = [-0.000_01, 2.0 / 3.0] }
        #expect(CanonicalPlan.text(Sample()) == #"{"a":"18446744073709551615","b":6144,"c":null,"d":[0,2731]}"#)
    }

    @Test("an optional in PlanHash.omittedWhenNil is left out while empty, by both hashers")
    func omittedWhenNil() {
        struct Before { var a = 1.0 }
        struct After { var a = 1.0; var gust: Double? = nil }
        #expect(CanonicalPlan.text(After()) == CanonicalPlan.text(Before()))
        #expect(PlanHash.hash(After()) == PlanHash.hash(Before()))
        var set = After(); set.gust = 2
        #expect(CanonicalPlan.text(set) == #"{"a":4096,"gust":8192}"#)
        #expect(PlanHash.hash(set) != PlanHash.hash(Before()))
    }

    @Test("every shipped recipe's plan matches the committed vectors")
    func vectors() throws {
        let (hashes, samples) = Self.computed()
        #expect(!hashes.isEmpty)
        if ProcessInfo.processInfo.environment["HALO_WRITE_PLAN_VECTORS"] == "1" {
            let file: [String: Any] = [
                "format": "halo-fx.plan-vectors",
                "version": 1,
                "canonical": "docs/quality/CROSS_PLATFORM_VALIDATION.md#plan-comparison (Swift: packages/ios/Tests/HaloFXTestSupport/CanonicalPlan.swift)",
                "quantum": Int(CanonicalPlan.quantum),
                "sampleConfiguration": PlanVectors.sampleConfiguration,
                "effects": hashes,
            ]
            let options: JSONSerialization.WritingOptions = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            try (JSONSerialization.data(withJSONObject: file, options: options) + Data("\n".utf8)).write(to: PlanVectors.url)
            let sampleFile: [String: Any] = [
                "format": "halo-fx.plan-samples",
                "version": 1,
                "configuration": PlanVectors.sampleConfiguration,
                "plans": samples,
            ]
            try (JSONSerialization.data(withJSONObject: sampleFile, options: [.sortedKeys, .withoutEscapingSlashes]) + Data("\n".utf8))
                .write(to: PlanVectors.samplesURL)
            return
        }
        let stored = try JSONSerialization.jsonObject(with: Data(contentsOf: PlanVectors.url)) as? [String: Any]
        let golden = stored?["effects"] as? [String: [String: String]] ?? [:]
        #expect(Set(golden.keys) == Set(hashes.keys), "the set of recipes changed")
        var changed: [String] = []
        for (effect, row) in hashes.sorted(by: { $0.key < $1.key }) {
            for (name, hash) in row.sorted(by: { $0.key < $1.key }) where golden[effect]?[name] != hash { changed.append("\(effect)/\(name)") }
        }
        #expect(changed.isEmpty, "\(changed.count) plans changed: \(changed.prefix(10).joined(separator: ", "))")
    }
}
