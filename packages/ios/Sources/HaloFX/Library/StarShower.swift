import SwiftUI

/// `star_shower`: the screen darkens to a night sky with twinkling stars, and meteors streak across it, each with its
/// rush of air; the bigger ones leave glittering dust. Ends on a chime.
extension EffectStage {
    static let meteorColors = [Color.white, Color(red: 0.7, green: 0.85, blue: 1), Color(red: 1, green: 0.9, blue: 0.7)]

    mutating func starShower() {
        script.backdrop = 0.72
        script.backdropColor = Color(red: 0.02, green: 0.03, blue: 0.12)
        // Soft breathing Milky Way band across the upper sky.
        back(.init(kind: .ribbon, color: Color(red: 0.42, green: 0.58, blue: 1),
                   origin: CGPoint(x: width / 2, y: height * 0.24), velocity: .zero, delay: 0.05, life: 4.1,
                   size: 135 * scale, sway: 18 * scale, swayRate: 0.65, phase: range(0, 6.28)))
        for _ in 0..<count(52) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.72)), velocity: .zero,
                        delay: range(0, 0.5), life: range(3.6, 4.3), size: range(0.7, 1.7) * scale, twinkle: true))
        }
        let meteors = count(11)
        let heading = Double.pi * range(0.62, 0.72)  // down and to the left
        for index in 0..<meteors {
            let time = 0.25 + Double(index) / Double(max(meteors, 1)) * 2.85 + range(-0.1, 0.1)
            let start = CGPoint(x: width * range(0.3, 1.15), y: height * range(-0.05, 0.35))
            let speed = range(650, 960) * scale
            let angle = heading + range(-0.06, 0.06)
            let velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            let big = index == meteors - 1 || chance(0.32)
            let life = range(0.55, 0.85)
            let color = pick(Self.meteorColors)
            light(.init(kind: .comet, color: color, origin: start, velocity: velocity, delay: time, life: life,
                        size: (big ? 2.6 : 1.6) * scale, trail: big ? 0.34 : 0.2))
            cue(.swoosh, at: time, intensity: big ? 0.75 : range(0.35, 0.55), x: start.x, pitch: big ? 0.9 : range(1.0, 1.25))
            guard big else { continue }
            if index == meteors - 1 {
                cue(.sparklePing, at: time + 0.18, intensity: 0.65, x: width * 0.45, pitch: 1.15)
            }
            for _ in 0..<count(10) {
                let age = range(0.1, 0.65) * life
                light(.init(kind: .spark, color: Color(red: 1, green: 0.95, blue: 0.8),
                            origin: CGPoint(x: start.x + velocity.dx * age, y: start.y + velocity.dy * age),
                            velocity: CGVector(dx: range(-14, 14) * scale, dy: range(10, 32) * scale), gravity: 38 * scale,
                            delay: time + age, life: range(0.45, 0.75), size: 1.2 * scale, twinkle: true))
            }
        }
        cue(.harp, at: 3.15, intensity: 0.5, x: width / 2, pitch: 1.1)
    }
}
