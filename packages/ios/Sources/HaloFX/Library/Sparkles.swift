import SwiftUI

/// `sparkles` (D158), an inline effect: four-point stars twinkle over the message's own card for a moment, with a shimmer.
/// Sizes are in points, not scaled: the card is small whatever the screen.
extension EffectStage {
    static let sparklePalettes: [[Color]] = [
        [Color(red: 1, green: 0.8, blue: 0.3), Color(red: 1, green: 0.93, blue: 0.6)],
        [Color(red: 1, green: 0.5, blue: 0.75), Color(red: 0.8, green: 0.6, blue: 1)],
        [Color(red: 0.3, green: 0.85, blue: 1), Color(red: 0.75, green: 0.95, blue: 1)],
    ]

    mutating func sparkles() {
        let palette = pick(Self.sparklePalettes)
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: width * range(0.04, 0.96), y: height * range(0.08, 0.92)),
                        velocity: CGVector(dx: 0, dy: -range(4, 14)), delay: range(0, 1.1), life: range(0.6, 1.0), size: range(5, 12),
                        spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0, intensity: 0.5, x: width / 2)
        cue(.chime, at: 0.25, intensity: 0.35, x: width / 2)
    }
}
