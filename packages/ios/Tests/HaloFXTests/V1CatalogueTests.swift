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

/// The v1.0 catalogue ([HALO_FX_V1_EFFECTS](docs/catalogue/HALO_FX_V1_EFFECTS.md), ADR-0027, ADR-0030): since `15a5ab9`
/// `spec/catalogue/v1.json` names a Schema 5 recipe for each of the 30 effects (`recipePath`), bundled as
/// `EffectLibrary.haloEmoji`. Each entry must match its recipe's identity, and each effect must keep the contract a
/// release effect needs: a full show inside the five-second limit, sound and touch, every tier's budget, flash comfort,
/// determinism by seed, bounded variation, and fewer particles at subtle than at epic. Load, budget and `visual.text`
/// checks are also in `HaloEmojiCatalogueV1Tests`; Reduce Motion is checked in `HaloEmojiReduceMotionTests`.
/// (Before `15a5ab9` this suite checked the legacy Schema 3 `EffectRecipeBook`; see
/// docs/quality/CONFORMANCE_BASELINE_15A5AB9.md §5.)
@Suite("v1.0 catalogue")
struct V1CatalogueTests {
    static let phone = CGSize(width: 390, height: 844)
    static let library = EffectLibrary.haloEmoji

    struct Catalogue: Decodable {
        struct Effect: Decodable {
            let id: String
            let name: String
            let category: String
            let engines: [String]
            let recipeSchema: Int
            let recipePath: String
        }
        let recipeSchema: Int
        let effects: [Effect]
    }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let catalogue: Catalogue = {
        let url = root.appendingPathComponent("spec/catalogue/v1.json")
        return (try? JSONDecoder().decode(Catalogue.self, from: Data(contentsOf: url))) ?? Catalogue(recipeSchema: 0, effects: [])
    }()

    static var ids: [String] { catalogue.effects.map(\.id) }

    /// Flash comfort: no flash brighter than 0.2. KNOWN ISSUE (CONFORMANCE_BASELINE_15A5AB9 §5): these recipes shipped
    /// above it, and each one is held at its recorded peak so it cannot get brighter. Remove an entry when its recipe
    /// comes down to 0.2; the `knownFlashes` test fails while an entry is stale.
    static let flashCeiling = 0.2
    static let knownBrightFlashes: [String: Double] = [
        "bomb_explosion": 0.65,
        "emoji_fight": 0.6175,
        "lightning_strike": 0.5525,
        "fire_and_ice_fight": 0.4875,
        "meteor_impact": 0.39,
        "mind_blown": 0.3575,
        "rocket_launch": 0.3575,
        "diamond_glory": 0.2925,
        "frost_explosion": 0.2925,
    ]

    @Test("the catalogue lists the 30 Schema 5 effects in library order")
    func count() {
        #expect(Self.catalogue.recipeSchema == 5)
        #expect(Self.catalogue.effects.count == 30)
        #expect(Set(Self.ids).count == 30)
        #expect(Self.ids == HaloEmojiCatalogueBook.orderedIDs)
        #expect(Self.library.ids == Self.ids)
    }

    @Test("each effect is a valid shipped Schema 5 recipe with its catalogue identity", arguments: catalogue.effects.map(\.id))
    func shipped(id: String) throws {
        let entry = try #require(Self.catalogue.effects.first { $0.id == id })
        #expect(entry.recipeSchema == 5)
        #expect(entry.recipePath == "recipes/library/\(id).v5.json")
        let data = try Data(contentsOf: Self.root.appendingPathComponent(entry.recipePath))
        let recipe = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let meta = recipe["meta"] as? [String: Any] ?? [:]
        let requires = recipe["requires"] as? [String: Any] ?? [:]
        #expect(recipe["schema"] as? Int == 5 && recipe["id"] as? String == id)
        #expect(meta["name"] as? String == entry.name && meta["category"] as? String == entry.category, "\(id) identity")
        #expect((requires["registry"] as? Int ?? .max) <= EffectCapabilities.registryRevision, "\(id) registry")
        // Sound and touch never gate playback (AGENTS.md principle 3).
        #expect(["optional", "preferred"].contains(requires["audio"] as? String), "\(id) audio is optional or preferred")
        #expect(["optional", "preferred"].contains(requires["haptics"] as? String), "\(id) haptics are optional or preferred")
        #expect(entry.engines.contains("audio") == (recipe["audio"] != nil), "\(id) audio claim")
        #expect(entry.engines.contains("haptic") == (recipe["haptics"] != nil), "\(id) haptic claim")
        #expect(HaloEmojiCatalogueBook.loadErrors[id] == nil, "\(id): \(HaloEmojiCatalogueBook.loadErrors[id] ?? "")")
        #expect(Self.library.definition(id) != nil)
    }

    @Test("each effect plays a whole show on every tier and within its budget", arguments: catalogue.effects.map(\.id))
    func plays(id: String) {
        for tier in EffectTier.allCases {
            let script = EffectScript(effect: id, seed: 7, size: Self.phone, tier: tier, in: Self.library)
            let cost = EffectCost.measure(script, screen: Self.phone)
            #expect(tier.budget.violations(of: cost).isEmpty, "\(id) @\(tier): \(tier.budget.violations(of: cost))")
            #expect(script.duration > 2 && script.duration <= EffectLimits.maximumDuration, "\(id) @\(tier) lasts \(script.duration)")
            #expect(!script.cues.isEmpty && !script.haptics.isEmpty, "\(id) @\(tier) has sound and touch")
            #expect(script.haptics.count <= 28, "\(id) haptic events")
        }
        let script = EffectScript(effect: id, seed: 7, size: Self.phone, in: Self.library)
        #expect(script.back.count + script.light.count + script.front.count >= 20, "\(id) is a real show")
        let brightest = script.flashes.map(\.strength).max() ?? 0
        let ceiling = Self.knownBrightFlashes[id] ?? Self.flashCeiling
        #expect(brightest <= ceiling + 1e-9, "\(id) flash comfort: \(brightest) > \(ceiling)")
        let peaks = script.flashes.filter { $0.strength >= 0.2 }.map(\.time) + script.shakes.filter { $0.amplitude >= 5 }.map(\.time)
        for time in peaks {
            let nearest = script.cues.map { abs($0.time - time) }.min() ?? .infinity
            #expect(nearest <= 0.06, "\(id) peak at \(time)s has a cue")
        }
    }

    @Test("every known bright-flash entry is still over the ceiling (remove it once fixed)")
    func knownFlashes() {
        for (id, recorded) in Self.knownBrightFlashes.sorted(by: { $0.key < $1.key }) {
            #expect(Self.ids.contains(id), "\(id) is in the catalogue")
            let brightest = EffectScript(effect: id, seed: 7, size: Self.phone, in: Self.library).flashes.map(\.strength).max() ?? 0
            #expect(brightest > Self.flashCeiling, "\(id) now flashes at \(brightest): remove it from knownBrightFlashes")
            #expect(recorded > Self.flashCeiling)
        }
    }

    /// A plain fingerprint of a plan (counts, positions, times), enough to see a change of seed.
    static func fingerprint(_ script: EffectScript) -> [Double] {
        let particles = script.back + script.light + script.front
        return [Double(particles.count)] + particles.flatMap { [$0.origin.x, $0.origin.y, $0.delay, $0.size] }
            + script.cues.map(\.time) + script.haptics.map(\.time)
    }

    @Test("same seed, same show; another seed, another show", arguments: catalogue.effects.map(\.id))
    func determinism(id: String) {
        let a = Self.fingerprint(EffectScript(effect: id, seed: 11, size: Self.phone, in: Self.library))
        let b = Self.fingerprint(EffectScript(effect: id, seed: 11, size: Self.phone, in: Self.library))
        let c = Self.fingerprint(EffectScript(effect: id, seed: 12, size: Self.phone, in: Self.library))
        #expect(a == b)
        #expect(a != c)
    }

    @Test("variation stays recognisable: sound keeps its beats and voices across seeds", arguments: catalogue.effects.map(\.id))
    func variation(id: String) {
        let profile = EffectVariationProfile.profile(for: id)
        let base = EffectScript(effect: id, seed: 3, size: Self.phone, in: Self.library)
        for seed: UInt64 in [4, 5, 6] {
            let varied = EffectScript(effect: id, seed: seed, size: Self.phone, variation: .make(seed: seed, profile: profile),
                                      in: Self.library)
            #expect(varied.cues.count == base.cues.count, "\(id) keeps its voices")
            for (x, y) in zip(base.cues.sorted { $0.time < $1.time }, varied.cues.sorted { $0.time < $1.time }) {
                #expect(abs(x.time - y.time) <= 0.25, "\(id) cue drifted from \(x.time) to \(y.time)")
            }
        }
    }

    @Test("subtle plays fewer particles than epic, and both keep the same beats", arguments: catalogue.effects.map(\.id))
    func intensity(id: String) {
        let subtle = EffectScript(effect: id, seed: 7, size: Self.phone, intensity: .subtle, in: Self.library)
        let epic = EffectScript(effect: id, seed: 7, size: Self.phone, intensity: .epic, in: Self.library)
        let count: (EffectScript) -> Int = { $0.back.count + $0.light.count + $0.front.count }
        #expect(count(subtle) < count(epic))
        #expect(subtle.cues.map(\.time) == epic.cues.map(\.time))
    }
}
