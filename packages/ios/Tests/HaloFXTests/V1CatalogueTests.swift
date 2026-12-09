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

/// The v1.0 catalogue ([HALO_FX_V1_EFFECTS](docs/catalogue/HALO_FX_V1_EFFECTS.md), ADR-0027): every one of the 30 effects
/// is a shipped schema 3 recipe that loads without problems, plays from the registry, and keeps the contract a release
/// effect needs: a full arc inside the five-second limit, sound and touch on its beats, every tier's budget, determinism
/// by seed, bounded variation, and a reader-facing fallback (the Reduce Motion poster). Portable: runs on Linux too.
@Suite("v1.0 catalogue")
struct V1CatalogueTests {
    static let phone = CGSize(width: 390, height: 844)

    struct Catalogue: Decodable {
        struct Effect: Decodable {
            let id: String
            let name: String
            let category: String
            let engines: [String]
        }
        let effects: [Effect]
    }

    static let catalogue: Catalogue = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("spec/catalogue/v1.json")
        return (try? JSONDecoder().decode(Catalogue.self, from: Data(contentsOf: url))) ?? Catalogue(effects: [])
    }()

    static var ids: [String] { catalogue.effects.map(\.id) }

    @Test("the catalogue lists 30 effects")
    func count() {
        #expect(Self.catalogue.effects.count == 30)
        #expect(Set(Self.ids).count == 30)
    }

    @Test("each effect is a valid shipped recipe with its catalogue identity", arguments: catalogue.effects.map(\.id))
    func shipped(id: String) throws {
        let entry = try #require(Self.catalogue.effects.first { $0.id == id })
        let all = try EffectRecipeBook.loaded.get()
        let recipe = try #require(all.first { $0.id == id }, "\(id) has a recipe")
        #expect(recipe.problems.isEmpty, "\(id): \(recipe.problems)")
        #expect(recipe.schema == 3 && recipe.version == 1)
        #expect(recipe.name == entry.name && recipe.category == entry.category)
        #expect(recipe.loop == "once" && recipe.quality?.poster != nil, "\(id) has a Reduce Motion poster")
        #expect(recipe.requires?.audio == "optional" && recipe.requires?.haptics == "optional")
        #expect((recipe.timeline?.acts?.count ?? 0) >= 3, "\(id) has an arc of at least three acts")
        #expect(EffectRegistry.contains(id))
        #expect(EffectTextFormation.explicitProfile(for: id) != nil, "\(id) forms a message")
        #expect(entry.engines.contains("emblem") == recipe.layers.contains { $0.kind == "emblem" }, "\(id) emblem claim")
        #expect(!entry.engines.contains("shapes") || !(recipe.shapes ?? []).isEmpty, "\(id) shapes claim")
        #expect(!entry.engines.contains("flow") || !(recipe.fields ?? []).isEmpty, "\(id) flow claim")
        let distortions: Set<String> = ["swirl", "lens", "shockwave", "ripple", "shimmer"]
        #expect(!entry.engines.contains("distortion") || (recipe.passes ?? []).contains { distortions.contains($0.pass.rawValue) },
                "\(id) distortion claim")
    }

    @Test("each effect plays a whole show on every tier and within its budget", arguments: catalogue.effects.map(\.id))
    func plays(id: String) {
        for tier in EffectTier.allCases {
            let script = EffectScript(effect: id, seed: 7, size: Self.phone, tier: tier)
            let cost = EffectCost.measure(script, screen: Self.phone)
            #expect(tier.budget.violations(of: cost).isEmpty, "\(id) @\(tier): \(tier.budget.violations(of: cost))")
            #expect(script.duration > 2 && script.duration <= EffectLimits.maximumDuration, "\(id) @\(tier) lasts \(script.duration)")
            #expect(!script.cues.isEmpty && !script.haptics.isEmpty, "\(id) @\(tier) has sound and touch")
            #expect(script.haptics.count <= 28, "\(id) haptic events")
        }
        let script = EffectScript(effect: id, seed: 7, size: Self.phone)
        #expect(script.back.count + script.light.count + script.front.count >= 20, "\(id) is a real show")
        #expect(script.flashes.allSatisfy { $0.strength <= 0.2 }, "\(id) flash comfort")
        let peaks = script.flashes.filter { $0.strength >= 0.2 }.map(\.time) + script.shakes.filter { $0.amplitude >= 5 }.map(\.time)
        for time in peaks {
            let nearest = script.cues.map { abs($0.time - time) }.min() ?? .infinity
            #expect(nearest <= 0.06, "\(id) peak at \(time)s has a cue")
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
        let a = Self.fingerprint(EffectScript(effect: id, seed: 11, size: Self.phone))
        let b = Self.fingerprint(EffectScript(effect: id, seed: 11, size: Self.phone))
        let c = Self.fingerprint(EffectScript(effect: id, seed: 12, size: Self.phone))
        #expect(a == b)
        #expect(a != c)
    }

    @Test("variation stays recognisable: sound keeps its beats and voices across seeds", arguments: catalogue.effects.map(\.id))
    func variation(id: String) {
        let profile = EffectVariationProfile.profile(for: id)
        let base = EffectScript(effect: id, seed: 3, size: Self.phone)
        for seed: UInt64 in [4, 5, 6] {
            let varied = EffectScript(effect: id, seed: seed, size: Self.phone, variation: .make(seed: seed, profile: profile))
            #expect(varied.cues.count == base.cues.count, "\(id) keeps its voices")
            for (x, y) in zip(base.cues.sorted { $0.time < $1.time }, varied.cues.sorted { $0.time < $1.time }) {
                #expect(abs(x.time - y.time) <= 0.25, "\(id) cue drifted from \(x.time) to \(y.time)")
            }
        }
    }

    @Test("subtle plays fewer particles than epic, and both keep the same beats", arguments: catalogue.effects.map(\.id))
    func intensity(id: String) {
        let subtle = EffectScript(effect: id, seed: 7, size: Self.phone, intensity: .subtle)
        let epic = EffectScript(effect: id, seed: 7, size: Self.phone, intensity: .epic)
        let count: (EffectScript) -> Int = { $0.back.count + $0.light.count + $0.front.count }
        #expect(count(subtle) < count(epic))
        #expect(subtle.cues.map(\.time) == epic.cues.map(\.time))
    }
}
