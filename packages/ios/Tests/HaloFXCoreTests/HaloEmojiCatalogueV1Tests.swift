import Foundation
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
}
