import SwiftUI

/// `sparkles`, an inline effect: four-point stars twinkle over the message's own card for a moment, with a shimmer.
/// Sizes are in points, not scaled: the card is small whatever the screen.
extension EffectStage {
    static let sparklePalettes: [[Color]] = [
        [Color(red: 1, green: 0.8, blue: 0.3), Color(red: 1, green: 0.93, blue: 0.6)],
        [Color(red: 1, green: 0.5, blue: 0.75), Color(red: 0.8, green: 0.6, blue: 1)],
        [Color(red: 0.3, green: 0.85, blue: 1), Color(red: 0.75, green: 0.95, blue: 1)],
    ]

    mutating func sparkles() {
        let palette = pick(Self.sparklePalettes)
        // Choreographed left-to-right diagonal light sweep of four-point glints, diamond shards, and micro sparks.
        let stars = count(24)
        for index in 0..<stars {
            let frac = Double(index) / Double(max(stars - 1, 1))
            let x = width * (0.04 + 0.92 * frac + range(-0.06, 0.06))
            let y = height * range(0.1, 0.9)
            let delay = frac * 0.85 + range(0, 0.22)
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: x, y: y),
                        velocity: CGVector(dx: range(-6, 6), dy: -range(6, 16)), delay: delay, life: range(0.55, 0.95),
                        size: range(5, 13), spin: range(-2.2, 2.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(10) {
            front(.init(kind: .shard, color: pick(palette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.85)),
                        velocity: CGVector(dx: range(-8, 8), dy: -range(4, 14)), delay: range(0.12, 1.0),
                        life: range(0.5, 0.85), size: range(3.5, 7), twinkle: true, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(14) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: range(-12, 12), dy: -range(8, 22)), delay: range(0.05, 1.15),
                        life: range(0.45, 0.75), size: range(1.2, 2.2), twinkle: true))
        }
        cue(.shimmer, at: 0, intensity: 0.45, x: width * 0.25)
        cue(.chime, at: 0.28, intensity: 0.38, x: width * 0.5, pitch: 1.2)
        cue(.windChime, at: 0.58, intensity: 0.35, x: width * 0.78, pitch: 1.35)
    }
}
