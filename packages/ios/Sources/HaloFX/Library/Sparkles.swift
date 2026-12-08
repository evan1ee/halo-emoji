import SwiftUI

/// `sparkles`, an inline effect: a luminous calligraphic glint ribbon sweeps across the card with additive four-point
/// stars, diamond shards, an ethereal glass-chime motif, and three crisp diamond-sharp micro-taps.
/// Sizes are in points, not scaled: the card is small whatever the screen.
extension EffectStage {
    static let sparklePalettes: [[Color]] = [
        [Color(red: 1, green: 0.82, blue: 0.32), Color(red: 1, green: 0.95, blue: 0.65)],
        [Color(red: 1, green: 0.52, blue: 0.78), Color(red: 0.82, green: 0.62, blue: 1)],
        [Color(red: 0.32, green: 0.88, blue: 1), Color(red: 0.78, green: 0.96, blue: 1)],
    ]

    mutating func sparkles() {
        script.acousticSpace = .intimate
        let palette = pick(Self.sparklePalettes)
        // Diagonal sweeping shimmer ribbon gliding across the card.
        var sweepPts: [CGPoint] = []
        for step in 0...10 {
            let u = Double(step) / 10.0
            sweepPts.append(CGPoint(x: width * (0.04 + 0.92 * u), y: height * (0.78 - 0.56 * u + 0.14 * sin(u * .pi * 2))))
        }
        stroke(points: sweepPts, color: palette[0], delay: 0.02, life: 1.05, width: 2.2, segment: 0.38, twinkle: true, additive: true)

        let stars = count(24)
        for index in 0..<stars {
            let frac = Double(index) / Double(max(stars - 1, 1))
            let x = width * (0.04 + 0.92 * frac + range(-0.06, 0.06))
            let y = height * range(0.1, 0.9)
            let delay = frac * 0.82 + range(0, 0.2)
            light(.init(kind: .star, color: pick(palette), origin: CGPoint(x: x, y: y),
                        velocity: CGVector(dx: range(-6, 6), dy: -range(6, 16)), delay: delay, life: range(0.55, 0.95),
                        size: range(5.5, 13.5), spin: range(-2.2, 2.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(10) {
            light(.init(kind: .shard, color: pick(palette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.85)),
                        velocity: CGVector(dx: range(-8, 8), dy: -range(4, 14)), delay: range(0.12, 0.98),
                        life: range(0.5, 0.85), size: range(3.5, 7), twinkle: true, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(14) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: range(-12, 12), dy: -range(8, 22)), delay: range(0.05, 1.1),
                        life: range(0.45, 0.75), size: range(1.2, 2.2), twinkle: true))
        }
        // Signature crystalline 4-note rising shimmer motif (E6-G#6-B6-E7).
        motif([(0.04, 2.996, 0.36), (0.22, 3.775, 0.40), (0.40, 4.0, 0.42)], x: nil)
        cue(.crystalChoir, at: 0.14, intensity: 0.42, x: width / 2, pitch: 1.5)
        haptic(.tap, at: 0.08, intensity: 0.16, sharpness: 0.96, duration: 0.03)
        haptic(.tap, at: 0.36, intensity: 0.2, sharpness: 0.96, duration: 0.03)
        haptic(.tap, at: 0.66, intensity: 0.16, sharpness: 0.96, duration: 0.03)
    }
}
