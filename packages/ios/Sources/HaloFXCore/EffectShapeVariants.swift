#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Named shape variants (D3): the sub-shapes a kind draws, which schema 1–3 recipes select with the numeric `trail` and
/// schema 4 names (`shape: "orb.moon"`). Each variant's raw value is its legacy `trail`, so the order is permanent: append,
/// never reorder or reuse (AGENTS rule 8). The renderers switch on these enums (`HaloFXVisual/EffectRenderer+*.swift`, and
/// the Web renderer on the same numbers). Emblems are named too, by `EffectEmblem`, with their own settled flag on `trail`.
package enum EffectShapeVariants {
    /// Tumbling paper (`confetti`). Out-of-range values draw a rectangle.
    package enum Confetti: Int, CaseIterable, Sendable {
        case rectangle, circle, streamer, petal, leaf
        case clover, coin, banknote, candy, miniHeart, diamond, sakura, popcorn, goldStar, hibiscus
    }

    /// Volumetric spheres and celestial props (`orb`). Out-of-range values draw the moon.
    package enum Orb: Int, CaseIterable, Sendable {
        case moon, bobaPearl, blackHole, eclipse, discoBall, skyLantern, sunCore
    }

    /// Winged and airborne silhouettes (`butterfly`). Out-of-range values draw a butterfly.
    package enum Butterfly: Int, CaseIterable, Sendable {
        case butterfly, bat, phoenix, seed
    }

    /// Retro pixels (`pixel`). Anything but `chevron` draws a cube.
    package enum Pixel: Int, CaseIterable, Sendable {
        case cube, chevron
    }

    /// Crystalline snowflakes (`flake` with `twinkle`), chosen by `trail` modulo 3. Soft flakes ignore `trail`.
    package enum Flake: Int, CaseIterable, Sendable {
        case dendrite, stellarPlate, fern
    }

    package static let byKind: [(kind: String, variants: [String])] = [
        ("confetti", Confetti.allCases.map { "\($0)" }),
        ("orb", Orb.allCases.map { "\($0)" }),
        ("butterfly", Butterfly.allCases.map { "\($0)" }),
        ("pixel", Pixel.allCases.map { "\($0)" }),
        ("flake", Flake.allCases.map { "\($0)" }),
    ]

    /// The legacy `trail` that selects `variant` of `kind`, nil when there is no such variant.
    package static func legacyTrail(kind: String, variant: String) -> Int? {
        byKind.first { $0.kind == kind }?.variants.firstIndex(of: variant)
    }

    /// The variant a particle's `trail` selects, as the renderers read it: the integer part, `fallback` when out of range.
    package static func variant<V: RawRepresentable & CaseIterable>(_ trail: Double, fallback: V) -> V where V.RawValue == Int {
        V(rawValue: Int(trail)) ?? fallback
    }
}
