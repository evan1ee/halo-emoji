import CoreGraphics

// The preset library as the default, for code that plays presets. Core API takes a library explicitly; these overloads live
// beside the presets, so the core never names them.

extension EffectScript {
    /// The show for `effect` among the presets (`EffectLibrary.standard`).
    init(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, density: Double = 1,
         message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral) {
        self.init(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message, glyphs: glyphs,
                  tier: tier, shadersAvailable: shadersAvailable, variation: variation, in: .standard)
    }
}

extension EffectTextFormation {
    static func profile(for effect: String) -> Profile { profile(for: effect, in: .standard) }
    static func explicitProfile(for effect: String) -> Profile? { explicitProfile(for: effect, in: .standard) }
}

extension EffectVariationProfile {
    static func profile(for effect: String) -> Self { profile(for: effect, in: .standard) }
}
