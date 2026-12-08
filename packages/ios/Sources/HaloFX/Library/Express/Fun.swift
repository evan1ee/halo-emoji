import SwiftUI

/// Express fun effects: a storm of laughter, a comic BOOM and a cartoon slap.
extension EffectStage {
    /// `lol`: laughing faces bounce up from the bottom in springy arcs, spinning, each launch a little boing.
    mutating func lol() {
        script.glyphs = ["😂", "🤣", "😆", "😹"]  // l10n:exempt: emoji drawn as particles
        let kinds = UInt64(script.glyphs.count)
        let waves = 5
        for wave in 0..<waves {
            let time = 0.1 + Double(wave) * 0.48
            let x = width * range(0.2, 0.8)
            cue(.boing, at: time, intensity: range(0.55, 0.8), x: x, pitch: range(0.85, 1.32))
            for _ in 0..<count(7) {
                let angle = -.pi / 2 + range(-0.45, 0.45)
                let speed = height * range(0.85, 1.2)
                front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: x + range(-30, 30) * scale, y: height * 0.88),
                            velocity: CGVector(dx: cos(angle) * speed * 0.45, dy: sin(angle) * speed), gravity: height * 1.45,
                            delay: time + range(0, 0.12), life: range(1.7, 2.1), size: range(34, 58) * scale,
                            trail: Double(random.next() % kinds), spin: range(-3, 3), phase: range(-0.3, 0.3),
                            motion: .bounce(floorY: height * 0.88, restitution: range(0.52, 0.72))))
            }
        }
        // Little bursts of glee.
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick([Color.yellow, .orange, Color(red: 1, green: 0.85, blue: 0.4)]),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.15, 0.85)), velocity: .zero, delay: range(0.4, 2.6),
                        life: range(0.4, 0.7), size: range(5, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.honk, at: 1.15, intensity: 0.48, x: width * 0.35, pitch: 1.25)
        cue(.pop, at: 1.9, intensity: 0.45, x: width * 0.7, pitch: 1.2)
    }

    /// `boom`: a comic-book explosion: jagged yellow and red bursts slam in with a bang, speed lines and smoke shoot out.
    mutating func boom() {
        script.glyphs = ["💥"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let hit = 0.2
        cue(.bang, at: hit, intensity: 1, x: center.x)
        cue(.bassDrop, at: hit + 0.02, intensity: 0.85, x: center.x, pitch: 0.88)
        shake(at: hit, amplitude: 14, life: 0.42, frequency: 34)
        script.flashes.append(.init(time: hit, color: .white, strength: 0.48, life: 0.25))
        let spin = range(-0.15, 0.15)
        front(.init(kind: .burst, color: Color(red: 0.95, green: 0.15, blue: 0.1), origin: center, velocity: .zero, delay: hit, life: 1.9,
                    size: 175 * scale, spin: spin, phase: range(0, 6.28)))
        front(.init(kind: .burst, color: Color(red: 1, green: 0.85, blue: 0.1), origin: center, velocity: .zero, delay: hit + 0.05, life: 1.85,
                    size: 125 * scale, spin: -spin, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: hit + 0.1, life: 1.75, size: 110 * scale, trail: 0,
                    beats: [0.25]))
        // Speed lines, then smoke, then a scatter of comic sparks.
        for index in 0..<count(22) {
            let angle = Double(index) / Double(max(count(22), 1)) * 2 * .pi + range(-0.08, 0.08)
            let speed = range(900, 1300) * scale
            let start = CGPoint(x: center.x + cos(angle) * 120 * scale, y: center.y + sin(angle) * 120 * scale)
            front(.init(kind: .drop, color: Color(white: 0.12).opacity(0.75), origin: start, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 3, delay: hit + 0.02, life: 0.45, size: range(2, 4) * scale, trail: 0.06))
        }
        for _ in 0..<count(14) {
            let angle = range(0, 2 * .pi), speed = range(60, 160) * scale
            back(.init(kind: .smoke, color: Color(white: 0.55), origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 30 * scale),
                       drag: 1.4, delay: hit + range(0.05, 0.3), life: range(1.4, 2.0), size: range(40, 70) * scale))
        }
        for _ in 0..<count(30) {
            let angle = range(0, 2 * .pi), speed = range(250, 520) * scale
            front(.init(kind: .confetti, color: pick([Color.yellow, .red, .orange, .black]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 500 * scale, drag: 2.2, delay: hit,
                        life: range(1.2, 1.7), size: range(5, 9) * scale, trail: 0, spin: range(-8, 8), flip: range(1, 3), phase: range(0, 6.28)))
        }
    }

    /// `slap`: a hand whooshes in from the side and lands in the middle with a smack, a comic burst and stars spinning round.
    mutating func slap() {
        script.glyphs = ["🖐️", "💫"]  // l10n:exempt: emoji drawn as particles
        let side: Double = chance(0.5) ? 1 : -1
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let hit = 0.42
        cue(.swoosh, at: 0.05, intensity: 0.8, x: center.x + side * width * 0.4)
        // The smack behind the hand: a burst and a ring.
        front(.init(kind: .burst, color: Color(red: 1, green: 0.9, blue: 0.2), origin: center, velocity: .zero, delay: hit, life: 0.9,
                    size: 150 * scale, spin: 0.2, phase: range(0, 6.28)))
        front(.init(kind: .ring, color: .orange, origin: center, velocity: .zero, delay: hit, life: 0.6, size: 190 * scale))
        shake(at: hit, amplitude: 10, life: 0.32, frequency: 32)
        // Fast spring slap in from the side, slamming to center with elastic recoil.
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x + side * width * 0.9, y: center.y - 30 * scale),
                    velocity: .zero, delay: 0.0, life: 1.55, size: 120 * scale, trail: 0, phase: side * 0.3, beats: [hit],
                    motion: .spring(target: center, stiffness: 10.5, damping: 5.5)))
        cue(.clap, at: hit, intensity: 1, x: center.x)
        script.flashes.append(.init(time: hit, color: .white, strength: 0.32, life: 0.18))
        // Dizzy stars orbiting in a true circular halo above the impact.
        for index in 0..<5 {
            let angle = Double(index) / 5 * 2 * .pi
            front(.init(kind: .glyph, color: .yellow, origin: center,
                        velocity: .zero, delay: hit + 0.22, life: 1.55, size: 30 * scale, trail: 1, phase: angle,
                        motion: .orbital(center: CGPoint(x: center.x, y: center.y - 108 * scale),
                                         startRadius: 68 * scale, radialVelocity: 0, angularVelocity: 4.8)))
        }
        for _ in 0..<count(24) {
            let angle = range(0, 2 * .pi), speed = range(180, 380) * scale
            front(.init(kind: .star, color: pick([Color.yellow, .orange, .white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.5, delay: hit, life: range(0.5, 0.8),
                        size: range(5, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.boing, at: hit + 0.35, intensity: 0.5, x: center.x)
        cue(.shimmer, at: hit + 0.5, intensity: 0.35, x: center.x)
    }
}
