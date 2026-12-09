import Foundation

/// Named shape variants (D3): the sub-shapes a kind draws, which schema 1–3 recipes select with the numeric `trail` and
/// schema 4 names (`shape: "orb.moon"`). Order is the legacy `trail` value, so it is permanent: append, never reorder.
/// The renderers (`HaloFXVisual/EffectRenderer.swift`, and the Web renderer) switch on that value. Emblems are named too,
/// by `EffectEmblem`, with their own settled flag on `trail`.
package enum EffectShapeVariants {
    package static let byKind: [(kind: String, variants: [String])] = [
        ("confetti", ["rectangle", "circle", "streamer", "petal", "leaf"]),
        ("orb", ["moon", "bobaPearl", "blackHole", "eclipse", "discoBall", "skyLantern", "sunCore"]),
        ("butterfly", ["butterfly", "bat", "phoenix", "seed"]),
        ("pixel", ["cube", "chevron"]),
    ]

    /// The legacy `trail` that selects `variant` of `kind`, nil when there is no such variant.
    package static func legacyTrail(kind: String, variant: String) -> Int? {
        byKind.first { $0.kind == kind }?.variants.firstIndex(of: variant)
    }
}
