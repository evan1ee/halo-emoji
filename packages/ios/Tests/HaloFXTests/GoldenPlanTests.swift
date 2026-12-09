import CoreGraphics
import Foundation
import Testing
@testable import HaloFX

/// The M1 gate (ROADMAP): every effect's execution plan is identical before and after the move and after every refactor.
/// For each of the 183 effects, 15 configurations are hashed with `PlanHash` (the whole plan, every field) and compared
/// with `spec/conformance/golden_plans_v2.json`.
///
/// v1 was recorded from the unrefactored engine and held through the core-boundary refactors. v2 was recorded once at D1,
/// when plan colours became `EffectColor` read as written instead of Apple-resolved (MIGRATION_PLAN §4.1): colour values
/// moved by Float32 rounding (about 1e-7), and no particle changed material.
///
/// `HALO_GOLDEN_MERGE=<id,id…>` (CI reads it from `spec/conformance/golden_merge.txt`) records just those ids and checks
/// the rest. `HALO_WRITE_GOLDEN_PLANS=1` (as `TEST_RUNNER_HALO_WRITE_GOLDEN_PLANS` under xcodebuild) rewrites the file. Do that only
/// for a deliberate, reviewed change of plans (a redesign gets a new id instead: ADR-0025, ADR-0026).
@Suite("Golden plans (M1 gate)")
struct GoldenPlanTests {
    static let phone = CGSize(width: 390, height: 844)
    static let tablet = CGSize(width: 1024, height: 1366)

    /// The fixed configuration set. Names are part of the golden file: never rename one, only add.
    static func configurations(_ effect: String) -> [(String, () -> EffectScript)] {
        var out: [(String, () -> EffectScript)] = []
        for seed: UInt64 in [1, 7, 42] {
            for intensity in EffectPlayer.Intensity.allCases {
                out.append(("seed\(seed)-\(intensity)", { EffectScript(effect: effect, seed: seed, size: phone, intensity: intensity) }))
            }
        }
        out.append(("seed7-tier-mobile", { EffectScript(effect: effect, seed: 7, size: phone, tier: .mobile) }))
        out.append(("seed7-tier-experimental", { EffectScript(effect: effect, seed: 7, size: phone, tier: .experimental) }))
        out.append(("seed7-lowpower", { EffectScript(effect: effect, seed: 7, size: phone, density: 0.55) }))
        out.append(("seed7-message", { EffectScript(effect: effect, seed: 7, size: phone, message: "Halo FX", glyphs: CoreTextGlyphRasterizer()) }))
        out.append(("seed7-tablet", { EffectScript(effect: effect, seed: 7, size: tablet) }))
        out.append(("seed7-variation", {
            EffectScript(effect: effect, seed: 7, size: phone,
                         variation: .make(seed: 7, profile: EffectVariationProfile.profile(for: effect)))
        }))
        return out
    }

    static func computed() -> [String: [String: String]] {
        Dictionary(uniqueKeysWithValues: EffectRegistry.ids.map { effect in
            (effect, Dictionary(uniqueKeysWithValues: configurations(effect).map { ($0.0, PlanHash.hash($0.1())) }))
        })
    }

    static var goldenURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "spec/conformance/golden_plans_v2.json")
    }

    @Test("plans are deterministic within one run")
    func deterministic() {
        for effect in EffectRegistry.ids {
            for (name, build) in Self.configurations(effect) {
                #expect(PlanHash.hash(build()) == PlanHash.hash(build()), "\(effect) \(name)")
            }
        }
    }

    @Test("every effect's plan matches the committed golden plans")
    func golden() throws {
        let computed = Self.computed()
        if ProcessInfo.processInfo.environment["HALO_WRITE_GOLDEN_PLANS"] == "1" {
            let file: [String: Any] = [
                "version": 1,
                "hash": "PlanHash (FNV-1a 64 over labels and leaf values; packages/ios/Tests/HaloFXTests/PlanHash.swift)",
                "effects": computed,
            ]
            let data = try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: Self.goldenURL)
            return
        }
        let data = try Data(contentsOf: Self.goldenURL)
        let stored = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var golden = try #require(stored["effects"] as? [String: [String: String]])
        // A reviewed merge: `HALO_GOLDEN_MERGE` lists the ids (new effects, or ids a recorded decision redefines, ADR-0027)
        // whose plans are recorded now; every other effect must still match.
        if let merge = ProcessInfo.processInfo.environment["HALO_GOLDEN_MERGE"], !merge.isEmpty {
            for id in merge.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !id.isEmpty {
                golden[id] = computed[id]
            }
            var file = stored
            file["effects"] = golden
            try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys]).write(to: Self.goldenURL)
        }
        #expect(Set(golden.keys) == Set(computed.keys), "the set of effects changed")
        var changed: [String] = []
        for (effect, hashes) in computed.sorted(by: { $0.key < $1.key }) {
            for (name, hash) in hashes.sorted(by: { $0.key < $1.key }) where golden[effect]?[name] != hash {
                changed.append("\(effect)/\(name)")
            }
        }
        #expect(changed.isEmpty, "\(changed.count) plans changed: \(changed.prefix(20).joined(separator: ", "))")
    }
}
