import SwiftUI

/// Express celebration effects: champagne, golden rain and victory.
extension EffectStage {
    static let goldPalette = [Color(red: 1, green: 0.84, blue: 0.35), Color(red: 1, green: 0.74, blue: 0.2), Color(red: 1, green: 0.93, blue: 0.62),
                              Color(red: 0.93, green: 0.66, blue: 0.22)]

    /// `champagne`: tension tug -> authentic cork pop with micro-shake -> golden fountain & effervescent fizz -> crystal toast clink.
    mutating func champagne() {
        script.acousticSpace = .studio
        script.glyphs = ["🍾", "🥂"]  // l10n:exempt: emoji drawn as particles
        let mouth = CGPoint(x: width * range(0.42, 0.58), y: height * 0.85)
        let pop = 0.38
        vignette(at: pop, color: Self.goldPalette[0], strength: 0.2, life: 2.8)
        front(.init(kind: .glyph, color: .green, origin: CGPoint(x: mouth.x, y: mouth.y + 44 * scale), velocity: .zero,
                    delay: 0, life: 1.5, size: 74 * scale, trail: 0, beats: [pop - 0.02],
                    motion: .spring(target: mouth, stiffness: 8.0, damping: 4.0)))
        haptic(.swell, at: 0.14, intensity: 0.32, sharpness: 0.3, duration: 0.22)
        cue(.corkPop, at: pop, intensity: 1.0, x: mouth.x, pitch: 1.0)
        cue(.cannon, at: pop + 0.03, intensity: 0.48, x: mouth.x, pitch: 1.18)
        shake(at: pop, amplitude: 4.5, life: 0.22, frequency: 32)
        haptic(.thud, at: pop, intensity: 0.88, sharpness: 0.86, duration: 0.1)
        light(.init(kind: .flash, color: Self.goldPalette[2], origin: mouth, velocity: .zero, delay: pop, life: 0.36, size: 138 * scale))
        light(.init(kind: .ring, color: Self.goldPalette[2], origin: mouth, velocity: .zero, delay: pop, life: 0.58, size: 125 * scale))
        // Golden fountain drops + sparkling diamond mist arcing up.
        for idx in 0..<count(125) {
            let angle = -.pi / 2 + range(-0.42, 0.42)
            let speed = range(0.75, 1.2) * height
            front(.init(kind: .confetti, color: pick(Self.goldPalette), origin: mouth,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 1.25, drag: 0.9, delay: pop + range(0, 0.4), life: range(1.6, 2.2),
                        size: range(4, 8) * scale, trail: idx % 5 == 0 ? 10 : 1, spin: range(-2, 2), flip: range(0.8, 1.6),
                        phase: range(0, 6.28)))
        }
        // Effervescent golden bokeh & fizzy rising bubbles.
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(Self.goldPalette),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.3, 0.92)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(18, 42) * scale),
                       delay: pop + range(0.1, 1.0), life: range(1.8, 2.6), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(38) {
            let size = range(4, 11) * scale
            front(.init(kind: .bubble, color: Color(red: 0.96, green: 0.74, blue: 0.24), origin: CGPoint(x: width * range(0.05, 0.95), y: height + size),
                        velocity: CGVector(dx: 0, dy: -height * range(0.24, 0.44)), delay: pop + range(0.18, 2.1), life: range(1.6, 2.4),
                        size: size, sway: range(4, 12) * scale, swayRate: range(3, 6), phase: range(0, 6.28)))
        }
        cue(.fizz, at: pop + 0.14, intensity: 0.72, x: width / 2, pitch: 1.08)
        haptic(.flutter, at: pop + 0.35, intensity: 0.28, sharpness: 0.88, duration: 0.45)

        // Act 3: Crystal toast clink!
        let clink = 2.05
        let toastPoint = CGPoint(x: width / 2, y: height * 0.38)
        light(.init(kind: .flash, color: Self.goldPalette[2], origin: toastPoint, velocity: .zero, delay: clink,
                    life: 0.44, size: 135 * scale))
        light(.init(kind: .ring, color: Self.goldPalette[0], origin: toastPoint, velocity: .zero, delay: clink, life: 0.76, size: 185 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: width / 2, y: height * 0.50), velocity: .zero,
                    delay: clink - 0.45, life: 1.9, size: 98 * scale, trail: 1, beats: [0.45],
                    motion: .spring(target: toastPoint, stiffness: 6.5, damping: 3.8)))
        cue(.clink, at: clink, intensity: 0.88, x: width / 2, pitch: 1.15)
        cue(.crystalChoir, at: clink + 0.08, intensity: 0.46, x: width / 2, pitch: 1.25)
        haptic(.tap, at: clink, intensity: 0.56, sharpness: 0.96, duration: 0.04)
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), reach = range(32, 98) * scale
            light(.init(kind: .star, color: pick(Self.goldPalette), origin: CGPoint(x: toastPoint.x + cos(angle) * reach, y: toastPoint.y + sin(angle) * reach),
                        velocity: .zero, delay: clink + range(0, 0.4), life: range(0.6, 1.0), size: range(5, 9.5) * scale,
                        spin: range(-2, 2), phase: range(0, 6.28)))
        }
    }

    /// `golden_rain`: warm gilded dusk with diagonal sunbeams, two-wave crescendo of golden streaks, coins & diamond glints,
    /// Lydian celesta motif, and delicate metallic shimmer haptics.
    mutating func goldenRain() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.12, green: 0.07, blue: 0.02)
        vignette(at: 0.2, color: Self.goldPalette[0], strength: 0.22, life: 3.6)
        for xFrac in [0.2, 0.5, 0.8] {
            back(.init(kind: .beam, color: Self.goldPalette[2], origin: CGPoint(x: width * xFrac, y: -20 * scale),
                       velocity: CGVector(dx: 0.18, dy: 1), delay: range(0, 0.35), life: 3.8,
                       size: height * 1.18, trail: 0.15, sway: 0.06, swayRate: 0.85, phase: range(0, 6.28)))
        }
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(Self.goldPalette),
                       origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.88)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: range(14, 30) * scale),
                       delay: range(0, 0.8), life: range(2.5, 3.4), size: range(14, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Two-wave golden downpour: gentle start -> lush shimmering swell.
        for idx in 0..<count(74) {
            let wave2 = idx >= count(30)
            let speed = height * range(0.75, 1.15)
            front(.init(kind: .drop, color: pick(Self.goldPalette).opacity(0.92),
                        origin: CGPoint(x: width * range(0, 1), y: -height * range(0.02, 0.3)),
                        velocity: CGVector(dx: range(-8, 8) * scale, dy: speed),
                        delay: wave2 ? range(0.95, 2.55) : range(0, 0.95), life: range(1.15, 1.55),
                        size: range(1.2, 2.5) * scale, trail: range(0.06, 0.13)))
        }
        for index in 0..<count(62) {
            front(.init(kind: .confetti, color: pick(Self.goldPalette), origin: CGPoint(x: width * range(0, 1), y: height * range(-0.1, 0.4)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: height * range(0.15, 0.26)), delay: range(0, 1.9),
                        life: range(2.4, 3.1), size: range(3.8, 6.6) * scale, trail: index % 2 == 0 ? 6 : 10,
                        spin: range(-4, 4), flip: range(1, 3), sway: range(6, 14) * scale, swayRate: range(1.5, 3),
                        phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .star, color: pick(Self.goldPalette), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.05, 0.9)),
                        velocity: CGVector(dx: 0, dy: range(10, 30) * scale), delay: range(0.2, 3.0), life: range(0.5, 0.9),
                        size: range(4, 9.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        // Gilded Lydian motif (F5-G5-A5-B5-C6-E6).
        cue(.rain, at: 0.1, intensity: 0.28, x: width / 2, pitch: 1.25)
        motif([(0.16, 1.587, 0.46), (0.44, 1.782, 0.48), (0.72, 2.0, 0.52),
               (1.02, 2.245, 0.56), (1.36, 2.378, 0.58), (1.76, 2.996, 0.54)])
        cue(.crystalChoir, at: 1.25, intensity: 0.42, x: width / 2, pitch: 1.18)
        haptic(.flutter, at: 0.35, intensity: 0.18, sharpness: 0.86, duration: 0.28)
        haptic(.flutter, at: 1.35, intensity: 0.24, sharpness: 0.92, duration: 0.36)
        haptic(.tap, at: 1.76, intensity: 0.22, sharpness: 0.94, duration: 0.03)
    }

    /// `victory`: stadium spotlight triumph — rising trophy with anticipation swell, radiant golden rays, twin corner cannons,
    /// full brass fanfare, crowd cheers, and bold triumphant haptics.
    mutating func victory() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🏆"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.41)
        let peak = 0.56
        vignette(at: peak - 0.1, color: Self.goldPalette[0], strength: 0.22, life: 2.8)
        cue(.fanfare, at: 0.08, intensity: 0.88, x: width / 2, pitch: 1.0)
        haptic(.swell, at: 0.08, intensity: 0.42, sharpness: 0.45, duration: 0.45)
        // Twin converging stadium beams illuminating the trophy.
        for side in [-1.0, 1.0] {
            back(.init(kind: .beam, color: Self.goldPalette[2],
                       origin: CGPoint(x: side < 0 ? 0 : width, y: height * 0.96),
                       velocity: CGVector(dx: -side * 0.42, dy: -1), delay: 0.12, life: 3.1,
                       size: height * 1.1, trail: 0.14, sway: 0.04, swayRate: 1.2, phase: side))
        }
        back(.init(kind: .ray, color: Self.goldPalette[0], origin: center, velocity: .zero, delay: 0.26, life: 3.0, size: 340 * scale,
                   trail: 14, spin: 0.28, phase: range(0, 6.28)))
        back(.init(kind: .glow, color: Self.goldPalette[1], origin: center, velocity: .zero, delay: 0.28, life: 2.9, size: 185 * scale))
        front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: center.x, y: center.y + height * 0.36),
                    velocity: .zero, delay: 0, life: 3.15, size: 124 * scale, trail: 0,
                    beats: [peak, peak + 0.42],
                    motion: .spring(target: center, stiffness: 7.2, damping: 3.8)))
        light(.init(kind: .ring, color: Self.goldPalette[0], origin: center, velocity: .zero, delay: peak, life: 0.82, size: 185 * scale))
        light(.init(kind: .flash, color: Self.goldPalette[2], origin: center, velocity: .zero, delay: peak, life: 0.42, size: 180 * scale))
        haptic(.thud, at: peak, intensity: 0.82, sharpness: 0.6, duration: 0.14)
        let finale = peak + 0.42
        shake(at: finale, amplitude: 5.5, life: 0.28, frequency: 28)
        for corner in [0.0, 1.0] {
            let origin = CGPoint(x: width * corner, y: height * 0.95)
            cue(.cannon, at: finale, intensity: 0.84, x: origin.x, pitch: corner == 0 ? 0.96 : 1.06)
            for _ in 0..<count(60) {
                let angle = -.pi / 2 + (corner == 0 ? 1 : -1) * range(0.15, 0.6)
                let speed = range(0.7, 1.05) * height
                confetti(at: origin, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: finale + range(0, 0.15),
                         palette: Self.goldPalette + [.white], gravity: height * 0.55, drag: 1.8)
            }
        }
        haptic(.thud, at: finale, intensity: 0.95, sharpness: 0.58, duration: 0.18)
        for _ in 0..<count(26) {
            let angle = range(0, 2 * .pi), reach = range(80, 180) * scale
            light(.init(kind: .shard, color: pick(Self.goldPalette), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: .zero, delay: peak + range(0, 1.6), life: range(0.6, 1.0), size: range(5, 10) * scale,
                        twinkle: true, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.applause, at: finale + 0.14, intensity: 0.78, x: width / 2, pitch: 1.04)
        cue(.shimmer, at: finale + 0.42, intensity: 0.52, x: width / 2, pitch: 1.15)
    }
}
