import Foundation
import HaloFXCore

/// `sparkles`, an inline effect: champagne-gold fairy dust with a smooth curved S-arc trail and crisp front-layer
/// four-point stars + diamond facets engineered for high contrast on BOTH light and dark message bubbles.
/// Sizes are in points, not scaled: the card is small whatever the screen.
extension EffectStage {
    package static let sparklePalettes: [[EffectColor]] = [
        [EffectColor(red: 0.95, green: 0.68, blue: 0.12), EffectColor(red: 1, green: 0.84, blue: 0.32)],
        [EffectColor(red: 0.92, green: 0.34, blue: 0.66), EffectColor(red: 0.72, green: 0.44, blue: 0.96)],
        [EffectColor(red: 0.14, green: 0.68, blue: 0.96), EffectColor(red: 0.42, green: 0.84, blue: 1)],
    ]

    package mutating func sparkles() {
        script.acousticSpace = .intimate
        let palette = pick(Self.sparklePalettes)
        // Smooth 24-sample calligraphic S-arc dust trail in front (legible on light mode) + soft light partner.
        var sweepPts: [CGPoint] = []
        for step in 0...24 {
            let u = Double(step) / 24.0
            sweepPts.append(CGPoint(x: width * (0.04 + 0.92 * u), y: height * (0.76 - 0.52 * u + 0.12 * sin(u * .pi * 2))))
        }
        stroke(points: sweepPts, color: palette[0], delay: 0.02, life: 1.1, width: 2.0, segment: 0.36, twinkle: true, additive: false)
        stroke(points: sweepPts, color: palette[1], delay: 0.04, life: 1.05, width: 1.6, segment: 0.32, twinkle: false, additive: true)

        // Primary 4-point stars in `front` so they sparkle crisply on white chat bubbles as well as dark cards.
        let stars = count(24)
        for index in 0..<stars {
            let frac = Double(index) / Double(max(stars - 1, 1))
            let x = width * (0.04 + 0.92 * frac + range(-0.06, 0.06))
            let y = height * range(0.1, 0.9)
            let delay = frac * 0.82 + range(0, 0.2)
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: x, y: y),
                        velocity: EffectVector(dx: range(-6, 6), dy: -range(6, 16)), delay: delay, life: range(0.55, 0.95),
                        size: range(6.0, 14.0), spin: range(-2.0, 2.0), phase: range(0, 6.28)))
        }
        for _ in 0..<count(10) {
            front(.init(kind: .shard, color: pick(palette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.85)),
                        velocity: EffectVector(dx: range(-8, 8), dy: -range(4, 14)), delay: range(0.12, 0.98),
                        life: range(0.5, 0.85), size: range(3.8, 7.2), twinkle: true, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(12) {
            light(.init(kind: .spark, color: palette[1], origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.9)),
                        velocity: EffectVector(dx: range(-12, 12), dy: -range(8, 22)), delay: range(0.05, 1.1),
                        life: range(0.45, 0.75), size: range(1.3, 2.3), twinkle: true))
        }
        cue(.shimmer, at: 0.02, intensity: 0.44, x: width * 0.35, pitch: 1.28)
        cue(.sparklePing, at: 0.28, intensity: 0.46, x: width * 0.65, pitch: 1.48)
        cue(.crystalChoir, at: 0.16, intensity: 0.36, x: width / 2, pitch: 1.52)
        haptic(.tap, at: 0.12, intensity: 0.14, sharpness: 0.94, duration: 0.03)
        haptic(.tap, at: 0.44, intensity: 0.16, sharpness: 0.94, duration: 0.03)
    }
}
