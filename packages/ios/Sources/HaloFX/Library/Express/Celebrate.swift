import SwiftUI

/// Express celebration effects: champagne, golden rain and victory.
extension EffectStage {
    static let goldPalette = [Color(red: 1, green: 0.84, blue: 0.35), Color(red: 1, green: 0.74, blue: 0.2), Color(red: 1, green: 0.93, blue: 0.62),
                       Color(red: 0.93, green: 0.66, blue: 0.22)]

    /// `champagne`: the cork pops at the bottom of the screen, a golden spray fountains up and rains back down, and bubbles
    /// fizz up the screen; two glasses clink at the end.
    mutating func champagne() {
        script.glyphs = ["🍾", "🥂"]  // l10n:exempt: emoji drawn as particles
        let mouth = CGPoint(x: width * range(0.4, 0.6), y: height * 0.86)
        let pop = 0.35
        front(.init(kind: .glyph, color: .green, origin: CGPoint(x: mouth.x, y: mouth.y + 40 * scale), velocity: .zero,
                    delay: 0, life: 1.45, size: 72 * scale, trail: 0, beats: [pop - 0.02],
                    motion: .spring(target: mouth, stiffness: 8.5, damping: 4.2)))
        cue(.pop, at: pop, intensity: 1, x: mouth.x, pitch: 0.92)
        cue(.cannon, at: pop + 0.02, intensity: 0.55, x: mouth.x)
        light(.init(kind: .flash, color: Self.goldPalette[0], origin: mouth, velocity: .zero, delay: pop, life: 0.35, size: 128 * scale))
        front(.init(kind: .ring, color: Self.goldPalette[2], origin: mouth, velocity: .zero, delay: pop, life: 0.55, size: 110 * scale))
        // The spray: golden drops that fountain up and fall back.
        for _ in 0..<count(130) {
            let angle = -.pi / 2 + range(-0.42, 0.42)
            let speed = range(0.75, 1.2) * height
            front(.init(kind: .confetti, color: pick(Self.goldPalette), origin: mouth, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 1.25, drag: 0.9, delay: pop + range(0, 0.4), life: range(1.6, 2.2), size: range(4, 8) * scale,
                        trail: 1, spin: range(-2, 2), flip: range(0.8, 1.6), phase: range(0, 6.28)))
        }
        // Bubbles fizzing up from the bottom.
        for _ in 0..<count(34) {
            let size = range(4, 11) * scale
            front(.init(kind: .bubble, color: Color(red: 0.92, green: 0.66, blue: 0.16), origin: CGPoint(x: width * range(0.05, 0.95), y: height + size),
                        velocity: CGVector(dx: 0, dy: -height * range(0.22, 0.4)), delay: pop + range(0.2, 2.2), life: range(1.6, 2.4),
                        size: size, sway: range(4, 12) * scale, swayRate: range(3, 6), phase: range(0, 6.28)))
        }
        cue(.fizz, at: pop + 0.15, intensity: 0.7, x: width / 2)
        let clink = 2.1
        let toastPoint = CGPoint(x: width / 2, y: height * 0.38)
        light(.init(kind: .flash, color: Self.goldPalette[2], origin: toastPoint, velocity: .zero, delay: clink,
                    life: 0.42, size: 125 * scale))
        front(.init(kind: .ring, color: Self.goldPalette[0], origin: toastPoint, velocity: .zero, delay: clink, life: 0.72, size: 175 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: width / 2, y: height * 0.50), velocity: .zero,
                    delay: clink - 0.45, life: 1.9, size: 96 * scale, trail: 1, beats: [0.45],
                    motion: .spring(target: toastPoint, stiffness: 6.5, damping: 3.8)))
        cue(.clink, at: clink, intensity: 0.82, x: width / 2, pitch: 1.15)
        cue(.chime, at: clink + 0.14, intensity: 0.52, x: width / 2, pitch: 1.1)
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), reach = range(30, 90) * scale
            front(.init(kind: .star, color: pick(Self.goldPalette), origin: CGPoint(x: width / 2 + cos(angle) * reach, y: height * 0.4 + sin(angle) * reach),
                        velocity: .zero, delay: clink + range(0, 0.4), life: range(0.6, 1.0), size: range(5, 9) * scale,
                        spin: range(-2, 2), phase: range(0, 6.28)))
        }
    }

    /// `golden_rain`: a warm dusk falls over the screen and golden streaks and glitter rain down through it, twinkling.
    mutating func goldenRain() {
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.12, green: 0.07, blue: 0.02)
        // Diagonal golden light beams filtering through the dusk.
        for xFrac in [0.22, 0.52, 0.82] {
            back(.init(kind: .beam, color: Self.goldPalette[2], origin: CGPoint(x: width * xFrac, y: -20 * scale),
                       velocity: CGVector(dx: 0.18, dy: 1), delay: range(0, 0.35), life: 3.6,
                       size: height * 1.15, trail: 0.14, sway: 0.06, swayRate: 0.9, phase: range(0, 6.28)))
        }
        for _ in 0..<count(68) {
            let speed = height * range(0.75, 1.1)
            front(.init(kind: .drop, color: pick(Self.goldPalette).opacity(0.9), origin: CGPoint(x: width * range(0, 1), y: -height * range(0.02, 0.3)),
                        velocity: CGVector(dx: range(-8, 8) * scale, dy: speed), delay: range(0, 2.4), life: range(1.2, 1.6),
                        size: range(1.2, 2.4) * scale, trail: range(0.06, 0.12)))
        }
        // Shimmering metallic gold coins & fine foil falling through the streaks.
        for index in 0..<count(58) {
            front(.init(kind: .confetti, color: pick(Self.goldPalette), origin: CGPoint(x: width * range(0, 1), y: height * range(-0.1, 0.4)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: height * range(0.14, 0.24)), delay: range(0, 1.8),
                        life: range(2.4, 3.0), size: range(3.5, 6.2) * scale, trail: index % 3 == 0 ? 6 : 1, spin: range(-4, 4), flip: range(1, 3),
                        sway: range(6, 14) * scale, swayRate: range(1.5, 3), phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(Self.goldPalette), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.9)),
                        velocity: CGVector(dx: 0, dy: range(10, 30) * scale), delay: range(0.2, 3.0), life: range(0.5, 0.9),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.harp, at: 0.12, intensity: 0.52, x: width * 0.35, pitch: 0.95)
        cue(.rain, at: 0.2, intensity: 0.32, x: width / 2)
        cue(.windChime, at: 1.35, intensity: 0.5, x: width * 0.65, pitch: 1.15)
        cue(.shimmer, at: 2.55, intensity: 0.45, x: width / 2)
    }

    /// `victory`: a fanfare, a trophy rising into a burst of light and turning rays, and two gold confetti cannons on its last note.
    mutating func victory() {
        script.glyphs = ["🏆"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.4)
        let peak = 0.55
        cue(.fanfare, at: 0.1, intensity: 0.85, x: width / 2)
        back(.init(kind: .ray, color: Self.goldPalette[0], origin: center, velocity: .zero, delay: 0.25, life: 3.0, size: 330 * scale,
                   trail: 14, spin: 0.25, phase: range(0, 6.28)))
        back(.init(kind: .glow, color: Self.goldPalette[1], origin: center, velocity: .zero, delay: 0.3, life: 2.8, size: 170 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: center.x, y: center.y + height * 0.36),
                    velocity: .zero, delay: 0, life: 3.1, size: 122 * scale, trail: 0,
                    beats: [peak, peak + 0.42],
                    motion: .spring(target: center, stiffness: 7.5, damping: 3.8)))
        front(.init(kind: .ring, color: Self.goldPalette[0], origin: center, velocity: .zero, delay: peak, life: 0.8, size: 170 * scale))
        light(.init(kind: .flash, color: Self.goldPalette[2], origin: center, velocity: .zero, delay: peak, life: 0.4, size: 170 * scale))
        let finale = peak + 0.42
        for corner in [0.0, 1.0] {
            let origin = CGPoint(x: width * corner, y: height * 0.95)
            cue(.cannon, at: finale, intensity: 0.8, x: origin.x)
            for _ in 0..<count(60) {
                let angle = -.pi / 2 + (corner == 0 ? 1 : -1) * range(0.15, 0.6)
                let speed = range(0.7, 1.05) * height
                confetti(at: origin, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: finale + range(0, 0.15),
                         palette: Self.goldPalette + [.white], gravity: height * 0.55, drag: 1.8)
            }
        }
        for _ in 0..<count(24) {
            let angle = range(0, 2 * .pi), reach = range(80, 175) * scale
            front(.init(kind: .shard, color: pick(Self.goldPalette), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: .zero, delay: peak + range(0, 1.6), life: range(0.6, 1.0), size: range(5, 10) * scale,
                        twinkle: true, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.applause, at: finale + 0.15, intensity: 0.72, x: width / 2)
        cue(.shimmer, at: finale + 0.4, intensity: 0.5, x: width / 2)
    }
}
