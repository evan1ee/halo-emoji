import Foundation
import HaloFXCore

/// `star_shower`: quiet cosmic awe watching a Perseid meteor shower — clean deep velvet night sky, subtle diagonal
/// Milky Way starlight dust, rich multi-magnitude starfield, three staggered waves of diagonal shooting stars with
/// ionization debris, culminating in a luminous golden bolide flare (zero aurora stripes, zero shockwave rings).
extension EffectStage {
    package static let meteorColors = [EffectColor.white, EffectColor(red: 0.72, green: 0.88, blue: 1), EffectColor(red: 1, green: 0.90, blue: 0.66)]

    package mutating func starShower() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.78
        script.backdropColor = EffectColor(red: 0.015, green: 0.025, blue: 0.10)
        // Subtle diagonal Milky Way dust wash (soft glows along the celestial diagonal, never horizontal aurora ribbons).
        for step in 0..<4 {
            let u = Double(step) / 3.0
            back(.init(kind: .glow, color: EffectColor(red: 0.22, green: 0.32, blue: 0.68),
                       origin: CGPoint(x: width * (0.85 - 0.68 * u), y: height * (0.12 + 0.46 * u)),
                       velocity: .zero, delay: 0.05 + u * 0.12, life: 4.0, size: 155 * scale))
        }
        for _ in 0..<count(64) {
            light(.init(kind: .spark, color: pick(Self.meteorColors),
                        origin: CGPoint(x: width * unit(), y: height * range(0, 0.78)), velocity: .zero,
                        delay: range(0, 0.45), life: range(3.5, 4.2), size: range(0.65, 1.9) * scale, twinkle: true))
        }
        let meteors = max(5, count(13))
        let heading = Double.pi * range(0.63, 0.71)  // crisp diagonal down-left radiant
        var wishTime = 2.85
        var wishPoint = CGPoint(x: width * 0.42, y: height * 0.36)
        for index in 0..<meteors {
            let isWish = index == meteors - 1
            let time = 0.18 + Double(index) / Double(max(meteors, 1)) * 2.55 + range(-0.07, 0.07)
            let start = CGPoint(x: width * (isWish ? 0.90 : range(0.30, 1.15)), y: height * (isWish ? 0.10 : range(-0.04, 0.36)))
            let speed = range(680, 980) * scale
            let angle = heading + range(-0.04, 0.04)
            let velocity = EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            let big = isWish || chance(0.35)
            let life = isWish ? 0.74 : range(0.50, 0.78)
            let color = isWish ? EffectColor(red: 1, green: 0.94, blue: 0.70) : pick(Self.meteorColors)
            light(.init(kind: .comet, color: color, origin: start, velocity: velocity, delay: time, life: life,
                        size: (big ? 2.9 : 1.6) * scale, trail: big ? 0.40 : 0.24))
            cue(.swoosh, at: time, intensity: big ? 0.68 : range(0.30, 0.50), x: start.x, pitch: isWish ? 0.84 : range(0.95, 1.38))
            guard big else { continue }
            for _ in 0..<count(12) {
                let age = range(0.08, 0.68) * life
                light(.init(kind: .spark, color: EffectColor(red: 1, green: 0.95, blue: 0.78),
                            origin: CGPoint(x: start.x + velocity.dx * age, y: start.y + velocity.dy * age),
                            velocity: EffectVector(dx: range(-14, 14) * scale, dy: range(10, 30) * scale), gravity: 34 * scale,
                            delay: time + age, life: range(0.42, 0.75), size: 1.2 * scale, twinkle: true))
            }
            if isWish {
                wishTime = time + life * 0.50
                wishPoint = CGPoint(x: max(width * 0.22, min(width * 0.78, start.x + velocity.dx * life * 0.50)),
                                    y: max(height * 0.20, min(height * 0.58, start.y + velocity.dy * life * 0.50)))
            }
        }
        // Final hero bolide star-flare (clean optical starburst, zero shockwave ring).
        light(.init(kind: .flash, color: EffectColor(red: 1, green: 0.94, blue: 0.75), origin: wishPoint, velocity: .zero,
                    delay: wishTime, life: 0.52, size: 120 * scale))
        light(.init(kind: .star, color: .white, origin: wishPoint, velocity: .zero,
                    delay: wishTime, life: 1.05, size: 32 * scale, spin: 0.45, phase: 0))
        light(.init(kind: .star, color: EffectColor(red: 0.76, green: 0.90, blue: 1), origin: wishPoint, velocity: .zero,
                    delay: wishTime + 0.04, life: 0.95, size: 20 * scale, spin: -0.45, phase: .pi / 4))
        cue(.crystalChoir, at: wishTime, intensity: 0.52, x: wishPoint.x, pitch: 1.12)
        cue(.shimmer, at: wishTime + 0.05, intensity: 0.58, x: wishPoint.x, pitch: 1.24)
        haptic(.swell, at: wishTime, intensity: 0.22, sharpness: 0.35, duration: 0.38)
        cue(.padSwell, at: 0.14, intensity: 0.34, x: width / 2, pitch: 0.76)
    }
}
