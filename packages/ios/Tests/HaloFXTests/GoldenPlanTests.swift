import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual
import HaloFXTestSupport

/// The M1 gate (ROADMAP), on Apple platforms: every effect's execution plan is identical before and after the move and after every refactor.
/// For each of the 183 effects, 15 configurations are hashed with `PlanHash` (the whole plan, every field) and compared
/// with `spec/conformance/golden_plans_v2.json`. `HaloFXCoreTests` checks the same file on Linux, without the one
/// configuration that needs CoreText.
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
    static func computed() -> [String: [String: String]] { GoldenPlans.computed(glyphs: CoreTextGlyphRasterizer()) }

    @Test("plans are deterministic within one run")
    func deterministic() {
        for effect in EffectLibrary.complete.ids {
            for (name, build) in GoldenPlans.configurations(effect, glyphs: CoreTextGlyphRasterizer()) {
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
                "hash": "PlanHash (FNV-1a 64 over labels and leaf values; packages/ios/Tests/HaloFXTestSupport/PlanHash.swift)",
                "effects": computed,
            ]
            let data = try JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: GoldenPlans.url)
            return
        }
        var (stored, golden) = try GoldenPlans.stored()
        // A reviewed merge: `HALO_GOLDEN_MERGE` lists the ids (new effects, or ids a recorded decision redefines, ADR-0027)
        // whose plans are recorded now; every other effect must still match.
        if let merge = ProcessInfo.processInfo.environment["HALO_GOLDEN_MERGE"], !merge.isEmpty {
            for id in merge.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !id.isEmpty {
                golden[id] = computed[id]
            }
            stored["effects"] = golden
            try JSONSerialization.data(withJSONObject: stored, options: [.prettyPrinted, .sortedKeys]).write(to: GoldenPlans.url)
        }
        #expect(Set(golden.keys) == Set(computed.keys), "the set of effects changed")
        let changed = GoldenPlans.changed(computed, from: golden)
        #expect(changed.isEmpty, "\(changed.count) plans changed: \(changed.prefix(20).joined(separator: ", "))")
    }
}
