import SwiftUI

/// `hug`: two arms of warm light close in from the sides, a big 🤗 squeezes twice (a warm hum and a long, soft buzz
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
        // Two distinct warm luminous arms + embracing arcs spring in from left and right to meet at center.
        for (index, side) in [-1.0, 1.0].enumerated() {
            let startPoint = CGPoint(x: center.x + side * width * 0.68, y: center.y + range(-22, 22) * scale)
            let meetPoint = CGPoint(x: center.x + side * 24 * scale, y: center.y)
            back(.init(kind: .glow, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0, life: 2.5, size: 225 * scale,
                       motion: .spring(target: meetPoint, stiffness: 5.2, damping: 3.4)))
            back(.init(kind: .arc, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0.06, life: 2.2, size: 96 * scale, trail: .pi * 0.75,
                       sway: 9 * scale, phase: side < 0 ? 0 : .pi,
                       motion: .spring(target: center, stiffness: 5.5, damping: 3.6)))
        }
        let squeezes = [0.55, 1.25]
        // A warm drawn heart glows behind the hug from the first embrace.
        front(.init(kind: .heart, color: warmth[0], origin: center, velocity: .zero, delay: squeezes[0] - 0.06, life: 1.85,
                    size: 196 * scale, twinkle: true, spin: 0.05, swayRate: 2, beats: squeezes.map { $0 - squeezes[0] + 0.06 }))
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: 0.14, life: 2.0, size: 126 * scale, trail: 0,
                    beats: squeezes.map { $0 - 0.14 }))
        for (index, time) in squeezes.enumerated() {
            cue(.squeeze, at: time, intensity: index == 0 ? 0.92 : 0.76, x: center.x, pitch: index == 0 ? 1.0 : 1.08)
            front(.init(kind: .ring, color: warmth[index], origin: center, velocity: .zero, delay: time, life: 0.85, size: 225 * scale))
            let hearts = count(7)
            for heart in 0..<hearts {
                let angle = -.pi / 2 + (Double(heart) / Double(max(hearts - 1, 1)) - 0.5) * 2.2 + range(-0.1, 0.1)
                let speed = range(145, 225) * scale
                front(.init(kind: .glyph, color: .pink, origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 55 * scale, drag: 1.6, delay: time + 0.05, life: range(1.15, 1.55), size: range(18, 30) * scale,
                            trail: Double(1 + random.next() % 2)))
            }
        }
        // Warm golden glints breathing around the embrace.
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), reach = range(70, 155) * scale
            front(.init(kind: .star, color: pick(warmth), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: CGVector(dx: cos(angle) * 12 * scale, dy: sin(angle) * 12 * scale), delay: range(0.45, 1.9),
                        life: range(0.65, 1.05), size: range(5, 9.5) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        cue(.gong, at: 1.65, intensity: 0.38, x: center.x, pitch: 0.85)
    }
}
