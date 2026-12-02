import SwiftUI

/// Express mood effects (D159): sunshine, rainy mood, good night, fired up and mind blown.
extension EffectStage {
    /// `sunshine`: the screen warms, a sun glows in the top corner with soft beams turning slowly, and motes of light drift.
    mutating func sunshine() {
        script.backdrop = 0.16
        script.backdropColor = Color(red: 1, green: 0.78, blue: 0.3)
        let left = chance(0.3)
        let sun = CGPoint(x: left ? width * 0.12 : width * 0.88, y: height * 0.08)
        let warm = Color(red: 1, green: 0.82, blue: 0.35)
        back(.init(kind: .ray, color: warm, origin: sun, velocity: .zero, delay: 0, life: 3.8, size: max(width, height) * 1.1,
                   trail: 16, spin: left ? 0.06 : -0.06, phase: range(0, 6.28)))
        back(.init(kind: .glow, color: Color(red: 1, green: 0.9, blue: 0.55), origin: sun, velocity: .zero, delay: 0, life: 3.8, size: 260 * scale))
        back(.init(kind: .glow, color: .white, origin: sun, velocity: .zero, delay: 0.1, life: 3.6, size: 90 * scale))
        for _ in 0..<count(45) {
            front(.init(kind: .star, color: pick([warm, .white, Color(red: 1, green: 0.95, blue: 0.75)]),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.85)),
                        velocity: CGVector(dx: range(-8, 8) * scale, dy: -range(6, 20) * scale), delay: range(0.2, 3.0), life: range(0.8, 1.4),
                        size: range(3, 7) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        cue(.chime, at: 0.2, intensity: 0.55, x: sun.x)
        cue(.shimmer, at: 0.9, intensity: 0.45, x: width / 2)
        cue(.breeze, at: 0.4, intensity: 0.3, x: width / 2)
    }

    /// `rain`: the light dims to a cool grey and rain streaks down at a slant, splashing in small rings near the bottom.
    mutating func rainyMood() {
        script.backdrop = 0.32
        script.backdropColor = Color(red: 0.12, green: 0.16, blue: 0.24)
        let slant = range(-0.2, 0.05)
        let blue = Color(red: 0.62, green: 0.72, blue: 0.86)
        for _ in 0..<count(110) {
            let speed = height * range(1.1, 1.5)
            front(.init(kind: .drop, color: blue.opacity(range(0.45, 0.8)), origin: CGPoint(x: width * range(-0.1, 1.2), y: -height * range(0.02, 0.2)),
                        velocity: CGVector(dx: speed * slant, dy: speed), delay: range(0, 3.0), life: range(0.7, 1.0),
                        size: range(0.8, 1.6) * scale, trail: range(0.03, 0.05)))
        }
        for _ in 0..<count(26) {
            front(.init(kind: .ring, color: blue, origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.8, 0.97)), velocity: .zero,
                        delay: range(0.6, 3.4), life: range(0.45, 0.65), size: range(10, 20) * scale, flip: 0.3))
        }
        cue(.rain, at: 0, intensity: 0.7, x: width / 2)
        cue(.lullaby, at: 1.0, intensity: 0.25, x: width / 2)
    }

    /// `good_night`: night falls, a crescent moon rises with a halo, stars come out one by one, and a sleepy 💤 drifts up to a lullaby.
    mutating func goodNight() {
        script.glyphs = ["🌙", "💤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.16)
        let moon = CGPoint(x: width * 0.72, y: height * 0.22)
        back(.init(kind: .glow, color: Color(red: 0.95, green: 0.9, blue: 0.65), origin: moon, velocity: .zero, delay: 0.3, life: 3.7, size: 150 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: moon.x, y: moon.y + 60 * scale), velocity: CGVector(dx: 0, dy: -60 * scale * 2),
                    drag: 2, delay: 0.2, life: 3.8, size: 96 * scale, trail: 0))
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick([Color.white, Color(red: 0.8, green: 0.85, blue: 1)]),
                        origin: CGPoint(x: width * unit(), y: height * range(0, 0.75)), velocity: .zero, delay: range(0.2, 2.2),
                        life: range(1.8, 2.6), size: range(0.7, 1.7) * scale, twinkle: true))
        }
        for _ in 0..<count(12) {
            front(.init(kind: .star, color: Color(red: 1, green: 0.95, blue: 0.75), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.6)),
                        velocity: .zero, delay: range(0.5, 3.0), life: range(0.8, 1.2), size: range(4, 8) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        for index in 0..<3 {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * 0.3 + Double(index) * 14 * scale, y: height * 0.55),
                        velocity: CGVector(dx: 18 * scale, dy: -60 * scale), delay: 1.0 + Double(index) * 0.55, life: 2.0,
                        size: (26 + Double(index) * 8) * scale, trail: 1, sway: 10 * scale, swayRate: 2, phase: Double(index)))
        }
        cue(.lullaby, at: 0.3, intensity: 0.6, x: width / 2)
        cue(.shimmer, at: 1.8, intensity: 0.3, x: moon.x)
    }

    /// `fired_up`: flames lick up from the bottom edge, embers swirl up through the screen, and a burst of 🔥 rises with a whoosh.
    mutating func firedUp() {
        script.glyphs = ["🔥"]  // l10n:exempt: emoji drawn as particles
        let flames = [Color(red: 1, green: 0.45, blue: 0.05), Color(red: 1, green: 0.25, blue: 0.05), Color(red: 1, green: 0.7, blue: 0.15)]
        for _ in 0..<count(40) {
            back(.init(kind: .glow, color: pick(flames), origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(0.92, 1.05)),
                       velocity: CGVector(dx: range(-15, 15) * scale, dy: -height * range(0.12, 0.25)), delay: range(0, 2.6),
                       life: range(0.9, 1.4), size: range(60, 120) * scale))
        }
        for _ in 0..<count(70) {
            light(.init(kind: .spark, color: pick(flames + [Color(red: 1, green: 0.9, blue: 0.5)]),
                        origin: CGPoint(x: width * range(0, 1), y: height * range(0.85, 1.0)),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -height * range(0.3, 0.6)), drag: 0.4, delay: range(0, 2.8),
                        life: range(0.9, 1.5), size: range(1, 2.2) * scale, trail: 0.06, twinkle: true, sway: range(8, 24) * scale,
                        swayRate: range(3, 6), phase: range(0, 6.28)))
        }
        for index in 0..<count(5) {
            let x = width * (0.15 + 0.7 * Double(index) / Double(max(count(5) - 1, 1)))
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: x, y: height + 40 * scale), velocity: CGVector(dx: 0, dy: -height * 0.45),
                        gravity: height * 0.12, delay: 0.3 + range(0, 0.4), life: 2.2, size: range(46, 70) * scale, trail: 0,
                        sway: range(6, 12) * scale, swayRate: 4, phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.25, intensity: 0.9, x: width / 2)
        cue(.crackle, at: 0.4, intensity: 0.7, x: width * 0.3)
        cue(.crackle, at: 1.3, intensity: 0.6, x: width * 0.7)
        cue(.swoosh, at: 1.6, intensity: 0.6, x: width / 2)
    }

    /// `mind_blown`: 🤯 swells, then explodes in shock rings, a flash and a spray of sparks and confetti.
    mutating func mindBlown() {
        script.glyphs = ["🤯"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.4)
        let blast = 0.85
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: 0.05, life: 2.6, size: 110 * scale, trail: 0,
                    beats: [0.35, 0.6, blast - 0.05]))
        cue(.whistle, at: 0.15, intensity: 0.5, x: center.x)
        cue(.bang, at: blast, intensity: 1, x: center.x)
        script.flashes.append(.init(time: blast, color: Color(red: 1, green: 0.85, blue: 0.6), strength: 0.4, life: 0.3))
        for (index, size) in [150.0, 240, 330].enumerated() {
            front(.init(kind: .ring, color: pick([Color.orange, .purple, .pink, .yellow]), origin: center, velocity: .zero,
                        delay: blast + Double(index) * 0.08, life: 0.9, size: size * scale))
        }
        let palette = [Color.orange, .yellow, .pink, .purple, Color(red: 0.3, green: 0.8, blue: 1)]
        for _ in 0..<count(70) {
            let angle = range(0, 2 * .pi), speed = range(300, 700) * scale
            light(.init(kind: .spark, color: pick(palette), origin: CGPoint(x: center.x, y: center.y - 30 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 220 * scale, drag: 1.6, delay: blast,
                        life: range(0.9, 1.4), size: range(1.4, 2.4) * scale, trail: 0.1, twinkle: chance(0.4)))
        }
        for _ in 0..<count(50) {
            let angle = range(0, 2 * .pi), speed = range(250, 600) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 150 * scale), time: blast,
                     palette: palette, gravity: 420 * scale, drag: 1.9)
        }
        cue(.crackle, at: blast + 0.2, intensity: 0.55, x: center.x)
        cue(.shimmer, at: blast + 0.5, intensity: 0.4, x: center.x)
    }
}
