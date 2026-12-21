import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXLibrary
import Testing

@Suite("Halo Emoji v1.0 Official Catalogue (Schema 5)")
struct HaloEmojiCatalogueV1Tests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("EffectLibrary.haloEmoji bundles all 34 official v1.0 Schema 5 effects in catalogue order")
    func bundlesAllThirty() {
        #expect(HaloEmojiCatalogueBook.loadErrors.isEmpty, "Load errors: \(HaloEmojiCatalogueBook.loadErrors)")
        #expect(EffectLibrary.haloEmoji.ids.count == 34)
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

    /// When each `pattern` plays: a rhythm is judged like continuous touch, by the voice it rides, as it was while it was
    /// compiled as a flutter.
    static func rhythms(_ id: String) -> [ClosedRange<Double>] {
        (EffectLibrary.haloEmoji.definition(id)?.recipeV5?.hapticEvents ?? []).compactMap { event in
            guard event.kind == "pattern", case let .seconds(start) = event.t else { return nil }
            let every = event.every ?? 0.12, jitter = event.timingJitter ?? 0
            return (start - jitter - 1e-6)...(start + every * 7 + jitter + 1e-6)
        }
    }

    @Test("Every v1.0 Halo Emoji effect keeps touch on its sound: beats within 60 ms of an onset, rhythms and continuous haptics inside a sounding voice",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func avSync(id: String) {
        for seed: UInt64 in [1, 42, 99] {
            let script = EffectScript(effect: id, seed: seed, size: Self.phone, in: .haloEmoji)
            var spans: [Int: (start: Double, end: Double)] = [:]
            func isSounding(at time: Double) -> Bool {
                script.cues.indices.contains { index in
                    guard script.cues[index].time <= time + 0.06 else { return false }
                    let span = spans[index] ?? Self.sounding(script.cues[index])
                    spans[index] = span
                    return time >= span.start - 0.06 && time <= span.end
                }
            }
            let rhythms = Self.rhythms(id)
            for beat in script.haptics {
                switch beat.kind {
                case .tap, .thud:
                    let nearest = script.cues.map { abs($0.time - beat.time) }.min() ?? .infinity
                    if nearest > 0.06, beat.kind == .tap, rhythms.contains(where: { $0.contains(beat.time) }) {
                        #expect(isSounding(at: beat.time), "\(id) seed \(seed): a rhythm's tap at \(beat.time)s has no voice sounding")
                        continue
                    }
                    #expect(nearest <= 0.06, "\(id) seed \(seed): \(beat.kind) at \(beat.time)s is \(Int(nearest * 1000)) ms from a sound")
                case .swell, .pulse, .flutter:
                    #expect(isSounding(at: beat.time), "\(id) seed \(seed): \(beat.kind) at \(beat.time)s starts with no voice sounding")
                }
            }
        }
    }
}
