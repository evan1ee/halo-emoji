#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore
import HaloFXLibrary
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// The golden-plan configurations and file (`spec/conformance/golden_plans_v2.json`), shared by the full iOS suite and
/// the portable core suite that runs on Linux.
package enum GoldenPlans {
    package static let phone = CGSize(width: 390, height: 844)
    package static let tablet = CGSize(width: 1024, height: 1366)

    /// The configuration that needs a platform glyph rasterizer (CoreText on Apple platforms).
    package static let messageConfiguration = "seed7-message"

    /// The fixed configuration set. Names are part of the golden file: never rename one, only add. Without `glyphs`, the
    /// message configuration is left out (a platform without a rasterizer cannot draw text formation).
    package static func configurations(_ effect: String, glyphs: (any GlyphRasterizer)?) -> [(String, () -> EffectScript)] {
        var out: [(String, () -> EffectScript)] = []
        for seed: UInt64 in [1, 7, 42] {
            for intensity in EffectIntensity.allCases {
                out.append(("seed\(seed)-\(intensity)", { EffectScript(effect: effect, seed: seed, size: phone, intensity: intensity) }))
            }
        }
        out.append(("seed7-tier-mobile", { EffectScript(effect: effect, seed: 7, size: phone, tier: .mobile) }))
        out.append(("seed7-tier-experimental", { EffectScript(effect: effect, seed: 7, size: phone, tier: .experimental) }))
        out.append(("seed7-lowpower", { EffectScript(effect: effect, seed: 7, size: phone, density: 0.55) }))
        if let glyphs {
            out.append((messageConfiguration, { EffectScript(effect: effect, seed: 7, size: phone, message: "Halo FX", glyphs: glyphs) }))
        }
        out.append(("seed7-tablet", { EffectScript(effect: effect, seed: 7, size: tablet) }))
        // Pinned to variation version 1, the derivation these vectors were recorded with: a message names its version and
        // replays with it, so version 1 must never move (ADR-0031). Version 2 has its own vectors (send_seed_v1.json).
        out.append(("seed7-variation", {
            EffectScript(effect: effect, seed: 7, size: phone,
                         variation: .make(seed: 7, profile: EffectVariationProfile.profile(for: effect), version: 1))
        }))
        return out
    }

    package static func computed(glyphs: (any GlyphRasterizer)?) -> [String: [String: String]] {
        Dictionary(uniqueKeysWithValues: EffectLibrary.standard.ids.map { effect in
            (effect, Dictionary(uniqueKeysWithValues: configurations(effect, glyphs: glyphs).map { ($0.0, PlanHash.hash($0.1())) }))
        })
    }

    package static var url: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("spec/conformance/golden_plans_v2.json")
    }

    /// The stored file and its `effects` table.
    package static func stored() throws -> (file: [String: Any], effects: [String: [String: String]]) {
        let data = try Data(contentsOf: url)
        guard let file = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let effects = file["effects"] as? [String: [String: String]] else { throw CocoaError(.fileReadCorruptFile) }
        return (file, effects)
    }

    /// `effect/configuration` names whose computed hash differs from `golden` (configurations not computed are skipped).
    package static func changed(_ computed: [String: [String: String]], from golden: [String: [String: String]]) -> [String] {
        var changed: [String] = []
        for (effect, hashes) in computed.sorted(by: { $0.key < $1.key }) {
            for (name, hash) in hashes.sorted(by: { $0.key < $1.key }) where golden[effect]?[name] != hash {
                changed.append("\(effect)/\(name)")
            }
        }
        return changed
    }
}
