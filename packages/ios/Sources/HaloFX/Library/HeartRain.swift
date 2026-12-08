import SwiftUI

/// `heart_rain`: purely drawn multi-depth cascade of glossy ruby, rose, and blush hearts drifting through rose bokeh
/// with a romantic breeze swell, delicate major-pentatonic chime melody, and warm heartbeat pulse haptics.
extension EffectStage {
    mutating func heartRain() {
        script.acousticSpace = .intimate
        let palette = [Color(red: 0.96, green: 0.2, blue: 0.4), Color(red: 1, green: 0.4, blue: 0.6),
                       Color(red: 1, green: 0.68, blue: 0.8), Color(red: 1, green: 0.82, blue: 0.72)]
        vignette(at: 0.1, color: palette[1], strength: 0.18, life: 3.4)
        for xFrac in [0.22, 0.5, 0.78] {
            back(.init(kind: .glow, color: palette[1], origin: CGPoint(x: width * xFrac, y: height * 0.14),
                       velocity: CGVector(dx: 0, dy: 14 * scale), delay: range(0, 0.35), life: 3.2, size: 150 * scale))
        }
        // Soft dreamy rose bokeh floating across the depth plane.
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(palette),
                       origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.9)),
                       velocity: CGVector(dx: range(6, 16) * scale, dy: range(14, 34) * scale),
                       delay: range(0, 0.8), life: range(2.4, 3.3), size: range(16, 34) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Three depth layers of purely drawn hearts drifting on a soft diagonal romantic breeze.
        for index in 0..<count(48) {
            let layer = index % 3
            let size = (layer == 0 ? range(12, 18) : (layer == 1 ? range(20, 30) : range(32, 46))) * scale
            let speed = height * (layer == 0 ? range(0.22, 0.30) : (layer == 1 ? range(0.30, 0.40) : range(0.38, 0.48)))
            let isHero = layer == 2 && index % 4 == 0
            front(.init(kind: .heart, color: pick(palette),
                        origin: CGPoint(x: width * range(-0.04, 0.96), y: -size - height * range(0, 0.16)),
                        velocity: CGVector(dx: range(12, 32) * scale, dy: speed), delay: range(0, 1.75),
                        life: range(2.5, 3.2), size: size, twinkle: isHero, spin: range(0.08, 0.22),
                        sway: range(10, 26) * scale, swayRate: range(1.4, 3.0), phase: range(0, 6.28)))
        }
        // Tiny fluttering heart-confetti and rose-gold stars.
        for _ in 0..<count(28) {
            front(.init(kind: .confetti, color: pick(palette),
                        origin: CGPoint(x: width * range(0.04, 0.96), y: -20 * scale),
                        velocity: CGVector(dx: range(8, 28) * scale, dy: height * range(0.25, 0.38)),
                        delay: range(0.15, 1.8), life: range(2.2, 3.0), size: range(5, 8) * scale, trail: 9,
                        spin: range(-4, 4), flip: range(1.2, 2.8), sway: range(10, 22) * scale, swayRate: range(1.8, 3.2),
                        phase: range(0, 6.28)))
        }
        for _ in 0..<count(20) {
            light(.init(kind: .star, color: palette[3],
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.85)),
                        velocity: CGVector(dx: 8 * scale, dy: range(12, 32) * scale), delay: range(0.2, 2.6),
                        life: range(0.6, 1.0), size: range(4, 8.5) * scale, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.06, intensity: 0.45, x: width / 2, pitch: 1.0)
        // Cascading romantic rainfall motif (E5-D5-B4-A4-B4-E5).
        motif([(0.12, 1.498, 0.45), (0.36, 1.335, 0.48), (0.60, 1.122, 0.46),
               (0.86, 1.0, 0.44), (1.16, 1.122, 0.50), (1.46, 1.498, 0.56)])
        cue(.heartbeat, at: 0.55, intensity: 0.55, x: width / 2, pitch: 0.94)
        haptic(.pulse, at: 0.55, intensity: 0.36, sharpness: 0.16, duration: 0.28)
        haptic(.pulse, at: 1.45, intensity: 0.32, sharpness: 0.2, duration: 0.28)
        haptic(.flutter, at: 2.1, intensity: 0.2, sharpness: 0.55, duration: 0.26)
    }
}
