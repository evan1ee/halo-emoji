import SwiftUI

/// `hug` (D158): two arms of warm light close in from the sides, a big 🤗 squeezes twice (a warm hum and a long, soft buzz
/// each time) in front of a glowing heart, and little hearts pop out of each squeeze.
extension EffectStage {
    static let hugGlyphs = ["🤗", "💗", "💞"]  // l10n:exempt: emoji drawn as particles
    static let hugWarmth: [[Color]] = [
        [Color(red: 1, green: 0.55, blue: 0.45), Color(red: 1, green: 0.75, blue: 0.5)],
        [Color(red: 1, green: 0.5, blue: 0.7), Color(red: 1, green: 0.7, blue: 0.6)],
        [Color(red: 0.95, green: 0.6, blue: 1), Color(red: 1, green: 0.65, blue: 0.75)],
    ]

    mutating func hug() {
        script.glyphs = Self.hugGlyphs
        let warmth = pick(Self.hugWarmth)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        for (index, side) in [-1.0, 1.0].enumerated() {
            // With drag, a glow travels `velocity / drag` in all: from beyond the edge to the middle.
            let travel = width * 0.75
            back(.init(kind: .glow, color: warmth[index], origin: CGPoint(x: center.x + side * travel, y: center.y + range(-30, 30) * scale),
                       velocity: CGVector(dx: -side * travel * 2.6, dy: 0), drag: 2.6, delay: 0, life: 2.3, size: 230 * scale))
        }
        let squeezes = [0.55, 1.2]
        // A warm drawn heart glows behind the hug from the first squeeze (D159).
        front(.init(kind: .heart, color: warmth[0], origin: center, velocity: .zero, delay: squeezes[0] - 0.05, life: 1.7, size: 200 * scale,
                    twinkle: true, spin: 0.05, swayRate: 2, beats: squeezes.map { $0 - squeezes[0] + 0.05 }))
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: 0.15, life: 1.9, size: 130 * scale, trail: 0,
                    beats: squeezes.map { $0 - 0.15 }))
        for (index, time) in squeezes.enumerated() {
            cue(.squeeze, at: time, intensity: index == 0 ? 0.9 : 0.75, x: width / 2)
            let hearts = count(7)
            for heart in 0..<hearts {
                let angle = -.pi / 2 + (Double(heart) / Double(max(hearts - 1, 1)) - 0.5) * 2.2 + range(-0.1, 0.1)
                let speed = range(150, 230) * scale
                front(.init(kind: .glyph, color: .pink, origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 60 * scale, drag: 1.6, delay: time + 0.05, life: range(1.1, 1.5), size: range(18, 30) * scale,
                            trail: Double(1 + random.next() % 2)))
            }
        }
        // Warm glints around the hug.
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), reach = range(70, 150) * scale
            front(.init(kind: .star, color: pick(warmth), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: CGVector(dx: cos(angle) * 12 * scale, dy: sin(angle) * 12 * scale), delay: range(0.4, 1.8),
                        life: range(0.6, 1.0), size: range(5, 9) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 1.6, intensity: 0.4, x: width / 2)
    }
}
