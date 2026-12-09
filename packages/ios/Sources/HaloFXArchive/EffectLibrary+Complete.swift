#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import HaloFXCore
import HaloFXLibrary

// Every effect, release and archived (`EffectLibrary.complete`), as the default library, for tests and tools that sweep the
// whole catalogue. Core API takes a library explicitly and the runtime always passes one; these overloads live in the
// archive so a release build never plays an archived effect by default.

extension EffectScript {
    /// The show for `effect` among the presets (`EffectLibrary.complete`).
    package init(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, density: Double = 1,
         message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral) {
        self.init(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message, glyphs: glyphs,
                  tier: tier, shadersAvailable: shadersAvailable, variation: variation, in: .complete)
    }
}

extension EffectTextFormation {
    package static func profile(for effect: String) -> Profile { profile(for: effect, in: .complete) }
    package static func explicitProfile(for effect: String) -> Profile? { explicitProfile(for: effect, in: .complete) }
}

extension EffectVariationProfile {
    package static func profile(for effect: String) -> Self { profile(for: effect, in: .complete) }
}
