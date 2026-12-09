import Foundation
import HaloFXCore

/// Express support effects: high five, thank you and you got this.
extension EffectStage {
    /// `high_five`: twin luminous energy trails rush in from opposite sides -> crisp hand slap + golden shockwave + shake
    /// -> celebratory burst of stars, confetti, joyous triad motif, and applause.
    package mutating func highFive() {
        script.acousticSpace = .studio
        script.glyphs = ["🫸", "🫷", "🙌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let meet = 0.48
        for (index, side) in [-1.0, 1.0].enumerated() {
            let reach = width * 0.6
            var pts: [CGPoint] = []
            for step in 0...10 {
                let u = Double(step) / 10.0
                pts.append(CGPoint(x: center.x + side * reach * (1 - u), y: center.y - 26 * scale * sin(u * .pi)))
            }
            stroke(points: pts, color: index == 0 ? EffectColor(red: 1, green: 0.78, blue: 0.24) : EffectColor(red: 1, green: 0.5, blue: 0.36),
                   delay: 0.02, life: 0.65, width: 4.5 * scale, segment: 0.4, twinkle: true, additive: true)
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x + side * (reach + 34 * scale), y: center.y),
                        velocity: .zero, delay: 0, life: 0.86, size: 96 * scale,
                        trail: Double(index), beats: [meet],
                        motion: .spring(target: CGPoint(x: center.x + side * 34 * scale, y: center.y), stiffness: 9.5, damping: 5.2)))
        }
        cue(.swoosh, at: 0.04, intensity: 0.52, x: width / 2, pitch: 1.15)
        cue(.clap, at: meet, intensity: 1, x: center.x, pitch: 1.04)
        shake(at: meet, amplitude: 8, life: 0.28, frequency: 30)
        haptic(.thud, at: meet, intensity: 0.94, sharpness: 0.82, duration: 0.1)
        script.flashes.append(.init(time: meet, color: EffectColor(red: 1, green: 0.92, blue: 0.72), strength: 0.28, life: 0.18))
        front(.init(kind: .glyph, color: .yellow, origin: center, velocity: EffectVector(dx: 0, dy: -60 * scale), drag: 1.5, delay: meet + 0.34,
                    life: 1.9, size: 112 * scale, trail: 2, beats: [0.48]))
        let palette = [EffectColor(red: 0.98, green: 0.70, blue: 0.12), EffectColor(red: 0.98, green: 0.44, blue: 0.18), EffectColor(red: 0.95, green: 0.30, blue: 0.38)]
        // Front-layer radiating stars and slap impact streaks legible on BOTH Light and Dark backgrounds.
        for _ in 0..<count(38) {
            let angle = range(0, 2 * .pi), speed = range(200, 470) * scale
            front(.init(kind: .star, color: pick(palette), origin: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.2, delay: meet, life: range(0.6, 1.0), size: range(5.5, 10.5) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        for _ in 0..<count(32) {
            let angle = range(-.pi, 0), speed = range(250, 520) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: meet + 0.34,
                     palette: palette, gravity: 450 * scale, drag: 2)
        }
        cue(.sparklePing, at: meet + 0.32, intensity: 0.60, x: center.x, pitch: 1.24)
        cue(.applause, at: meet + 0.42, intensity: 0.62, x: center.x, pitch: 1.06)
        haptic(.tap, at: meet + 0.36, intensity: 0.52, sharpness: 0.85, duration: 0.04)
    }

    /// `thank_you`: deeply heartfelt gratitude — golden-rose vignette, radiant halo rings opening softly around 🙏
    /// bowing gently twice, rising blossom petals & warm bokeh, major-6th gratitude melody, and comforting pulse haptics.
    package mutating func thankYou() {
        script.acousticSpace = .intimate
        script.glyphs = ["🙏"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let bows = [0.68, 1.58]
        let peach = EffectColor(red: 1, green: 0.76, blue: 0.44)
        let roseGold = EffectColor(red: 1, green: 0.68, blue: 0.72)
        vignette(at: 0.08, color: peach, strength: 0.22, life: 3.4)
        back(.init(kind: .glow, color: peach, origin: center, velocity: .zero, delay: 0, life: 3.5, size: 245 * scale))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x, y: center.y + 42 * scale), velocity: .zero,
                    delay: 0.08, life: 3.2, size: 120 * scale, trail: 0, beats: bows.map { $0 - 0.08 },
                    motion: .spring(target: center, stiffness: 4.5, damping: 3.4)))
        for (idx, time) in bows.enumerated() {
            cue(.squeeze, at: time, intensity: 0.52, x: center.x, pitch: idx == 0 ? 1.0 : 1.12)
            haptic(.pulse, at: time, intensity: 0.32, sharpness: 0.14, duration: 0.44)
            back(.init(kind: .glow, color: idx == 0 ? peach : roseGold, origin: center, velocity: .zero, delay: time, life: 0.95, size: 215 * scale))
        }
        for _ in 0..<count(32) {
            let angle = range(0, 2 * .pi), reach = range(60, 175) * scale
            front(.init(kind: .star, color: pick(Self.goldPalette), origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: EffectVector(dx: 0, dy: -range(22, 52) * scale), delay: range(0.28, 2.5), life: range(0.7, 1.2),
                        size: range(4.2, 8.2) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .confetti, color: pick([EffectColor(red: 0.96, green: 0.68, blue: 0.42), roseGold, EffectColor(red: 0.98, green: 0.78, blue: 0.44)]),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.75, 1.0)), velocity: EffectVector(dx: range(-10, 10) * scale, dy: -height * range(0.12, 0.22)),
                        delay: range(0.2, 2.0), life: range(2.0, 2.7), size: range(7.5, 11) * scale, trail: 3, spin: range(-1.5, 1.5),
                        flip: range(0.5, 1), sway: range(10, 20) * scale, swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.18, intensity: 0.44, x: center.x, pitch: 1.0)
        motif([(0.34, 1.189, 0.42), (0.68, 1.335, 0.44), (1.02, 1.498, 0.48), (1.42, 2.0, 0.50), (1.88, 1.782, 0.50)], kind: .harp, x: center.x)
    }

    /// `you_got_this`: electrifying encouragement — 💪 flexes twice with punchy bass shakes, rising additive flames,
    /// golden upward XP chevrons, energetic rising power-chord motif, crowd cheer, and twin power-flex haptic slams.
    package mutating func youGotThis() {
        script.acousticSpace = .studio
        script.glyphs = ["💪", "⭐️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let flexes = [0.44, 0.94]
        let amber = EffectColor(red: 1, green: 0.68, blue: 0.24)
        vignette(at: 0.35, color: EffectColor(red: 1, green: 0.5, blue: 0.15), strength: 0.24, life: 2.3)
        back(.init(kind: .ray, color: amber, origin: center, velocity: .zero, delay: 0.2, life: 2.7, size: 320 * scale,
                   trail: 12, spin: -0.32, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: center.x, y: center.y + 72 * scale), velocity: .zero, delay: 0.04, life: 2.7,
                    size: 122 * scale, trail: 0, beats: flexes.map { $0 - 0.04 },
                    motion: .spring(target: center, stiffness: 8.5, damping: 4.2)))
        for (idx, time) in flexes.enumerated() {
            cue(.pop, at: time, intensity: 0.68, x: center.x, pitch: idx == 0 ? 1.02 : 1.24)
            shake(at: time, amplitude: idx == 0 ? 4.5 : 7.5, life: 0.24, frequency: 32)
            haptic(.thud, at: time, intensity: idx == 0 ? 0.72 : 0.96, sharpness: 0.68, duration: 0.14)
        }
        let cheer = 0.94
        // Rising rich-amber upward power-up chevrons & stars in front (crisp on Light and Dark mode; zero unrelated flames).
        for idx in 0..<count(20) {
            front(.init(kind: .pixel, color: idx % 2 == 0 ? EffectColor(red: 0.96, green: 0.58, blue: 0.08) : EffectColor(red: 0.98, green: 0.76, blue: 0.16),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.66, 0.98)),
                        velocity: EffectVector(dx: 0, dy: -height * range(0.45, 0.72)),
                        delay: cheer + range(0, 0.48), life: range(0.8, 1.25), size: range(10, 16) * scale, trail: 1))
        }
        for _ in 0..<count(38) {
            let angle = -.pi / 2 + range(-0.35, 0.35), speed = height * range(0.7, 1.05)
            front(.init(kind: .star, color: pick([EffectColor(red: 0.96, green: 0.66, blue: 0.10), EffectColor(red: 0.96, green: 0.42, blue: 0.18), EffectColor(red: 1, green: 0.78, blue: 0.24)]),
                        origin: CGPoint(x: center.x, y: height * 0.95),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: height * 0.5, drag: 1.2,
                        delay: cheer + range(0, 0.4), life: range(1.0, 1.5), size: range(6, 11) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        // Distinct energetic rising power motif (G4-C5-D5-E5-G5 — unique from Victory's brass fanfare!).
        motif([(0.10, 0.891, 0.58), (0.24, 1.189, 0.64), (0.38, 1.335, 0.68), (0.56, 1.498, 0.72), (0.94, 1.782, 0.86)], x: center.x)
        cue(.bassDrop, at: cheer, intensity: 0.76, x: center.x, pitch: 1.12)
        cue(.applause, at: cheer + 0.18, intensity: 0.64, x: center.x, pitch: 1.08)
    }
}
