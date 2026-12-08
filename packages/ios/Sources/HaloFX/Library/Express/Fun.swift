import SwiftUI

/// Express fun effects: a storm of laughter, a comic BOOM and a cartoon slap.
extension EffectStage {
    /// `lol`: escalating comedic waves of bouncing laughing faces spraying cyan tears-of-joy droplets, bubbly marimba
    /// giggle cascades, pitch-varied spring boings, and joyful bouncy haptics.
    mutating func lol() {
        script.acousticSpace = .studio
        script.glyphs = ["😂", "🤣", "😆", "😹"]  // l10n:exempt: emoji drawn as particles
        let kinds = UInt64(script.glyphs.count)
        let waves = 5
        for wave in 0..<waves {
            let time = 0.08 + Double(wave) * 0.46
            let x = width * range(0.2, 0.8)
            let pitch = 0.82 + Double(wave) * 0.13
            cue(.boing, at: time, intensity: range(0.56, 0.82), x: x, pitch: pitch)
            haptic(.tap, at: time, intensity: 0.36 + Double(wave) * 0.06, sharpness: 0.48, duration: 0.04)
            // Comic yellow joy burst on the centerpiece wave!
            if wave == 2 {
                front(.init(kind: .burst, color: Color(red: 1, green: 0.88, blue: 0.2), origin: CGPoint(x: x, y: height * 0.56),
                            velocity: .zero, delay: time + 0.12, life: 0.72, size: 115 * scale, spin: 0.35, phase: range(0, 6.28)))
                cue(.laughChime, at: time + 0.08, intensity: 0.78, x: x, pitch: 1.08)
            }
            for _ in 0..<count(7) {
                let angle = -.pi / 2 + range(-0.45, 0.45)
                let speed = height * range(0.86, 1.22)
                front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: x + range(-30, 30) * scale, y: height * 0.88),
                            velocity: CGVector(dx: cos(angle) * speed * 0.45, dy: sin(angle) * speed), gravity: height * 1.45,
                            delay: time + range(0, 0.12), life: range(1.7, 2.1), size: range(34, 58) * scale,
                            trail: Double(random.next() % kinds), spin: range(-3, 3), phase: range(-0.3, 0.3),
                            motion: .bounce(floorY: height * 0.88, restitution: range(0.52, 0.72))))
            }
            // Spraying cyan tears-of-joy droplets arcing outward!
            for _ in 0..<count(6) {
                let side: Double = chance(0.5) ? 1 : -1
                front(.init(kind: .drop, color: Color(red: 0.35, green: 0.82, blue: 1),
                            origin: CGPoint(x: x + side * 16 * scale, y: height * 0.65),
                            velocity: CGVector(dx: side * range(120, 260) * scale, dy: -range(180, 340) * scale),
                            gravity: 540 * scale, delay: time + range(0.08, 0.25), life: range(0.55, 0.85),
                            size: range(2.2, 3.8) * scale, trail: 0.05))
            }
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick([Color.yellow, .orange, Color(red: 1, green: 0.85, blue: 0.4)]),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.15, 0.85)), velocity: .zero, delay: range(0.35, 2.55),
                        life: range(0.4, 0.7), size: range(5, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.laughChime, at: 0.2, intensity: 0.68, x: width * 0.35, pitch: 0.96)
        cue(.pop, at: 2.05, intensity: 0.48, x: width * 0.7, pitch: 1.32)
    }

    /// `boom`: brief coiled anticipation tremor -> colossal layered comic explosion with speed lines, smoke, crimson edge
    /// shock vignette, heavy sub-bass slam, and seismic haptic thud.
    mutating func boom() {
        script.acousticSpace = .studio
        script.glyphs = ["💥"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let hit = 0.24
        // Coiled 0.2s anticipation tension right before detonation.
        haptic(.swell, at: 0.02, intensity: 0.38, sharpness: 0.6, duration: 0.2)
        shake(at: 0.05, amplitude: 2.5, life: 0.18, frequency: 42)
        cue(.bang, at: hit, intensity: 1, x: center.x, pitch: 0.94)
        cue(.bassDrop, at: hit + 0.01, intensity: 0.92, x: center.x, pitch: 0.84)
        shake(at: hit, amplitude: 15, life: 0.44, frequency: 34)
        haptic(.thud, at: hit, intensity: 1.0, sharpness: 0.42, duration: 0.3)
        script.flashes.append(.init(time: hit, color: .white, strength: 0.52, life: 0.26))
        vignette(at: hit, color: Color(red: 1, green: 0.22, blue: 0.08), strength: 0.36, life: 0.95)
        let spin = range(-0.15, 0.15)
        front(.init(kind: .burst, color: Color(red: 0.95, green: 0.15, blue: 0.1), origin: center, velocity: .zero, delay: hit, life: 1.9,
                    size: 185 * scale, spin: spin, phase: range(0, 6.28)))
        front(.init(kind: .burst, color: Color(red: 1, green: 0.86, blue: 0.12), origin: center, velocity: .zero, delay: hit + 0.04, life: 1.85,
                    size: 132 * scale, spin: -spin, phase: range(0, 6.28)))
        front(.init(kind: .burst, color: .white, origin: center, velocity: .zero, delay: hit + 0.07, life: 0.55,
                    size: 76 * scale, spin: spin * 1.5, phase: range(0, 6.28)))
        light(.init(kind: .ring, color: Color(red: 1, green: 0.65, blue: 0.15), origin: center, velocity: .zero, delay: hit, life: 0.65, size: 250 * scale))
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: hit + 0.12, life: 1.75, size: 108 * scale, trail: 0,
                    beats: [0.22]))
        for index in 0..<count(24) {
            let angle = Double(index) / Double(max(count(24), 1)) * 2 * .pi + range(-0.08, 0.08)
            let speed = range(920, 1_350) * scale
            let start = CGPoint(x: center.x + cos(angle) * 120 * scale, y: center.y + sin(angle) * 120 * scale)
            front(.init(kind: .drop, color: Color(white: 0.12).opacity(0.78), origin: start, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 3, delay: hit + 0.02, life: 0.45, size: range(2, 4.2) * scale, trail: 0.06))
        }
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(65, 175) * scale
            back(.init(kind: .smoke, color: Color(white: 0.55), origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 30 * scale),
                       drag: 1.4, delay: hit + range(0.05, 0.3), life: range(1.4, 2.0), size: range(42, 74) * scale, phase: range(0, 6.28)))
        }
        for _ in 0..<count(32) {
            let angle = range(0, 2 * .pi), speed = range(260, 540) * scale
            front(.init(kind: .confetti, color: pick([Color.yellow, .red, .orange, .black]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 500 * scale, drag: 2.2, delay: hit,
                        life: range(1.2, 1.7), size: range(5, 9) * scale, trail: 0, spin: range(-8, 8), flip: range(1, 3), phase: range(0, 6.28)))
        }
    }

    /// `slap`: sweeping motion-blur windup -> snappy slap impact + flash + shake -> comedic beat -> orbiting dizzy stars & wobble boing.
    mutating func slap() {
        script.acousticSpace = .studio
        script.glyphs = ["🖐️", "💫"]  // l10n:exempt: emoji drawn as particles
        let side: Double = chance(0.5) ? 1 : -1
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let hit = 0.42
        cue(.swoosh, at: 0.05, intensity: 0.82, x: center.x + side * width * 0.4, pitch: 1.18)
        haptic(.swell, at: 0.08, intensity: 0.26, sharpness: 0.55, duration: 0.28)
        // Calligraphic speed-arc trailing the incoming hand!
        var arcPts: [CGPoint] = []
        for step in 0...10 {
            let u = Double(step) / 10.0
            arcPts.append(CGPoint(x: center.x + side * width * 0.72 * (1 - u), y: center.y - 44 * scale * sin(u * .pi)))
        }
        stroke(points: arcPts, color: Color(red: 1, green: 0.92, blue: 0.6), delay: 0.04, life: 0.52,
               width: 6 * scale, segment: 0.42, twinkle: false, additive: true)

        front(.init(kind: .burst, color: Color(red: 1, green: 0.9, blue: 0.2), origin: center, velocity: .zero, delay: hit, life: 0.92,
                    size: 158 * scale, spin: 0.2, phase: range(0, 6.28)))
        light(.init(kind: .ring, color: .orange, origin: center, velocity: .zero, delay: hit, life: 0.62, size: 205 * scale))
        shake(at: hit, amplitude: 11, life: 0.34, frequency: 32)
        haptic(.thud, at: hit, intensity: 0.98, sharpness: 0.85, duration: 0.12)
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x + side * width * 0.9, y: center.y - 30 * scale),
                    velocity: .zero, delay: 0.0, life: 1.55, size: 120 * scale, trail: 0, flip: side < 0 ? -1 : 1, phase: side * 0.3,
                    beats: [hit], motion: .spring(target: center, stiffness: 10.5, damping: 5.5)))
        cue(.clap, at: hit, intensity: 1, x: center.x, pitch: 1.12)
        script.flashes.append(.init(time: hit, color: .white, strength: 0.34, life: 0.18))
        for index in 0..<5 {
            let angle = Double(index) / 5 * 2 * .pi
            front(.init(kind: .glyph, color: .yellow, origin: center,
                        velocity: .zero, delay: hit + 0.24, life: 1.65, size: 30 * scale, trail: 1, phase: angle,
                        motion: .orbital(center: CGPoint(x: center.x, y: center.y - 108 * scale),
                                         startRadius: 68 * scale, radialVelocity: 0, angularVelocity: 4.8)))
        }
        for _ in 0..<count(24) {
            let angle = range(0, 2 * .pi), speed = range(180, 380) * scale
            light(.init(kind: .star, color: pick([Color.yellow, .orange, .white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.5, delay: hit, life: range(0.5, 0.85),
                        size: range(5, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.boing, at: hit + 0.36, intensity: 0.56, x: center.x, pitch: 0.92)
        haptic(.flutter, at: hit + 0.38, intensity: 0.24, sharpness: 0.5, duration: 0.32)
        cue(.shimmer, at: hit + 0.52, intensity: 0.34, x: center.x, pitch: 1.15)
    }
}
