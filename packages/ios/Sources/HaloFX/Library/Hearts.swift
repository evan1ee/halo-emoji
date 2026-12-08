import SwiftUI

/// `heart`: a lush layered 3D drawn heart beating with authentic lub-dub warmth, rose vignette breathing, silk bokeh,
/// additive shock rings, and delicate drawn hearts drifting skyward in afterglow.
extension EffectStage {
    // MARK: Hearts

    static let heartSets: [[String]] = [["❤️"], ["💖", "💗", "💕"], ["❤️", "🩷", "🤍"], ["💘", "💝", "❤️"]]  // l10n:exempt: emoji drawn as particles

    mutating func hearts() {
        script.acousticSpace = .intimate
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let beats = [0.22, 0.42, 0.98, 1.18]
        let rose = Color(red: 1, green: 0.28, blue: 0.5)
        let blush = Color(red: 1, green: 0.66, blue: 0.8)
        let gold = Color(red: 1, green: 0.86, blue: 0.62)

        // Intimate rosy warmth framing the screen edges.
        vignette(at: 0.05, color: rose, strength: 0.24, life: 2.8)
        back(.init(kind: .glow, color: rose, origin: center, velocity: .zero, delay: 0.04, life: 2.5, size: 215 * scale))
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick([rose, blush, gold]),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(10, 24) * scale),
                       delay: range(0.1, 0.9), life: range(2.0, 2.9), size: range(14, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Outer translucent halo heart + lush primary beating heart.
        light(.init(kind: .heart, color: blush.opacity(0.65), origin: center, velocity: .zero, delay: 0.02, life: 2.0,
                    size: 162 * scale, twinkle: true, spin: 0.03, swayRate: 2.2, beats: beats))
        front(.init(kind: .heart, color: rose, origin: center, velocity: .zero, delay: 0, life: 2.05,
                    size: 138 * scale, twinkle: true, spin: 0.04, swayRate: 2.2, beats: beats))
        for (index, beat) in beats.enumerated() {
            let strong = index % 2 == 0
            cue(.heartbeat, at: beat, intensity: strong ? 0.92 : 0.64, x: center.x, pitch: strong ? 0.88 : 1.18)
            haptic(.tap, at: beat, intensity: strong ? 0.86 : 0.56, sharpness: strong ? 0.12 : 0.26, duration: 0.05)
            guard strong else { continue }
            light(.init(kind: .ring, color: blush, origin: center, velocity: .zero, delay: beat, life: 0.78, size: 220 * scale))
            let sparks = count(18)
            for spark in 0..<sparks {
                let angle = Double(spark) / Double(sparks) * 2 * .pi
                let speed = range(125, 200) * scale
                script.light.append(.init(kind: .spark, color: spark % 3 == 0 ? gold : blush, origin: center,
                                          velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.4,
                                          delay: beat, life: 0.8, size: 1.8 * scale, trail: 0.09, twinkle: true))
            }
        }
        // Intimate afterglow: purely drawn luminous hearts & heart-confetti drifting upward on gentle breath.
        let heartPalette = [rose, blush, Color(red: 0.96, green: 0.18, blue: 0.36), Color(red: 1, green: 0.45, blue: 0.65)]
        for _ in 0..<count(28) {
            front(.init(kind: .heart, color: pick(heartPalette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.75, 1.08)),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -(height * range(0.32, 0.52))),
                        drag: 0.35, delay: range(0.55, 1.65), life: range(1.6, 2.3), size: range(14, 30) * scale,
                        twinkle: chance(0.35), spin: 0.12, sway: range(10, 24) * scale, swayRate: range(1.8, 3.4),
                        phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.3, intensity: 0.42, x: center.x, pitch: 1.12)
        // Tender major-7th resolution motif (F4-A4-C5-E5).
        motif([(1.32, 0.794, 0.44), (1.50, 1.0, 0.48), (1.68, 1.189, 0.52), (1.92, 1.498, 0.58)], x: center.x)
    }
}
