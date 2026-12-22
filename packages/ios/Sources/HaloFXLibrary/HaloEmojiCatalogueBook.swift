#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

/// The official Halo Emoji v1.0 Schema 5 catalogue bundled in `Resources/CatalogueV5` (ADR-0027, ADR-0030).
/// Every recipe enters through `EffectRecipeReader.readAny` (validated whole or refused whole).
package enum HaloEmojiCatalogueBook {
    /// Catalogue order matching `spec/catalogue/v1.json`.
    package static let orderedIDs: [String] = [
        "firework_burst", "celebration_burst", "firecracker_burst", "red_envelope_rain", "victory_burst",
        "heart_explosion", "kiss_burst", "warm_hug", "heartbreak", "love_support",
        "laugh_explosion", "crying_rain", "rage_burst", "mind_blown", "gratitude_burst",
        "bomb_explosion", "emoji_fight", "lightning_strike", "inferno_burst", "tidal_wave",
        "fire_and_ice_fight", "tornado_chaos", "meteor_impact", "energy_shield", "frost_explosion",
        "rocket_launch", "royal_crown", "money_rain", "diamond_glory", "rose_gift",
        // Promoted AI drafts (ADR-0032).
        "surprise_party", "wilting_rose", "hat_trick", "disco_dancer",
    ]

    package static let loadErrors: [String: String] = {
        var errs: [String: String] = [:]
        for id in orderedIDs {
            let url = Bundle.module.url(forResource: "\(id).v5", withExtension: "json", subdirectory: "CatalogueV5")
                ?? Bundle.module.url(forResource: "\(id).v5", withExtension: "json")
            guard let url, let data = try? Data(contentsOf: url) else {
                errs[id] = "missing resource \(id).v5.json"
                continue
            }
            if case let .failure(refusal) = EffectRecipeReader.readAny(data) {
                errs[id] = refusal.description
            }
        }
        return errs
    }()

    package static let definitions: [EffectDefinition] = {
        var out: [EffectDefinition] = []
        for id in orderedIDs {
            let url = Bundle.module.url(forResource: "\(id).v5", withExtension: "json", subdirectory: "CatalogueV5")
                ?? Bundle.module.url(forResource: "\(id).v5", withExtension: "json")
            guard let url, let data = try? Data(contentsOf: url) else { continue }
            if case let .success(definition) = EffectRecipeReader.readAny(data) {
                out.append(definition)
            }
        }
        return out
    }()
}

extension EffectLibrary {
    /// The official Halo Emoji v1.0 Schema 5 catalogue (30 emoji-first procedural effects, ADR-0030).
    public static let haloEmoji = EffectLibrary(definitions: HaloEmojiCatalogueBook.definitions)
}
