#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// Plan helpers that pick particle motions and materials. Core code: colours are read as written (D1), never resolved by
// a platform.

extension EffectScript.Particle {
    /// Re-cast a wave-drifting leaf or petal as a falling plate, using only values it already drew (the seeded stream is
    /// untouched). Fluttering plates glide side to side, descending fastest through the bottom of each swing; tumbling
    /// plates keep their spin and wave. Mixing both regimes is what real leaf fall looks like.
    package enum Plate { case leaf, petal }

    package func fallingPlate(flutter: Bool, plate: Plate = .leaf) -> Self {
        guard flutter, case let .wave(amplitude, frequency) = motion else { return self }
        var copy = self
        // A leaf is heavier and broader: slow, wide swings with deep stalls. A petal is light: quick, shallow, hovering swings.
        let (ampK, rateK, liftK) = plate == .leaf ? (1.35, 0.65, 0.9) : (0.8, 1.0, 0.5)
        copy.motion = .glide(amplitude: amplitude * ampK, rate: frequency * rateK, lift: amplitude * frequency * liftK)
        copy.spin *= 0.12
        copy.sway *= 0.5
        return copy
    }

    /// Bank angle of a gliding particle: it leans into the direction of its lateral swing (0 for other motions).
    package func glideTilt(at age: Double) -> Double {
        guard case let .glide(_, rate, _) = motion else { return 0 }
        return 0.85 * cos(rate * age + phase)
    }
}

extension EffectScript {
    // Thresholds read colours as written (D1). Before D1 they read Apple's Float32 resolution, which moves 0.6, 0.72 and
    // 0.85 up and 0.65 down; the inclusive comparisons keep every authored colour on the side it was on (checked for all
    // effects when the golden plans were re-pinned, MIGRATION_PLAN §4.1).

    /// Warm incandescent colours (red/orange/yellow, not white stars or cool sparks): the sparks that cool as embers.
    package static func isWarmEmber(_ color: EffectColor) -> Bool {
        let c = (r: color.red, g: color.green, b: color.blue)
        return c.r >= 0.85 && c.b < 0.5 && c.r - c.b > 0.45
    }

    /// Gold and silver tones: the confetti colours that should read as metal foil rather than paper.
    package static func isMetallic(_ color: EffectColor) -> Bool {
        let c = (r: color.red, g: color.green, b: color.blue)
        let high = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b)
        let gold = c.r > 0.9 && c.g >= 0.6 && c.b <= 0.65 && c.r - c.b > 0.3
        let silver = low >= 0.72 && high - low < 0.12
        return gold || silver
    }

    /// Opt finished particles of the given kinds into a material. A post-pass, so it draws nothing from the seeded
    /// stream and every position, cue and haptic stays exactly where the choreography put it.
    package mutating func assignMaterial(_ kinds: Set<Particle.Kind>, _ material: Particle.Material,
                                 where filter: (Particle) -> Bool = { _ in true }) {
        func apply(_ layer: inout [Particle]) {
            for index in layer.indices where kinds.contains(layer[index].kind) && filter(layer[index]) {
                layer[index].material = material
            }
        }
        apply(&back); apply(&light); apply(&front)
    }

    /// Flat-sheet confetti shapes (rectangle, disc, streamer, coin, banknote) that flip like foil or paper. Shapes with
    /// their own drawn gradient (stars, sakura, hibiscus) keep it.
    private static let sheetShapes: Set<Int> = [0, 1, 2, 6, 7]

    /// Foil for metallic sheets, paper for the rest; petals, leaves and other drawn shapes keep their own look.
    package mutating func assignSheetMaterials() {
        assignMaterial([.confetti], .foil) { Self.sheetShapes.contains(Int($0.trail)) && Self.isMetallic($0.color) }
        assignMaterial([.confetti], .paper) { Self.sheetShapes.contains(Int($0.trail)) && !Self.isMetallic($0.color) }
    }
}
