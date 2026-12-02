import SwiftUI

/// `star_shower` (D158): the screen darkens to a night sky with twinkling stars, and meteors streak across it, each with its
/// rush of air; the bigger ones leave glittering dust. Ends on a chime.
extension EffectStage {
    static let meteorColors = [Color.white, Color(red: 0.7, green: 0.85, blue: 1), Color(red: 1, green: 0.9, blue: 0.7)]

    mutating func starShower() {
        script.backdrop = 0.68
        for _ in 0..<count(45) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.7)), velocity: .zero,
                        delay: range(0, 0.5), life: range(3.6, 4.3), size: range(0.7, 1.6) * scale, twinkle: true))
        }
        let meteors = count(10)
        let heading = Double.pi * range(0.62, 0.72)  // down and to the left
        for index in 0..<meteors {
            let time = 0.3 + Double(index) / Double(max(meteors, 1)) * 2.8 + range(-0.1, 0.1)
            let start = CGPoint(x: width * range(0.3, 1.15), y: height * range(-0.05, 0.35))
            let speed = range(650, 950) * scale
            let angle = heading + range(-0.06, 0.06)
            let velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            let big = chance(0.3)
            let life = range(0.55, 0.85)
            light(.init(kind: .comet, color: pick(Self.meteorColors), origin: start, velocity: velocity, delay: time, life: life,
                        size: (big ? 2.4 : 1.6) * scale, trail: big ? 0.3 : 0.2))
            cue(.swoosh, at: time, intensity: big ? 0.75 : range(0.35, 0.55), x: start.x)
            guard big else { continue }
            for _ in 0..<count(8) {
                let age = range(0.1, 0.6) * life
                light(.init(kind: .spark, color: Color(red: 1, green: 0.95, blue: 0.8),
                            origin: CGPoint(x: start.x + velocity.dx * age, y: start.y + velocity.dy * age),
                            velocity: CGVector(dx: range(-10, 10) * scale, dy: range(10, 30) * scale), gravity: 40 * scale,
                            delay: time + age, life: range(0.4, 0.7), size: 1.1 * scale, twinkle: true))
            }
        }
        cue(.chime, at: 3.3, intensity: 0.45, x: width / 2)
    }
}
