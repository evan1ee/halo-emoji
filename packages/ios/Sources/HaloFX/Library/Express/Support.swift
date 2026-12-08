import SwiftUI

/// Express support effects: high five, thank you and you got this.
extension EffectStage {
    /// `high_five`: two hands rush in from the sides and meet in the middle with a clap, a ring of light and a spray of stars.
    mutating func highFive() {
        script.glyphs = ["🫸", "🫷", "🙌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let meet = 0.5
        for (index, side) in [-1.0, 1.0].enumerated() {
            let reach = width * 0.6
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x + side * (reach + 34 * scale), y: center.y),
                        velocity: .zero, delay: 0, life: 0.88, size: 96 * scale,
                        trail: Double(index), beats: [meet],
                        motion: .spring(target: CGPoint(x: center.x + side * 34 * scale, y: center.y), stiffness: 9.5, damping: 5.2)))
        }
        cue(.swoosh, at: 0.05, intensity: 0.5, x: width / 2)
        cue(.clap, at: meet, intensity: 1, x: center.x)
        shake(at: meet, amplitude: 7, life: 0.26, frequency: 30)
        script.flashes.append(.init(time: meet, color: Color(red: 1, green: 0.95, blue: 0.8), strength: 0.3, life: 0.2))
        front(.init(kind: .ring, color: Color(red: 1, green: 0.75, blue: 0.2), origin: center, velocity: .zero, delay: meet, life: 0.7, size: 170 * scale))
        front(.init(kind: .ring, color: Color(red: 1, green: 0.5, blue: 0.4), origin: center, velocity: .zero, delay: meet + 0.1, life: 0.8, size: 250 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: center, velocity: CGVector(dx: 0, dy: -60 * scale), drag: 1.5, delay: meet + 0.35,
                    life: 1.9, size: 110 * scale, trail: 2, beats: [0.5]))
        let palette = [Color.yellow, .orange, Color(red: 1, green: 0.5, blue: 0.4), .white]
        for _ in 0..<count(36) {
            let angle = range(0, 2 * .pi), speed = range(200, 460) * scale
            front(.init(kind: .star, color: pick(palette), origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.2, delay: meet, life: range(0.6, 1.0), size: range(5, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        for _ in 0..<count(30) {
            let angle = range(-.pi, 0), speed = range(250, 520) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: meet + 0.35,
                     palette: palette, gravity: 450 * scale, drag: 2)
        }
        cue(.pop, at: meet + 0.38, intensity: 0.6, x: center.x, pitch: 1.15)
        cue(.applause, at: meet + 0.45, intensity: 0.55, x: center.x)
    }

    /// `thank_you`: a warm glow, 🙏 bowing twice, and golden motes and petals rising softly around it.
    mutating func thankYou() {
        script.glyphs = ["🙏"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let bows = [0.7, 1.6]
        back(.init(kind: .glow, color: Color(red: 1, green: 0.75, blue: 0.4), origin: center, velocity: .zero, delay: 0, life: 3.4, size: 230 * scale))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x, y: center.y + 42 * scale), velocity: .zero,
                    delay: 0.1, life: 3.1, size: 120 * scale, trail: 0, beats: bows.map { $0 - 0.1 },
                    motion: .spring(target: center, stiffness: 4.5, damping: 3.4)))
        for time in bows { cue(.squeeze, at: time, intensity: 0.55, x: center.x) }
        for _ in 0..<count(36) {
            let angle = range(0, 2 * .pi), reach = range(60, 170) * scale
            front(.init(kind: .star, color: pick(Self.goldPalette + [.white]), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: CGVector(dx: 0, dy: -range(20, 50) * scale), delay: range(0.3, 2.6), life: range(0.7, 1.2),
                        size: range(4, 8) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(24) {
            front(.init(kind: .confetti, color: pick([Color(red: 1, green: 0.8, blue: 0.6), Color(red: 1, green: 0.7, blue: 0.75), Color(red: 1, green: 0.88, blue: 0.6)]),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.75, 1.0)), velocity: CGVector(dx: range(-10, 10) * scale, dy: -height * range(0.12, 0.2)),
                        delay: range(0.2, 2.0), life: range(2.0, 2.6), size: range(7, 10) * scale, trail: 3, spin: range(-1.5, 1.5),
                        flip: range(0.5, 1), sway: range(10, 20) * scale, swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.gong, at: 0.22, intensity: 0.45, x: center.x, pitch: 1.05)
        cue(.harp, at: 1.35, intensity: 0.42, x: center.x, pitch: 1.0)
    }

    /// `you_got_this`: 💪 flexes in with a fanfare, then a column of stars and confetti shoots up behind it like a cheer.
    mutating func youGotThis() {
        script.glyphs = ["💪", "⭐️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let flexes = [0.45, 0.95]
        cue(.fanfare, at: 0.1, intensity: 0.72, x: center.x, pitch: 1.06)
        back(.init(kind: .ray, color: Color(red: 1, green: 0.7, blue: 0.3), origin: center, velocity: .zero, delay: 0.2, life: 2.6, size: 300 * scale,
                   trail: 12, spin: -0.3, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x, y: center.y + 70 * scale), velocity: .zero, delay: 0.05, life: 2.6,
                    size: 120 * scale, trail: 0, beats: flexes.map { $0 - 0.05 },
                    motion: .spring(target: center, stiffness: 8.5, damping: 4.2)))
        for time in flexes { cue(.pop, at: time, intensity: 0.6, x: center.x, pitch: 1.1) }
        let cheer = 0.95
        for _ in 0..<count(12) {
            front(.init(kind: .flame, color: Color(red: 1, green: 0.55, blue: 0.15),
                        origin: CGPoint(x: center.x + range(-70, 70) * scale, y: height * 0.95),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -height * range(0.45, 0.72)),
                        delay: cheer + range(0, 0.35), life: range(0.75, 1.15), size: range(14, 24) * scale, phase: range(0, 6.28)))
        }
        for _ in 0..<count(40) {
            let angle = -.pi / 2 + range(-0.35, 0.35), speed = height * range(0.7, 1.05)
            front(.init(kind: .star, color: pick(Self.goldPalette + [Color(red: 1, green: 0.5, blue: 0.3)]), origin: CGPoint(x: center.x, y: height * 0.95),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: height * 0.5, drag: 1.2,
                        delay: cheer + range(0, 0.4), life: range(1.0, 1.5), size: range(6, 11) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        for _ in 0..<count(6) {
            front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: center.x + range(-80, 80) * scale, y: height * 0.95),
                        velocity: CGVector(dx: range(-60, 60) * scale, dy: -height * range(0.8, 1.0)), gravity: height * 0.55, drag: 1,
                        delay: cheer + range(0, 0.3), life: 1.6, size: range(24, 36) * scale, trail: 1, spin: range(-2, 2)))
        }
        cue(.bassDrop, at: cheer, intensity: 0.72, x: center.x, pitch: 1.15)
        cue(.applause, at: cheer + 0.18, intensity: 0.6, x: center.x)
    }
}
