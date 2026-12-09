import Foundation
import HaloFXCore

/// `heart_rain`: purely drawn multi-depth cascade of glossy ruby, rose, and blush hearts drifting through rose bokeh
/// with a romantic breeze swell, delicate major-pentatonic chime melody, and warm heartbeat pulse haptics.
extension EffectStage {
    package mutating func heartRain() {
        script.acousticSpace = .intimate
        let palette = [EffectColor(red: 0.92, green: 0.16, blue: 0.36), EffectColor(red: 1, green: 0.36, blue: 0.56),
                       EffectColor(red: 1, green: 0.62, blue: 0.76), EffectColor(red: 0.98, green: 0.76, blue: 0.48)]
        vignette(at: 0.1, color: palette[1], strength: 0.16, life: 3.4)
        for xFrac in [0.22, 0.5, 0.78] {
            back(.init(kind: .glow, color: palette[1], origin: CGPoint(x: width * xFrac, y: height * 0.14),
                       velocity: EffectVector(dx: 0, dy: 14 * scale), delay: range(0, 0.35), life: 3.2, size: 150 * scale))
        }
        // Three depth layers of purely drawn hearts drifting on a soft diagonal romantic breeze (zero bokeh bubbles).
        for index in 0..<count(54) {
            let layer = index % 3
            let size = (layer == 0 ? range(11, 17) : (layer == 1 ? range(20, 30) : range(32, 46))) * scale
            let speed = height * (layer == 0 ? range(0.20, 0.28) : (layer == 1 ? range(0.28, 0.38) : range(0.36, 0.46)))
            let isHero = layer == 2 && index % 4 == 0
            front(.init(kind: .heart, color: pick(palette),
                        origin: CGPoint(x: width * range(-0.04, 0.96), y: -size - height * range(0, 0.16)),
                        velocity: EffectVector(dx: range(12, 32) * scale, dy: speed), delay: range(0, 1.75),
                        life: range(2.5, 3.2), size: size, twinkle: isHero, spin: range(0.08, 0.22),
                        sway: range(10, 26) * scale, swayRate: range(1.4, 3.0), phase: range(0, 6.28)))
        }
        // Tiny fluttering heart-confetti and rose-gold stars.
        for _ in 0..<count(28) {
            front(.init(kind: .confetti, color: pick(palette),
                        origin: CGPoint(x: width * range(0.04, 0.96), y: -20 * scale),
                        velocity: EffectVector(dx: range(8, 28) * scale, dy: height * range(0.25, 0.38)),
                        delay: range(0.15, 1.8), life: range(2.2, 3.0), size: range(5, 8) * scale, trail: 9,
                        spin: range(-4, 4), flip: range(1.2, 2.8), sway: range(10, 22) * scale, swayRate: range(1.8, 3.2),
                        phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            front(.init(kind: .star, color: palette[3],
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.85)),
                        velocity: EffectVector(dx: 8 * scale, dy: range(12, 32) * scale), delay: range(0.2, 2.5),
                        life: range(0.6, 1.0), size: range(3.5, 7.2) * scale, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.06, intensity: 0.44, x: width / 2, pitch: 1.0)
        motif([(0.16, 1.498, 0.42), (0.48, 1.335, 0.44), (0.82, 1.122, 0.44), (1.20, 1.498, 0.48)], kind: .harp)
        haptic(.pulse, at: 0.55, intensity: 0.14, sharpness: 0.10, duration: 0.36)
    }
}
