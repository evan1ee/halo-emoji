import SwiftUI

/// `star_shower`: deep cosmic twilight with layered Milky Way nebula ribbons, twinkling starfield, pitched meteors
/// streaking with glowing calligraphic wakes, culminating in a luminous "make-a-wish" starburst bloom.
extension EffectStage {
    static let meteorColors = [Color.white, Color(red: 0.7, green: 0.86, blue: 1), Color(red: 1, green: 0.9, blue: 0.68)]

    mutating func starShower() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.74
        script.backdropColor = Color(red: 0.02, green: 0.03, blue: 0.12)
        // Twin layered Milky Way ribbons + subtle cosmic nebula bokeh.
        back(.init(kind: .ribbon, color: Color(red: 0.36, green: 0.52, blue: 1),
                   origin: CGPoint(x: width / 2, y: height * 0.22), velocity: .zero, delay: 0.04, life: 4.2,
                   size: 145 * scale, sway: 18 * scale, swayRate: 0.6, phase: range(0, 6.28)))
        back(.init(kind: .ribbon, color: Color(red: 0.62, green: 0.42, blue: 0.95),
                   origin: CGPoint(x: width / 2, y: height * 0.32), velocity: .zero, delay: 0.14, life: 4.0,
                   size: 110 * scale, sway: 14 * scale, swayRate: 0.8, phase: range(0, 6.28)))
        for _ in 0..<count(56) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.75)), velocity: .zero,
                        delay: range(0, 0.5), life: range(3.6, 4.3), size: range(0.7, 1.8) * scale, twinkle: true))
        }
        let meteors = max(4, count(11))
        let heading = Double.pi * range(0.62, 0.72)  // down and to the left
        var wishTime = 3.0
        var wishPoint = CGPoint(x: width * 0.42, y: height * 0.36)
        for index in 0..<meteors {
            let isWish = index == meteors - 1
            let time = 0.22 + Double(index) / Double(max(meteors, 1)) * 2.65 + range(-0.08, 0.08)
            let start = CGPoint(x: width * (isWish ? 0.88 : range(0.32, 1.15)), y: height * (isWish ? 0.12 : range(-0.05, 0.35)))
            let speed = range(660, 960) * scale
            let angle = heading + range(-0.05, 0.05)
            let velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            let big = isWish || chance(0.32)
            let life = isWish ? 0.72 : range(0.52, 0.8)
            let color = isWish ? Color(red: 1, green: 0.94, blue: 0.72) : pick(Self.meteorColors)
            light(.init(kind: .comet, color: color, origin: start, velocity: velocity, delay: time, life: life,
                        size: (big ? 2.8 : 1.6) * scale, trail: big ? 0.36 : 0.22))
            cue(.swoosh, at: time, intensity: big ? 0.74 : range(0.34, 0.54), x: start.x, pitch: isWish ? 0.82 : range(0.95, 1.38))
            if big {
                haptic(.tap, at: time + 0.04, intensity: isWish ? 0.52 : 0.24, sharpness: 0.82, duration: 0.04)
            }
            guard big else { continue }
            for _ in 0..<count(10) {
                let age = range(0.1, 0.65) * life
                light(.init(kind: .spark, color: Color(red: 1, green: 0.95, blue: 0.8),
                            origin: CGPoint(x: start.x + velocity.dx * age, y: start.y + velocity.dy * age),
                            velocity: CGVector(dx: range(-14, 14) * scale, dy: range(10, 32) * scale), gravity: 38 * scale,
                            delay: time + age, life: range(0.45, 0.78), size: 1.2 * scale, twinkle: true))
            }
            if isWish {
                wishTime = time + life * 0.52
                wishPoint = CGPoint(x: max(width * 0.2, min(width * 0.8, start.x + velocity.dx * life * 0.52)),
                                    y: max(height * 0.2, min(height * 0.6, start.y + velocity.dy * life * 0.52)))
            }
        }
        // Final "make-a-wish" radiant starburst bloom!
        light(.init(kind: .flash, color: Color(red: 1, green: 0.94, blue: 0.75), origin: wishPoint, velocity: .zero,
                    delay: wishTime, life: 0.55, size: 135 * scale))
        light(.init(kind: .ring, color: Color(red: 0.78, green: 0.9, blue: 1), origin: wishPoint, velocity: .zero,
                    delay: wishTime, life: 0.85, size: 165 * scale))
        light(.init(kind: .star, color: .white, origin: wishPoint, velocity: .zero,
                    delay: wishTime, life: 1.1, size: 28 * scale, spin: 0.6, phase: 0))
        cue(.crystalChoir, at: wishTime, intensity: 0.55, x: wishPoint.x, pitch: 1.12)
        cue(.sparklePing, at: wishTime + 0.06, intensity: 0.72, x: wishPoint.x, pitch: 1.24)
        haptic(.swell, at: wishTime, intensity: 0.36, sharpness: 0.55, duration: 0.42)
        cue(.padSwell, at: 0.15, intensity: 0.35, x: width / 2, pitch: 0.75)
    }
}
