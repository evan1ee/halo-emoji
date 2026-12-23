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

    /// Reads and validates one release recipe from the bundle.
    package static func read(_ id: String) -> Result<EffectDefinition, EffectRecipeReader.Refusal> {
        let url = Bundle.module.url(forResource: "\(id).v5", withExtension: "json", subdirectory: "CatalogueV5")
            ?? Bundle.module.url(forResource: "\(id).v5", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url) else {
            return .failure(.init(problems: ["missing resource \(id).v5.json"], fallback: nil))
        }
        return EffectRecipeReader.readAny(data)
    }

    /// What is wrong with the bundled catalogue (tests and tools): reads every recipe, so never call it to play one.
    package static let loadErrors: [String: String] = {
        var errs: [String: String] = [:]
        for id in orderedIDs {
            switch read(id) {
            case let .failure(refusal): errs[id] = refusal.description
            case let .success(definition): if definition.id != id { errs[id] = "names itself \(definition.id)" }
            }
        }
        return errs
    }()
}

extension EffectLibrary {
    /// The official Halo Emoji v1.0 Schema 5 catalogue (30 emoji-first procedural effects, ADR-0030). A recipe is read the
    /// first time it is asked for.
    public static let haloEmoji = EffectLibrary(ids: HaloEmojiCatalogueBook.orderedIDs) {
        try? HaloEmojiCatalogueBook.read($0).get()
    }
}
