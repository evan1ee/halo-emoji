import SwiftUI

/// `balloons`: balloons float up from the bottom, swaying on their strings; some pop on the way up with a bang, a puff
/// of paper and a tap; a little paper drifts down from the top.
extension EffectStage {
    static let balloonColors = [Color(red: 0.95, green: 0.25, blue: 0.3), Color(red: 1, green: 0.62, blue: 0.2),
                                Color(red: 1, green: 0.84, blue: 0.25), Color(red: 0.3, green: 0.75, blue: 0.45),
                                Color(red: 0.3, green: 0.55, blue: 1), Color(red: 0.7, green: 0.4, blue: 0.95),
                                Color(red: 1, green: 0.45, blue: 0.7)]

    mutating func balloons() {
        for index in 0..<count(18) {
            // 3 depth layers: smaller slower distant balloons, medium midground, larger faster foreground.
            let layer = index % 3
            let size = (layer == 0 ? range(26, 34) : (layer == 1 ? range(36, 46) : range(48, 58))) * scale
            let start = range(1.06, 1.16)
            let rise = layer == 0 ? range(0.22, 0.28) : (layer == 1 ? range(0.28, 0.35) : range(0.34, 0.42))
            let origin = CGPoint(x: width * range(0.06, 0.94), y: height * start)
            let color = pick(Self.balloonColors)
            var balloon = EffectScript.Particle(kind: .balloon, color: color, origin: origin,
                                                velocity: CGVector(dx: range(-9, 9) * scale, dy: -height * rise),
                                                delay: range(0, 1.25), life: (start + 0.2) / rise, size: size,
                                                sway: range(7, 18) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28))
            if chance(0.32) {
                let popAt = (start - range(0.14, 0.42)) / rise
                if balloon.delay + popAt < 4.1 {
                    balloon.life = popAt
                    pop(balloon, at: popAt)
                }
            }
            front(balloon)
        }
        // A light sprinkle of paper from the top while they rise.
        for _ in 0..<count(24) {
            confetti(at: CGPoint(x: width * unit(), y: -20 - 120 * unit() * scale),
                     velocity: CGVector(dx: range(-30, 30) * scale, dy: range(50, 120) * scale), time: range(0.2, 1.4),
                     palette: Self.balloonColors, gravity: 110 * scale, drag: 1.3)
        }
        cue(.breeze, at: 0.05, intensity: 0.35, x: width / 2)
        cue(.chime, at: 0.2, intensity: 0.5, x: width / 2, pitch: 1.15)
    }

    private mutating func pop(_ balloon: EffectScript.Particle, at age: Double) {
        let point = balloon.position(at: age)
        let time = balloon.delay + age
        light(.init(kind: .flash, color: balloon.color, origin: point, velocity: .zero, delay: time, life: 0.16, size: 42 * scale))
        front(.init(kind: .ring, color: balloon.color, origin: point, velocity: .zero, delay: time, life: 0.38, size: 68 * scale))
        for _ in 0..<count(12) {
            let angle = range(0, 2 * .pi)
            let speed = range(120, 260) * scale
            confetti(at: point, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: time,
                     palette: [balloon.color, .white], gravity: 260 * scale, drag: 2.6)
        }
        cue(.pop, at: time, intensity: 0.85, x: point.x, pitch: range(0.85, 1.3))
    }
}
