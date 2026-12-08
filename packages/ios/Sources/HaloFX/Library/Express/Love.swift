import SwiftUI

/// Express love effects: heartbeat, rose petals and love bubbles.
extension EffectStage {
    static let loveReds = [Color(red: 1, green: 0.23, blue: 0.4), Color(red: 0.95, green: 0.15, blue: 0.3), Color(red: 1, green: 0.42, blue: 0.6),
                           Color(red: 1, green: 0.6, blue: 0.75)]

    /// `heartbeat`: one big drawn heart beats three times, lub-dub, each beat sending a ring out and a pulse through the phone;
    /// on the last, little hearts float away.
    mutating func heartbeat() {
        script.backdrop = 0.22
        script.backdropColor = Color(red: 0.16, green: 0.02, blue: 0.06)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let beats = [0.42, 0.64, 1.28, 1.50, 2.14, 2.36]
        back(.init(kind: .glow, color: Self.loveReds[0], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 215 * scale))
        front(.init(kind: .heart, color: Self.loveReds[1], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 156 * scale,
                    twinkle: true, spin: 0.03, swayRate: 1.8, beats: beats.map { $0 - 0.1 }))
        for (index, time) in beats.enumerated() {
            let lub = index % 2 == 0
            cue(.heartbeat, at: time, intensity: lub ? 0.96 : 0.62, x: width / 2, pitch: lub ? 0.94 : 1.08)
            front(.init(kind: .ring, color: lub ? Self.loveReds[2] : Self.loveReds[3], origin: center, velocity: .zero,
                        delay: time, life: lub ? 0.95 : 0.65, size: (lub ? 195 : 135) * scale))
            guard lub else { continue }
            for _ in 0..<count(10) {
                let angle = range(0, 2 * .pi), speed = range(65, 145) * scale
                front(.init(kind: .star, color: Self.loveReds[3], origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            drag: 1.5, delay: time, life: range(0.5, 0.8), size: range(3, 6) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
            }
        }
        for _ in 0..<count(14) {
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: center.x + range(-50, 50) * scale, y: center.y + range(-20, 30) * scale),
                        velocity: CGVector(dx: range(-60, 60) * scale, dy: -range(90, 170) * scale), drag: 0.6, delay: 2.3 + range(0, 0.4),
                        life: range(1.2, 1.7), size: range(14, 26) * scale, spin: 0.25, sway: range(6, 14) * scale,
                        swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 2.55, intensity: 0.38, x: width / 2)
    }

    /// `rose_petals`: deep red petals drift down slowly, turning in the air, with a few whole roses and a warm blush behind.
    mutating func rosePetals() {
        script.glyphs = ["🌹"]  // l10n:exempt: emoji drawn as particles
        let petals = [Color(red: 0.78, green: 0.05, blue: 0.16), Color(red: 0.9, green: 0.12, blue: 0.22), Color(red: 0.62, green: 0.03, blue: 0.12),
                      Color(red: 0.98, green: 0.3, blue: 0.38)]
        back(.init(kind: .glow, color: Color(red: 1, green: 0.4, blue: 0.5), origin: CGPoint(x: width / 2, y: height * 0.35), velocity: .zero,
                   delay: 0, life: 3.8, size: 260 * scale))
        let drift = range(-24, 24) * scale
        for _ in 0..<count(62) {
            front(.init(kind: .confetti, color: pick(petals), origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(-0.12, 0.4)),
                        velocity: CGVector(dx: drift + range(-12, 12) * scale, dy: height * range(0.13, 0.21)), delay: range(0, 1.4),
                        life: range(3.0, 3.6), size: range(10, 15.5) * scale, trail: 3, spin: range(-1.4, 1.4), flip: range(0.4, 0.95),
                        sway: range(14, 28) * scale, swayRate: range(0.85, 1.6), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.1, 2.0))))
        }
        for _ in 0..<count(5) {
            front(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.1, 0.9), y: -40 * scale),
                        velocity: CGVector(dx: drift, dy: height * range(0.17, 0.23)), delay: range(0.2, 1.2), life: range(3.0, 3.4),
                        size: range(30, 42) * scale, trail: 0, spin: range(-0.5, 0.5), sway: range(10, 22) * scale, swayRate: range(0.8, 1.4),
                        phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.46, x: width / 2)
        cue(.harp, at: 0.55, intensity: 0.42, x: width * range(0.3, 0.7), pitch: 0.82)
        cue(.lullaby, at: 1.45, intensity: 0.36, x: width / 2, pitch: 0.88)
    }

    /// `love_bubbles`: soap bubbles rise from the bottom, a little heart floating in each, and pop near the top with a light tap.
    mutating func loveBubbles() {
        let tints = [Color(red: 1, green: 0.55, blue: 0.75), Color(red: 0.8, green: 0.6, blue: 1), Color(red: 0.55, green: 0.8, blue: 1)]
        let bubbles = count(22)
        for index in 0..<bubbles {
            let size = range(16, 34) * scale
            let x = width * range(0.08, 0.92)
            let delay = Double(index) / Double(max(bubbles, 1)) * 2.0 + range(0, 0.2)
            let life = range(1.6, 2.2)
            let rise = -height * range(0.3, 0.42)
            let sway = range(8, 18) * scale, rate = range(1.5, 3), phase = range(0, 6.28)
            let waveMotion = EffectScript.Particle.Motion.wave(amplitude: range(8, 18) * scale, frequency: range(1.4, 2.6))
            front(.init(kind: .bubble, color: pick(tints), origin: CGPoint(x: x, y: height + size), velocity: CGVector(dx: 0, dy: rise),
                        delay: delay, life: life, size: size, sway: sway * 0.4, swayRate: rate, phase: phase, motion: waveMotion))
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: x, y: height + size), velocity: CGVector(dx: 0, dy: rise),
                        delay: delay, life: life * 0.9, size: size * 0.9, spin: 0.2, sway: sway * 0.4, swayRate: rate, phase: phase, motion: waveMotion))
            if index % 3 == 0 {
                cue(.bubblePop, at: delay + life * 0.92, intensity: 0.58, x: x, pitch: range(0.85, 1.35))
            }
        }
        for _ in 0..<count(26) {
            let size = range(3, 7) * scale
            front(.init(kind: .bubble, color: pick(tints), origin: CGPoint(x: width * range(0, 1), y: height + size),
                        velocity: CGVector(dx: 0, dy: -height * range(0.3, 0.5)), delay: range(0, 2.4), life: range(1.2, 1.8), size: size,
                        sway: range(4, 10) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.1, intensity: 0.42, x: width / 2)
        cue(.fizz, at: 0.35, intensity: 0.38, x: width / 2)
    }

    /// Drawn `heart_rain` hearts: drawn hearts of many sizes and shades, some glowing, drifting down with the emoji.
    mutating func drawnHeartRain() {
        for _ in 0..<count(26) {
            let size = range(12, 34) * scale
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: width * range(0.03, 0.97), y: -size - height * range(0, 0.15)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: height * range(0.28, 0.42)), delay: range(0, 1.8),
                        life: range(2.6, 3.1), size: size, twinkle: chance(0.35), spin: 0.25, sway: range(8, 20) * scale,
                        swayRate: range(1.5, 3.2), phase: range(0, 6.28)))
        }
    }
}
