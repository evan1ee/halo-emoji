#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

extension EffectLibrary {
    /// The release catalogue (ADR-0027, ADR-0030): the Schema 5 Halo Emoji recipes in `Resources/CatalogueV5`, in catalogue
    /// order. A value, so registering into a copy never changes it.
    public static let standard = EffectLibrary.haloEmoji
}

/// The release ids, for code written before `EffectLibrary` (Halo's catalog test). New code uses `EffectLibrary.standard`
/// or its own library.
///
/// Adding a release effect: author a Schema 5 recipe in `recipes/library/`, copy to `Resources/CatalogueV5/`, add it to
/// `spec/catalogue/v1.json`, and pass the acceptance tests (docs/quality/EFFECT_ACCEPTANCE.md).
public enum EffectRegistry {
    /// The IDs the engine can play, in registry order.
    public static var ids: [String] { EffectLibrary.standard.ids }

    public static func contains(_ id: String) -> Bool { EffectLibrary.standard.contains(id) }

    package static func definition(_ id: String) -> EffectDefinition? { EffectLibrary.standard.definition(id) }
}

extension EffectScript {
    /// Convenience initializer resolving `effect` against `EffectLibrary.standard`.
    package init(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, density: Double = 1,
                 message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
                 shadersAvailable: Bool = true, variation: EffectVariation = .neutral, enforcesTier: Bool = true) {
        self.init(effect: effect, seed: seed, size: size, intensity: intensity, density: density,
                  message: message, glyphs: glyphs, tier: tier, shadersAvailable: shadersAvailable,
                  variation: variation, enforcesTier: enforcesTier, in: .standard)
    }
}

extension EffectVariationProfile {
    package static func profile(for effect: String) -> EffectVariationProfile {
        profile(for: effect, in: .standard)
    }
}

extension EffectTextFormation {
    package static func explicitProfile(for effect: String) -> EffectTextFormation.Profile? {
        explicitProfile(for: effect, in: .standard)
    }

    package static func profile(for effect: String) -> EffectTextFormation.Profile {
        profile(for: effect, in: .standard)
    }
}
