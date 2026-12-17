import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXLibrary
import Testing

@Suite("Halo Emoji v1.0 Official Catalogue (Schema 5)")
struct HaloEmojiCatalogueV1Tests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("EffectLibrary.haloEmoji bundles all 30 official v1.0 Schema 5 effects in catalogue order")
    func bundlesAllThirty() {
        #expect(HaloEmojiCatalogueBook.loadErrors.isEmpty, "Load errors: \(HaloEmojiCatalogueBook.loadErrors)")
        #expect(EffectLibrary.haloEmoji.ids.count == 30)
        #expect(EffectLibrary.haloEmoji.ids == HaloEmojiCatalogueBook.orderedIDs)
    }

    @Test("Every v1.0 Halo Emoji effect fits tier budgets, duration cap, audio, and haptics",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func fitsBudgetsAndSensoryContract(id: String) {
        for tier in EffectTier.allCases {
            let script = EffectScript(effect: id, seed: 42, size: Self.phone, tier: tier, in: .haloEmoji)
            let cost = EffectCost.measure(script, screen: Self.phone)
            #expect(tier.budget.violations(of: cost).isEmpty, "\(id) @\(tier): \(tier.budget.violations(of: cost))")
            #expect(script.duration >= 2.0 && script.duration <= EffectLimits.maximumDuration,
                    "\(id) @\(tier) duration \(script.duration)")
            #expect(!script.characters.isEmpty, "\(id) has emoji characters")
            #expect(!script.cues.isEmpty, "\(id) has audio cues")
            #expect(!script.haptics.isEmpty, "\(id) has haptics")
        }
    }

    @Test("Every v1.0 Halo Emoji effect is deterministic for identical seed and varies across seeds",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func deterministicAndSeedVaried(id: String) {
        let a = EffectScript(effect: id, seed: 11, size: Self.phone, in: .haloEmoji)
        let b = EffectScript(effect: id, seed: 11, size: Self.phone, in: .haloEmoji)
        let c = EffectScript(effect: id, seed: 12, size: Self.phone, in: .haloEmoji)
        let fp: (EffectScript) -> [Double] = { s in
            let ps = s.back + s.light + s.front
            return [Double(ps.count), Double(s.characters.count)] + ps.flatMap { [$0.origin.x, $0.origin.y, $0.delay, $0.size] }
        }
        #expect(fp(a) == fp(b), "\(id) must be deterministic")
        #expect(fp(a) != fp(c), "\(id) must vary with seed")
    }

    @Test("Every v1.0 Halo Emoji effect defines topic-matched visual.text message support",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func definesTopicMatchedTextFormation(id: String) {
        let script = EffectScript(effect: id, seed: 42, size: Self.phone, in: .haloEmoji)
        let profile = script.customTextProfile
        #expect(profile != nil, "\(id) must define visual.text")
        if let profile {
            #expect(!profile.colors.isEmpty, "\(id) text profile must define colors")
            #expect(profile.anchorY >= 0.18 && profile.anchorY <= 0.82,
                    "\(id) text anchorY \(profile.anchorY) out of bounds")
            #expect(profile.startDelay >= 0 && profile.startDelay <= 2.5,
                    "\(id) text startDelay \(profile.startDelay) out of bounds")
        }
    }

    /// What a cue plays, enough to see any change of voice, start, level or pitch.
    static func sound(_ s: EffectScript) -> [Double] {
        s.cues.flatMap { [$0.time, Double(EffectScript.Cue.Kind.allCases.firstIndex(of: $0.kind) ?? -1), $0.intensity, $0.pitch] }
    }

    @Test("Every v1.0 Halo Emoji effect plays the same sound for a seed, and its sound varies only within bounds",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func soundVariationIsDeterministicAndBounded(id: String) {
        let base = EffectScript(effect: id, seed: 11, size: Self.phone, in: .haloEmoji)
        #expect(Self.sound(base) == Self.sound(EffectScript(effect: id, seed: 11, size: Self.phone, in: .haloEmoji)), "\(id) sound is deterministic")
        for seed: UInt64 in [12, 13, 14] {
            let other = EffectScript(effect: id, seed: seed, size: Self.phone, in: .haloEmoji)
            #expect(other.cues.count == base.cues.count, "\(id) keeps its voices")
            for (x, y) in zip(base.cues, other.cues) {
                #expect(abs(x.time - y.time) <= 0.25, "\(id) cue drifted from \(x.time) to \(y.time)")
                #expect(y.pitch / x.pitch <= 1 + 2 * EffectRecipe.maxPitchJitter + 1e-9
                        && x.pitch / y.pitch <= 1 + 2 * EffectRecipe.maxPitchJitter + 1e-9, "\(id) pitch \(x.pitch) → \(y.pitch)")
            }
        }
    }

    /// When a cue's voice is audible, measured by rendering it alone: (onset, last audible sample).
    static func sounding(_ cue: EffectScript.Cue) -> (start: Double, end: Double) {
        var solo = cue
        solo.time = 0
        let out = EffectSynth.render([solo], duration: 4)
        let last = out.left.indices.last { max(abs(out.left[$0]), abs(out.right[$0])) > 0.002 } ?? 0
        return (cue.time, cue.time + Double(last) / EffectSynth.sampleRate)
    }

    /// Beats that miss the rule in the recipes themselves, independent of seed (found when this test was added): the
    /// `emoji_fight` impact on `lunge_1.peak` is 79 ms after its swoosh onset; the `firecracker_burst` impact at 0.34 s has
    /// no sound of its own. Listed so the rest of the catalogue is held to it; remove an entry when its recipe is fixed.
    static let unsyncedBeats: [String: [Double]] = ["emoji_fight": [0.65], "firecracker_burst": [0.34]]

    @Test("Every v1.0 Halo Emoji effect keeps touch on its sound: beats within 60 ms of an onset, continuous haptics inside a sounding voice",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func avSync(id: String) {
        for seed: UInt64 in [1, 42, 99] {
            let script = EffectScript(effect: id, seed: seed, size: Self.phone, in: .haloEmoji)
            var spans: [Int: (start: Double, end: Double)] = [:]
            for beat in script.haptics {
                switch beat.kind {
                case .tap, .thud:
                    let nearest = script.cues.map { abs($0.time - beat.time) }.min() ?? .infinity
                    let known = Self.unsyncedBeats[id]?.contains { abs($0 - beat.time) < 1e-6 } == true
                    withKnownIssue("\(id): a recipe beat with no onset near it (pre-existing; recipe fix pending)") {
                        #expect(nearest <= 0.06, "\(id) seed \(seed): \(beat.kind) at \(beat.time)s is \(Int(nearest * 1000)) ms from a sound")
                    } when: { known }
                case .swell, .pulse, .flutter:
                    let inside = script.cues.indices.contains { index in
                        guard script.cues[index].time <= beat.time + 0.06 else { return false }
                        let span = spans[index] ?? Self.sounding(script.cues[index])
                        spans[index] = span
                        return beat.time >= span.start - 0.06 && beat.time <= span.end
                    }
                    #expect(inside, "\(id) seed \(seed): \(beat.kind) at \(beat.time)s starts with no voice sounding")
                }
            }
        }
    }
}
