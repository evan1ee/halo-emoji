import SwiftUI

/// `balloons`: three parallax depth layers of glossy balloons rising through dreamy pastel bokeh; some pop mid-air
/// with size-pitched pops, star glints, confetti puffs, and crisp tactile feedback.
extension EffectStage {
    static let balloonColors = [Color(red: 0.95, green: 0.25, blue: 0.32), Color(red: 1, green: 0.62, blue: 0.2),
                                Color(red: 1, green: 0.84, blue: 0.25), Color(red: 0.28, green: 0.78, blue: 0.48),
                                Color(red: 0.28, green: 0.56, blue: 1), Color(red: 0.72, green: 0.4, blue: 0.96),
                                Color(red: 1, green: 0.45, blue: 0.72)]

    mutating func balloons() {
        script.acousticSpace = .outdoor
        // Soft sunlit bokeh drifting gently upward for depth-of-field warmth.
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(Self.balloonColors),
                       origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.25, 0.95)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(16, 36) * scale),
                       delay: range(0, 0.8), life: range(2.4, 3.4), size: range(18, 36) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        var popCount = 0
        for index in 0..<count(18) {
            let layer = index % 3
            let size = (layer == 0 ? range(26, 34) : (layer == 1 ? range(36, 46) : range(48, 58))) * scale
            let start = range(1.06, 1.16)
            let rise = layer == 0 ? range(0.22, 0.28) : (layer == 1 ? range(0.28, 0.35) : range(0.34, 0.42))
            let origin = CGPoint(x: width * range(0.06, 0.94), y: height * start)
            let color = pick(Self.balloonColors)
            var balloon = EffectScript.Particle(kind: .balloon, color: color, origin: origin,
                                                velocity: CGVector(dx: range(-9, 9) * scale, dy: -height * rise),
                                                delay: range(0, 1.2), life: (start + 0.2) / rise, size: size,
                                                sway: range(7, 18) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28))
            if chance(0.35) || (index == 4 && popCount == 0) {
                let popAt = (start - range(0.16, 0.44)) / rise
                if balloon.delay + popAt < 4.0 {
                    balloon.life = popAt
                    pop(balloon, at: popAt, layer: layer)
                    popCount += 1
                }
            }
            front(balloon)
        }
        for _ in 0..<count(22) {
            confetti(at: CGPoint(x: width * unit(), y: -20 - 120 * unit() * scale),
                     velocity: CGVector(dx: range(-30, 30) * scale, dy: range(50, 120) * scale), time: range(0.2, 1.4),
                     palette: Self.balloonColors, gravity: 110 * scale, drag: 1.3)
        }
        cue(.breeze, at: 0.04, intensity: 0.34, x: width / 2, pitch: 1.08)
        // Buoyant playful rising motif (C5-E5-G5-C6).
        motif([(0.14, 1.189, 0.46), (0.28, 1.498, 0.50), (0.42, 1.782, 0.54), (0.58, 2.378, 0.58)], x: width / 2)
        haptic(.flutter, at: 0.12, intensity: 0.22, sharpness: 0.65, duration: 0.25)
    }

    private mutating func pop(_ balloon: EffectScript.Particle, at age: Double, layer: Int) {
        let point = balloon.position(at: age)
        let time = balloon.delay + age
        light(.init(kind: .flash, color: balloon.color, origin: point, velocity: .zero, delay: time, life: 0.16, size: 46 * scale))
        light(.init(kind: .ring, color: balloon.color, origin: point, velocity: .zero, delay: time, life: 0.38, size: 74 * scale))
        for _ in 0..<count(12) {
            let angle = range(0, 2 * .pi)
            let speed = range(120, 260) * scale
            confetti(at: point, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: time,
                     palette: [balloon.color, .white], gravity: 260 * scale, drag: 2.6)
        }
        // Bigger foreground balloons pop deeper; small distant ones snap higher.
        let pitch = layer == 0 ? range(1.22, 1.45) : (layer == 1 ? range(0.98, 1.18) : range(0.76, 0.94))
        cue(.pop, at: time, intensity: 0.88, x: point.x, pitch: pitch)
        haptic(.tap, at: time, intensity: layer == 2 ? 0.65 : 0.42, sharpness: 0.9, duration: 0.04)
    }
}
