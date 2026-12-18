import CoreGraphics
import Foundation
import SwiftUI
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

/// Randomize at creation, deterministic at playback: the variation system's twelve acceptance properties, identity
/// preservation across the whole catalogue, and the cross-platform conformance vectors.
@Suite("Effect variation")
struct EffectVariationTests {
    static let phone = CGSize(width: 390, height: 844)

    /// Version 1 by default: these are version 1's acceptance properties (nothing but intensities, colours and drift move).
    /// Version 2's per-send performance may also thin fine particles and turn drift; its contract is checked below and in
    /// `PerSendSeedTests` (ADR-0031).
    static func varied(_ effect: String, seed: UInt64, version: Int = 1) -> EffectScript {
        EffectScript(effect: effect, seed: seed, size: Self.phone,
                     variation: .make(seed: seed, profile: .profile(for: effect), version: version))
    }

    // 1, 2. Fresh instances differ; a fixed seed reproduces its configuration exactly.
    @Test("different instances get different variations; the same seed gets the same one")
    func creation() {
        let seeds = (1...200).map { UInt64($0) &* 0x9E37_79B9_7F4A_7C15 }
        let variations = seeds.map { EffectVariation.make(seed: $0, profile: .fire) }
        #expect(Set(variations.map(\.energy)).count == 200)
        #expect(EffectVariation.make(seed: 42, profile: .fire) == EffectVariation.make(seed: 42, profile: .fire))
        #expect(EffectVariation.make(seed: 42, profile: .fire) != EffectVariation.make(seed: 43, profile: .fire))
    }

    // 3, 11. Same seed and show time, same temporal value, at any frame rate.
    @Test("temporal variation is a function of show time alone, so frame rate never changes it")
    func frameRateIndependent() {
        let v = EffectVariation.make(seed: 7, profile: .fire)
        for k in 0...60 {
            let t = Double(k) / 60  // every 60 Hz frame is also a 120 Hz frame
            #expect(v.temporal(at: t, index: 3) == v.temporal(at: Double(2 * k) / 120, index: 3))
            #expect(v.temporal(at: t, index: 3) == EffectVariation.make(seed: 7, profile: .fire).temporal(at: t, index: 3))
        }
    }

    // 4, 5. Streams are independent: a profile change moves only what it changes; sound never moves a particle.
    @Test("changing one parameter or one subsystem leaves every other draw where it was")
    func independentStreams() {
        var windless = EffectVariationProfile.fire
        windless.wind = 0
        let a = EffectVariation.make(seed: 9, profile: .fire), b = EffectVariation.make(seed: 9, profile: windless)
        #expect(a.energy == b.energy && a.hue == b.hue && a.warmth == b.warmth && a.flicker == b.flicker)
        #expect(a.windX != 0 && b.windX == 0)
        // The visual stream ignores the instance variation: the composition is identical, only its reading changes.
        let neutral = EffectScript(effect: "campfire", seed: 9, size: Self.phone)
        let varied = Self.varied("campfire", seed: 9)
        #expect(neutral.light.map(\.origin) == varied.light.map(\.origin))
        #expect(neutral.light.map(\.delay) == varied.light.map(\.delay))
    }

    // 6. Events vary by their own identifier, independent of other events.
    @Test("an event's energy depends only on the seed and its time slot")
    func eventVariation() {
        let v = EffectVariation.make(seed: 11, profile: .celebration)
        #expect(v.eventEnergy(at: 1.0) == v.eventEnergy(at: 1.0))
        #expect(v.eventEnergy(at: 0.99) == v.eventEnergy(at: 1.0), "one moment: the same 30 ms slot")
        let energies = stride(from: 0.0, through: 4.0, by: 0.25).map { v.eventEnergy(at: $0) }
        #expect(Set(energies).count > 10, "repeated events differ")
        for e in energies { #expect(abs(e / v.energy - 1) <= EffectVariationProfile.celebration.eventJitter + 1e-9) }
    }

    // 7. Continuity: no frame-to-frame jumps.
    @Test("temporal noise is continuous")
    func continuity() {
        let v = EffectVariation.make(seed: 3, profile: .fire)
        var worst = 0.0
        var previous = v.temporal(at: 0, index: 5)
        for k in 1...600 {
            let value = v.temporal(at: Double(k) / 120, index: 5)
            worst = max(worst, abs(value - previous))
            previous = value
        }
        #expect(worst < v.flicker * 0.2, "largest step between 120 Hz frames: \(worst)")
        #expect(worst > 0, "and it does move")
    }

    // 8. Spatial distributions are natural: even, but never a grid.
    @Test("the shared disc distribution is even without being regular")
    func spatial() {
        var rng = SplitMix(seed: 5)
        let points = EffectDistribution.disc(count: 200, center: .zero, radius: 100) { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
        let nearest = points.indices.map { i in
            points.indices.filter { $0 != i }.map { hypot(points[$0].x - points[i].x, points[$0].y - points[i].y) }.min() ?? 0
        }
        let mean = nearest.reduce(0, +) / Double(nearest.count)
        let spread = (nearest.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(nearest.count)).squareRoot() / mean
        let cell = (Double.pi * 100 * 100 / 200).squareRoot()
        #expect(spread > 0.08, "irregular (a lattice would be ~0): \(spread)")
        #expect(nearest.min() ?? 0 > cell * 0.15, "no clumps")
    }

    // 9. Cross-modal correlation: one moment's energy drives its picture, sound and touch together.
    @Test("a bigger moment is bigger in every modality at once")
    func crossModal() throws {
        let base = EffectScript(effect: "fireworks", seed: 1, size: Self.phone)
        let boom = try #require(base.cues.first { $0.kind == .boom || $0.kind == .bang })
        var low = EffectVariation.neutral, high = EffectVariation.neutral
        low.energy = 0.85
        high.energy = 1.15
        low.seed = 1
        high.seed = 1
        let quiet = EffectScript(effect: "fireworks", seed: 1, size: Self.phone, variation: low)
        let loud = EffectScript(effect: "fireworks", seed: 1, size: Self.phone, variation: high)
        func cue(_ s: EffectScript) -> Double { s.cues.first { $0.time == boom.time && $0.kind == boom.kind }?.intensity ?? 0 }
        func speed(_ s: EffectScript) -> Double { s.light.map { hypot($0.velocity.dx, $0.velocity.dy) }.reduce(0, +) }
        func buzz(_ s: EffectScript) -> Double { s.haptics.map(\.intensity).reduce(0, +) }
        #expect(cue(quiet) < cue(loud) || cue(loud) == 1)
        #expect(speed(quiet) < speed(base) && speed(base) < speed(loud))
        #expect(buzz(quiet) <= buzz(loud))
        // Timing never moves with energy: the picture, sound and touch stay on the same beats.
        #expect(quiet.cues.map(\.time) == loud.cues.map(\.time) && quiet.haptics.map(\.time) == loud.haptics.map(\.time))
    }

    // 10. Artistic boundaries.
    @Test("variation stays inside every profile's bounds and the hard ceilings")
    func boundaries() {
        let families: [EffectVariationProfile] = [.standard, .fire, .smoke, .cosmic, .weather, .celebration, .symbolic]
        for profile in families {
            for seed in UInt64(1)...UInt64(400) {
                let v = EffectVariation.make(seed: seed &* 2_654_435_761, profile: profile)
                #expect(v.energy >= profile.energy[0] - 1e-12 && v.energy <= profile.energy[1] + 1e-12)
                #expect(abs(v.hue) <= profile.hue + 1e-12 && abs(v.warmth) <= profile.warmth + 1e-12)
                #expect(hypot(v.windX, v.windY) <= profile.wind + 1e-9)
                #expect(v.flicker <= profile.flicker + 1e-12)
            }
        }
        #expect(EffectVariation.make(seed: 3, profile: .symbolic).hue == 0, "symbolic colours never vary")
        var wild = EffectVariationProfile.standard
        wild.energy = [0.1, 5]
        wild.hue = 90
        wild.flicker = 2
        let clamped = wild.clamped()
        #expect(clamped.energy == [0.75, 1.25] && clamped.hue == 15 && clamped.flicker == 0.3)
    }

    // 12. Serialization.
    @Test("a variation survives a round trip through JSON exactly")
    func serialization() throws {
        let v = EffectVariation.make(seed: 0xDEAD_BEEF, profile: .weather)
        let data = try JSONEncoder().encode(v)
        #expect(try JSONDecoder().decode(EffectVariation.self, from: data) == v)
        #expect(v.version == EffectVariation.currentVersion)
    }

    // Identity: the whole catalogue, every family.
    @Test("every effect keeps its identity under variation: counts, timing and the message never change, budgets hold")
    func catalogueIdentity() {
        for id in EffectLibrary.complete.ids {
            let neutral = EffectScript(effect: id, seed: 7, size: Self.phone)
            let varied = Self.varied(id, seed: 7)
            #expect(neutral.particleCount == varied.particleCount, "\(id) count")
            #expect(neutral.duration == varied.duration, "\(id) duration")
            #expect((neutral.back + neutral.light + neutral.front).map(\.delay) == (varied.back + varied.light + varied.front).map(\.delay))
            #expect(neutral.cues.map(\.time) == varied.cues.map(\.time) && neutral.haptics.map(\.time) == varied.haptics.map(\.time))
            #expect(EffectBudget.standard.violations(of: EffectCost.measure(varied, screen: Self.phone)).isEmpty, "\(id) budget")
            // Version 2: counts may only fall (within the thinning ceiling), sound and touch keep their moments, budgets hold.
            let take = Self.varied(id, seed: 7, version: 2)
            let ceiling = EffectVariationProfile.Performance.ceilings.thin
            #expect(take.particleCount <= neutral.particleCount
                    && Double(take.particleCount) >= Double(neutral.particleCount) * (1 - ceiling) - 1, "\(id) v2 count")
            #expect(neutral.cues.map(\.time) == take.cues.map(\.time) && neutral.haptics.map(\.time) == take.haptics.map(\.time), "\(id) v2")
            #expect(neutral.characters.map(\.id) == take.characters.map(\.id), "\(id) v2 characters")
            #expect(EffectBudget.standard.violations(of: EffectCost.measure(take, screen: Self.phone)).isEmpty, "\(id) v2 budget")
        }
        let messaged = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "Hi", glyphs: CoreTextGlyphRasterizer(),
                                    variation: .make(seed: 7, profile: .celebration))
        let plain = EffectScript(effect: "fireworks", seed: 7, size: Self.phone, message: "Hi", glyphs: CoreTextGlyphRasterizer())
        #expect(messaged.textParticles.map(\.target) == plain.textParticles.map(\.target), "the message is invariant")
    }

    @Test("families are declared by the definition, never guessed from the id (D6); a recipe can override its profile")
    func profiles() throws {
        #expect(EffectLibrary.complete.definition("aurora")?.family == .cosmic)
        #expect(EffectLibrary.complete.definition("fire_and_smoke")?.family == .fire)
        #expect(EffectLibrary.complete.definition("kite_festival")?.family == .standard)

        // The same recipe under a fiery name varies by what its definition declares, not by its id.
        let recipe = try #require(EffectArchive.recipes.recipe("fire_and_smoke"))
        #expect(recipe.variation?.profile == nil)
        var library = EffectLibrary.empty
        try library.register(recipe, as: "campfire_flames")
        #expect(library.definition("campfire_flames")?.family == .standard)
        #expect(EffectVariationProfile.profile(for: "campfire_flames", in: library) == .standard)
        #expect(EffectVariationProfile.profile(for: "fire_and_smoke", in: .complete) == .fire)

        let spec = try JSONDecoder().decode(EffectRecipe.VariationSpec.self,
                                            from: Data(#"{"profile": "cosmic", "hue": 40, "invariant": ["wind"]}"#.utf8))
        let profile = spec.profile(default: .standard)
        #expect(profile.hue == 15 && profile.invariant.contains(.wind) && profile.energy == EffectVariationProfile.cosmic.energy)
    }

    @Test("every release recipe names its variation family; the archive's frozen table names only archived effects")
    func familyTables() {
        for recipe in EffectRecipeBook.recipes {
            #expect(recipe.variation?.profile.flatMap(EffectVariationProfile.Family.init(rawValue:)) != nil, "\(recipe.id)")
        }
        #expect(Set(EffectArchive.families.keys).isSubset(of: Set(EffectLibrary.archive.ids)))
        for definition in EffectLibrary.complete.definitions {
            #expect(definition.family == EffectArchive.families[definition.id] ?? .standard, "\(definition.id)")
        }
    }

    @Test("playback is deterministic: an instance replays exactly")
    func replay() {
        let a = Self.varied("aurora", seed: 77), b = Self.varied("aurora", seed: 77)
        #expect((a.back + a.light + a.front).map { "\($0.color)\($0.velocity)" } == (b.back + b.light + b.front).map { "\($0.color)\($0.velocity)" })
        #expect(a.cues == b.cues && a.haptics == b.haptics && a.variation == b.variation)
    }

    // MARK: Cross-platform conformance

    /// The vectors every platform's Experience Core must reproduce: SplitMix, stream derivation, value noise, fbm, the
    /// instance variation and event energies. iOS checks itself against the committed file; the Web core checks against
    /// the same file. `HALO_WRITE_CONFORMANCE=1` (as `TEST_RUNNER_HALO_WRITE_CONFORMANCE`) rewrites it after a deliberate,
    /// versioned change.
    static var conformanceURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "spec/conformance/experience_core_v1.json")
    }

    static func vectors() -> [String: Any] {
        func hex(_ v: UInt64) -> String { String(v, radix: 16) }
        var splitmix: [[String: Any]] = []
        for seed: UInt64 in [0, 1, 42, 0xDEAD_BEEF, .max] {
            var rng = SplitMix(seed: seed)
            splitmix.append(["seed": hex(seed), "next": (0..<4).map { _ in hex(rng.next()) }])
        }
        let derive: [[String: Any]] = [(42, 1), (42, 2), (7, EffectStreams.playback), (7, EffectStreams.event), (7, EffectStreams.temporal)]
            .map { ["seed": hex($0.0), "salt": hex($0.1), "value": hex(EffectNoise.derive($0.0, $0.1))] }
        let noise: [[String: Any]] = [(0.3, 1.7, 0.5, UInt64(9)), (12.25, -3.5, 2, 9), (100.1, 0.01, 0, 0xABCD)].map {
            ["x": $0.0, "y": $0.1, "z": $0.2, "seed": hex($0.3), "value": EffectNoise.value($0.0, $0.1, $0.2, $0.3),
             "fbm": EffectNoise.fbm($0.0, $0.1, $0.2, $0.3, octaves: 4)]
        }
        let families: [(String, EffectVariationProfile)] = [("standard", .standard), ("fire", .fire), ("symbolic", .symbolic)]
        var variations: [[String: Any]] = []
        for (name, profile) in families {
            for seed: UInt64 in [1, 42, 0xC0FFEE] {
                let v = EffectVariation.make(seed: seed, profile: profile, version: 1)
                variations.append(["profile": name, "seed": hex(seed), "energy": v.energy, "hue": v.hue, "warmth": v.warmth,
                                   "windX": v.windX, "windY": v.windY, "flicker": v.flicker, "temporalSeed": hex(v.temporalSeed),
                                   "eventEnergy": [0.0, 0.4, 1.2, 3.33].map { v.eventEnergy(at: $0) },
                                   "temporal": [0.0, 0.5, 2.25].map { v.temporal(at: $0, index: 4) }])
            }
        }
        // This file is the version 1 derivation (ADR-0006); version 2's performance has its own (send_seed_v1.json).
        return ["version": 1, "splitmix": splitmix, "derive": derive, "noise": noise,
                "variation": variations]
    }

    @Test("the Experience Core matches the committed cross-platform conformance vectors")
    func conformance() throws {
        let computed = Self.vectors()
        if ProcessInfo.processInfo.environment["HALO_WRITE_CONFORMANCE"] == "1" {
            try FileManager.default.createDirectory(at: Self.conformanceURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: computed, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: Self.conformanceURL)
            return
        }
        let data = try Data(contentsOf: Self.conformanceURL)
        let stored = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Self.matches(stored, computed), "Experience Core output diverged from \(Self.conformanceURL.lastPathComponent)")
    }

    static func matches(_ a: Any, _ b: Any) -> Bool {
        switch (a, b) {
        case let (x as [String: Any], y as [String: Any]):
            return Set(x.keys) == Set(y.keys) && x.keys.allSatisfy { key in x[key].flatMap { a in y[key].map { matches(a, $0) } } ?? false }
        case let (x as [Any], y as [Any]):
            return x.count == y.count && zip(x, y).allSatisfy { matches($0, $1) }
        case let (x as String, y as String):
            return x == y
        case let (x as NSNumber, y as NSNumber):
            return abs(x.doubleValue - y.doubleValue) <= 1e-12 * max(1, abs(x.doubleValue))
        default:
            return false
        }
    }
}
