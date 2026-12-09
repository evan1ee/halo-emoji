import Foundation
import HaloFXCore

/// `heart`: a lush layered 3D drawn heart beating with authentic lub-dub warmth, rose vignette breathing, silk bokeh,
/// additive shock rings, and delicate drawn hearts drifting skyward in afterglow.
extension EffectStage {
    // MARK: Hearts

    package static let heartSets: [[String]] = [["❤️"], ["💖", "💗", "💕"], ["❤️", "🩷", "🤍"], ["💘", "💝", "❤️"]]  // l10n:exempt: emoji drawn as particles

    package mutating func hearts() {
        script.acousticSpace = .intimate
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let beats = [0.22, 0.42, 0.98, 1.18]
        let ruby = EffectColor(red: 0.92, green: 0.14, blue: 0.34)
        let rose = EffectColor(red: 1, green: 0.32, blue: 0.52)
        let blush = EffectColor(red: 1, green: 0.64, blue: 0.78)
        let gold = EffectColor(red: 0.98, green: 0.76, blue: 0.36)

        // Intimate rosy warmth framing the screen edges (zero soap-bubble bokeh, zero neon shockwave rings).
        vignette(at: 0.05, color: ruby, strength: 0.22, life: 2.8)
        back(.init(kind: .glow, color: rose, origin: center, velocity: .zero, delay: 0.04, life: 2.5, size: 215 * scale))
        // Lush dimensional beating heart with soft inner radiance.
        light(.init(kind: .heart, color: blush.opacity(0.55), origin: center, velocity: .zero, delay: 0.02, life: 2.0,
                    size: 162 * scale, twinkle: true, spin: 0.03, swayRate: 2.2, beats: beats))
        front(.init(kind: .heart, color: ruby, origin: center, velocity: .zero, delay: 0, life: 2.05,
                    size: 142 * scale, twinkle: true, spin: 0.04, swayRate: 2.2, beats: beats))
        for (index, beat) in beats.enumerated() {
            let strong = index % 2 == 0
            cue(.heartbeat, at: beat, intensity: strong ? 0.92 : 0.64, x: center.x, pitch: strong ? 0.88 : 1.18)
            haptic(.tap, at: beat, intensity: strong ? 0.86 : 0.56, sharpness: strong ? 0.12 : 0.26, duration: 0.05)
            guard strong else { continue }
            back(.init(kind: .glow, color: blush, origin: center, velocity: .zero, delay: beat, life: 0.68, size: 235 * scale))
            let sparks = count(16)
            for spark in 0..<sparks {
                let angle = Double(spark) / Double(sparks) * 2 * .pi
                let speed = range(115, 190) * scale
                front(.init(kind: .star, color: spark % 3 == 0 ? gold : rose, origin: center,
                            velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.5,
                            delay: beat, life: 0.78, size: range(4.0, 7.2) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
            }
        }
        // Intimate afterglow: purely drawn luminous hearts drifting upward on gentle breath.
        let heartPalette = [ruby, rose, blush, EffectColor(red: 0.96, green: 0.18, blue: 0.36)]
        for _ in 0..<count(28) {
            front(.init(kind: .heart, color: pick(heartPalette),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.75, 1.08)),
                        velocity: EffectVector(dx: range(-14, 14) * scale, dy: -(height * range(0.32, 0.52))),
                        drag: 0.35, delay: range(0.55, 1.65), life: range(1.6, 2.3), size: range(14, 30) * scale,
                        twinkle: chance(0.35), spin: 0.12, sway: range(10, 24) * scale, swayRate: range(1.8, 3.4),
                        phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.3, intensity: 0.42, x: center.x, pitch: 1.12)
        motif([(1.32, 0.794, 0.42), (1.52, 1.0, 0.46), (1.72, 1.189, 0.50), (1.96, 1.498, 0.54)], kind: .harp, x: center.x)
    }
}
