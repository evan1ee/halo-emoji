import SwiftUI

/// Expanded Express choreographies — Mood, Nature & Seasons, Magic, and Support (17 effects).
extension EffectStage {
    // MARK: - Mood (4)

    /// `rainbow`: luminous prism ribbons sweep across the sky surrounded by soft mist sparkles.
    mutating func rainbow() {
        let prism = [
            Color(red: 1, green: 0.30, blue: 0.34),
            Color(red: 1, green: 0.62, blue: 0.18),
            Color(red: 1, green: 0.88, blue: 0.24),
            Color(red: 0.24, green: 0.84, blue: 0.48),
            Color(red: 0.22, green: 0.72, blue: 1),
            Color(red: 0.60, green: 0.42, blue: 1),
        ]
        // True luminous rainbow arch spanning across the upper sky.
        let archCenter = CGPoint(x: width / 2, y: height * 0.62)
        for (index, color) in prism.enumerated() {
            let radius = width * 0.72 - Double(index) * 16 * scale
            back(.init(kind: .arc, color: color, origin: archCenter, velocity: .zero,
                       delay: 0.06 + Double(index) * 0.08, life: range(3.1, 3.5),
                       size: radius, trail: .pi * 0.88, sway: 14 * scale, phase: -.pi / 2))
        }
        for _ in 0..<count(65) {
            light(.init(kind: .spark, color: pick(prism + [.white]), origin: CGPoint(x: width * unit(), y: height * range(0.15, 0.72)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -range(8, 30) * scale),
                        delay: range(0.2, 2.2), life: range(1.1, 1.8), size: range(1.4, 2.8) * scale, twinkle: true))
        }
        for _ in 0..<count(22) {
            front(.init(kind: .star, color: .white, origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.16, 0.65)),
                        velocity: .zero, delay: range(0.35, 2.6), life: range(0.6, 1.0),
                        size: range(4, 8) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.breeze, at: 0.05, intensity: 0.42, x: width * 0.3)
        cue(.harp, at: 0.25, intensity: 0.6, x: width / 2, pitch: 1.05)
        cue(.windChime, at: 1.25, intensity: 0.48, x: width * 0.65, pitch: 1.15)
    }

    /// `cozy_steam`: warm coffee-house glow and rising curled wisps of steam.
    mutating func cozySteam() {
        script.glyphs = ["☕️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.62)
        let warm = [Color(red: 1, green: 0.80, blue: 0.52), Color(red: 0.92, green: 0.62, blue: 0.34),
                    Color(red: 1, green: 0.93, blue: 0.82)]

        back(.init(kind: .glow, color: warm[0], origin: center, velocity: .zero, delay: 0.1, life: 3.4, size: 200 * scale))
        front(.init(kind: .glyph, color: .brown, origin: CGPoint(x: center.x, y: center.y + 44 * scale),
                    velocity: .zero, delay: 0, life: 3.3, size: 96 * scale, trail: 0,
                    motion: .spring(target: center, stiffness: 5.5, damping: 3.8)))

        for _ in 0..<count(48) {
            back(.init(kind: .smoke, color: pick([warm[2], .white]),
                       origin: CGPoint(x: center.x + range(-34, 34) * scale, y: center.y - 26 * scale),
                       velocity: CGVector(dx: range(-12, 12) * scale, dy: -height * range(0.16, 0.28)),
                       delay: range(0.1, 2.1), life: range(1.6, 2.4), size: range(20, 46) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(14, 28) * scale, frequency: range(1.5, 2.8))))
        }
        for _ in 0..<count(35) {
            light(.init(kind: .spark, color: pick(warm), origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.25, 0.8)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(15, 45) * scale),
                        delay: range(0.2, 2.2), life: range(1.2, 2.0), size: range(1.2, 2.4) * scale, twinkle: true))
        }

        cue(.breeze, at: 0.1, intensity: 0.38, x: center.x)
        cue(.windChime, at: 0.65, intensity: 0.48, x: center.x, pitch: 0.86)
        cue(.shimmer, at: 1.7, intensity: 0.38, x: center.x)
    }

    /// `sleepy_zzz`: dreamy indigo twilight with drifting Zzz glyphs, fluffy clouds, and gentle starlight.
    mutating func sleepyZzz() {
        script.glyphs = ["😴", "💤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.54
        script.backdropColor = Color(red: 0.04, green: 0.05, blue: 0.16)
        let dream = [Color(red: 0.72, green: 0.78, blue: 1), Color(red: 0.86, green: 0.74, blue: 1),
                     Color(red: 1, green: 0.94, blue: 0.70)]

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * 0.48, y: height * 0.58),
                    velocity: .zero, delay: 0.05, life: 3.4, size: 88 * scale, trail: 0))
        for index in 0..<max(6, count(12)) {
            let delay = 0.2 + Double(index) * 0.24
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: width * range(0.45, 0.62), y: height * 0.52),
                        velocity: CGVector(dx: range(12, 40) * scale, dy: -height * range(0.14, 0.22)),
                        delay: delay, life: range(1.8, 2.4), size: range(26, 48) * scale, trail: 1,
                        phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.2, 2.2))))
        }
        for _ in 0..<count(10) {
            front(.init(kind: .note, color: dream[1],
                        origin: CGPoint(x: width * range(0.2, 0.8), y: height * range(0.35, 0.72)),
                        velocity: CGVector(dx: range(-10, 14) * scale, dy: -range(24, 48) * scale),
                        delay: range(0.35, 2.3), life: range(1.4, 2.0), size: range(10, 15) * scale,
                        sway: 10 * scale, swayRate: 1.6, phase: range(0, 6.28)))
        }
        for _ in 0..<count(50) {
            light(.init(kind: .spark, color: pick(dream), origin: CGPoint(x: width * unit(), y: height * range(0.05, 0.82)),
                        velocity: .zero, delay: range(0, 1.4), life: range(2.2, 3.2), size: range(0.9, 2.0) * scale, twinkle: true))
        }
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: dream[0], origin: CGPoint(x: width * unit(), y: height * range(0.65, 0.96)),
                       velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(4, 14) * scale),
                       delay: range(0, 1.0), life: range(2.6, 3.4), size: range(55, 105) * scale))
        }

        cue(.lullaby, at: 0.15, intensity: 0.52, x: width / 2, pitch: 0.85)
        cue(.breeze, at: 0.8, intensity: 0.32, x: width * 0.4)
        cue(.windChime, at: 1.85, intensity: 0.38, x: width * 0.6, pitch: 0.78)
    }

    /// `steam_puff`: dramatic red heat haze and twin jets of white steam puffing out from both sides.
    mutating func steamPuff() {
        script.glyphs = ["😤"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let heat = [Color(red: 1, green: 0.28, blue: 0.18), Color(red: 1, green: 0.58, blue: 0.18)]

        back(.init(kind: .glow, color: heat[0], origin: center, velocity: .zero, delay: 0.1, life: 2.8, size: 170 * scale))
        front(.init(kind: .glyph, color: .red, origin: center, velocity: .zero, delay: 0, life: 2.9,
                    size: 108 * scale, trail: 0, beats: [0.35, 1.05, 1.75]))

        for puffTime in [0.35, 1.05, 1.75] {
            shake(at: puffTime, amplitude: 5.0, life: 0.22, frequency: 34)
            front(.init(kind: .flame, color: heat[0], origin: CGPoint(x: center.x, y: center.y - 44 * scale),
                        velocity: CGVector(dx: 0, dy: -50 * scale), delay: puffTime, life: 0.45,
                        size: 20 * scale, phase: puffTime * 5))
            for dir in [-1.0, 1.0] {
                for _ in 0..<count(14) {
                    back(.init(kind: .smoke, color: Color.white.opacity(0.85),
                               origin: CGPoint(x: center.x + dir * 28 * scale, y: center.y + 8 * scale),
                               velocity: CGVector(dx: dir * range(130, 280) * scale, dy: range(-65, 25) * scale),
                               drag: 1.8, delay: puffTime + range(0, 0.16), life: range(0.8, 1.3), size: range(22, 46) * scale))
                }
                for _ in 0..<count(10) {
                    light(.init(kind: .spark, color: pick(heat),
                                origin: CGPoint(x: center.x + dir * 28 * scale, y: center.y + 6 * scale),
                                velocity: CGVector(dx: dir * range(140, 260) * scale, dy: range(-80, 40) * scale),
                                drag: 2.0, delay: puffTime + range(0, 0.12), life: range(0.45, 0.8),
                                size: range(1.6, 3.0) * scale, twinkle: true))
                }
            }
        }

        cue(.fire, at: 0.32, intensity: 0.65, x: center.x)
        cue(.fizz, at: 0.38, intensity: 0.72, x: center.x)
        cue(.honk, at: 1.05, intensity: 0.65, x: center.x, pitch: 0.78)
        cue(.fizz, at: 1.12, intensity: 0.65, x: center.x)
        cue(.pop, at: 1.75, intensity: 0.7, x: center.x, pitch: 0.88)
    }

    // MARK: - Nature & Seasons (5)

    /// `ocean_wave`: translucent turquoise wave bands cresting across the screen with sea-foam bubbles and spray.
    mutating func oceanWave() {
        let sea = [Color(red: 0.08, green: 0.56, blue: 0.84), Color(red: 0.14, green: 0.76, blue: 0.82),
                   Color(red: 0.66, green: 0.94, blue: 0.98), .white]
        for index in 0..<4 {
            back(.init(kind: .ribbon, color: sea[index % 3],
                       origin: CGPoint(x: 0, y: height * (0.42 + Double(index) * 0.11)),
                       velocity: CGVector(dx: 0, dy: -height * range(0.05, 0.09)),
                       delay: Double(index) * 0.2, life: range(2.8, 3.4), size: height * range(0.16, 0.24),
                       sway: range(16, 30) * scale, swayRate: range(1.6, 2.6), phase: range(0, 6.28)))
        }
        for _ in 0..<count(55) {
            front(.init(kind: .bubble, color: pick([sea[2], .white]),
                        origin: CGPoint(x: width * unit(), y: height * range(0.45, 1.02)),
                        velocity: CGVector(dx: range(-25, 35) * scale, dy: -height * range(0.14, 0.30)),
                        delay: range(0.15, 2.0), life: range(1.4, 2.2), size: range(4, 12) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(65) {
            front(.init(kind: .drop, color: pick([sea[2], .white]).opacity(0.75),
                        origin: CGPoint(x: width * unit(), y: height * range(0.32, 0.68)),
                        velocity: CGVector(dx: range(40, 140) * scale, dy: -range(60, 160) * scale),
                        gravity: height * 0.45, delay: range(0.2, 2.0), life: range(0.8, 1.4),
                        size: range(1.4, 2.6) * scale, trail: 0.05))
        }

        cue(.splash, at: 0.12, intensity: 0.82, x: width * 0.32)
        cue(.breeze, at: 0.25, intensity: 0.5, x: width / 2)
        cue(.splash, at: 1.05, intensity: 0.68, x: width * 0.68)
        cue(.fizz, at: 1.35, intensity: 0.48, x: width * 0.6)
    }

    /// `dandelion_wishes`: fluffy white dandelion seeds lift off from the bottom-left and drift softly across the sky.
    mutating func dandelionWishes() {
        let wish = [Color.white, Color(red: 1, green: 0.97, blue: 0.84), Color(red: 0.90, green: 0.96, blue: 1)]
        let origin = CGPoint(x: width * 0.16, y: height * 0.76)

        back(.init(kind: .glow, color: wish[1], origin: origin, velocity: .zero, delay: 0, life: 3.0, size: 140 * scale))
        for _ in 0..<count(80) {
            let startPt = CGPoint(x: origin.x + range(-24, 34) * scale, y: origin.y + range(-34, 24) * scale)
            let c1 = CGPoint(x: width * range(0.32, 0.56), y: height * range(0.32, 0.66))
            let c2 = CGPoint(x: width * range(0.62, 0.88), y: height * range(0.12, 0.48))
            let endPt = CGPoint(x: width * range(0.95, 1.15), y: height * range(-0.08, 0.42))
            front(.init(kind: .flake, color: pick(wish), origin: startPt, velocity: .zero,
                        delay: range(0, 1.55), life: range(2.3, 3.2), size: range(3.5, 7.2) * scale,
                        phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: endPt)))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: wish[1], origin: CGPoint(x: width * range(0.15, 0.95), y: height * range(0.12, 0.78)),
                        velocity: .zero, delay: range(0.4, 2.8), life: range(0.6, 1.0),
                        size: range(4, 8) * scale, spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }

        cue(.breeze, at: 0.05, intensity: 0.52, x: width * 0.25)
        cue(.windChime, at: 0.55, intensity: 0.48, x: width * 0.55, pitch: 1.28)
        cue(.harp, at: 1.55, intensity: 0.42, x: width * 0.75, pitch: 1.15)
    }

    /// `lucky_clovers`: emerald four-leaf clovers swirl across the screen with bright green and gold glints.
    mutating func luckyClovers() {
        script.glyphs = ["🍀"]  // l10n:exempt: emoji drawn as particles
        let emerald = [Color(red: 0.14, green: 0.76, blue: 0.36), Color(red: 0.34, green: 0.88, blue: 0.46),
                       Color(red: 0.08, green: 0.58, blue: 0.26), Color(red: 1, green: 0.86, blue: 0.32)]

        for _ in 0..<max(8, count(18)) {
            front(.init(kind: .glyph, color: .green, origin: CGPoint(x: -35 * scale, y: height * range(0.08, 0.86)),
                        velocity: CGVector(dx: width * range(0.32, 0.58), dy: range(-35, 55) * scale),
                        delay: range(0, 1.6), life: range(2.2, 3.0), size: range(34, 56) * scale, trail: 0,
                        spin: range(-3, 3), sway: range(10, 22) * scale, swayRate: range(1.8, 3.2), phase: range(0, 6.28), bob: range(12, 24) * scale))
        }
        for index in 0..<count(65) {
            front(.init(kind: .confetti, color: pick(emerald), origin: CGPoint(x: width * range(-0.08, 0.9), y: height * range(-0.05, 0.85)),
                        velocity: CGVector(dx: width * range(0.18, 0.38), dy: range(-20, 60) * scale),
                        delay: range(0, 1.7), life: range(1.9, 2.8), size: range(6.5, 11) * scale, trail: index % 4 == 0 ? 6 : 5,
                        spin: range(-4, 4), flip: range(1.0, 2.4), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(10, 22) * scale, frequency: range(1.8, 3.2))))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: emerald[3], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.88)),
                        velocity: .zero, delay: range(0.25, 2.7), life: range(0.55, 0.95),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.breeze, at: 0.05, intensity: 0.45, x: width * 0.25)
        cue(.harp, at: 0.48, intensity: 0.52, x: width / 2, pitch: 1.12)
        cue(.windChime, at: 1.45, intensity: 0.46, x: width * 0.72, pitch: 1.2)
    }

    /// `spooky_bats`: an amber harvest moon glows behind a flock of flapping bats swooping across the night sky.
    mutating func spookyBats() {
        script.glyphs = ["🎃", "🦇"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.06, green: 0.03, blue: 0.10)
        let moon = CGPoint(x: width * 0.72, y: height * 0.24)
        let halloween = [Color(red: 1, green: 0.52, blue: 0.10), Color(red: 0.66, green: 0.28, blue: 0.94),
                         Color(red: 1, green: 0.78, blue: 0.28)]

        back(.init(kind: .glow, color: halloween[0], origin: moon, velocity: .zero, delay: 0.05, life: 3.4, size: 165 * scale))
        back(.init(kind: .arc, color: halloween[2], origin: moon, velocity: .zero, delay: 0.08, life: 3.3,
                   size: 72 * scale, trail: .pi * 2, sway: 5 * scale, phase: 0))
        front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: width / 2, y: height * 0.74),
                    velocity: .zero, delay: 0.1, life: 3.2, size: 84 * scale, trail: 0, beats: [0.5, 1.5]))
        for _ in 0..<max(8, count(18)) {
            let fromLeft = chance(0.5)
            let y0 = height * range(0.14, 0.66)
            let startPt = CGPoint(x: fromLeft ? -35 * scale : width + 35 * scale, y: y0)
            let endPt = CGPoint(x: fromLeft ? width + 40 * scale : -40 * scale, y: y0 - range(20, 90) * scale)
            let c1 = CGPoint(x: width * range(0.25, 0.45), y: y0 + range(-80, 60) * scale)
            let c2 = CGPoint(x: width * range(0.55, 0.78), y: y0 + range(-90, 50) * scale)
            front(.init(kind: .glyph, color: .black, origin: startPt, velocity: .zero,
                        delay: range(0.05, 1.6), life: range(1.5, 2.3), size: range(32, 54) * scale, trail: 1,
                        phase: range(0, 6.28),
                        motion: .bezier(control1: c1, control2: c2, target: endPt)))
        }
        for _ in 0..<count(50) {
            light(.init(kind: .spark, color: pick(halloween), origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.9)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(20, 65) * scale),
                        delay: range(0.1, 2.3), life: range(0.8, 1.5), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.swoosh, at: 0.15, intensity: 0.75, x: width * 0.25)
        cue(.thunder, at: 0.55, intensity: 0.7, x: width * 0.7)
        cue(.vortex, at: 1.2, intensity: 0.45, x: width * 0.5, pitch: 0.85)
    }

    /// `holiday_lights`: warm red, green, and gold fairy lights twinkle across garlands with soft falling snow.
    mutating func holidayLights() {
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.03, green: 0.06, blue: 0.10)
        let bulbs = [Color(red: 1, green: 0.24, blue: 0.24), Color(red: 0.18, green: 0.86, blue: 0.42),
                     Color(red: 1, green: 0.82, blue: 0.24), Color(red: 0.36, green: 0.78, blue: 1)]

        // Three draped garlands of glowing lights across the screen.
        let perRow = max(6, count(14))
        for row in 0..<3 {
            let baseY = height * (0.14 + Double(row) * 0.16)
            for idx in 0..<perRow {
                let u = Double(idx) / Double(max(1, perRow - 1))
                let x = width * (0.04 + u * 0.92)
                let drape = sin(u * .pi) * 34 * scale
                let color = bulbs[(idx + row) % bulbs.count]
                let pt = CGPoint(x: x, y: baseY + drape)
                let delay = Double(row) * 0.15 + u * 0.35
                back(.init(kind: .glow, color: color, origin: pt, velocity: .zero, delay: delay, life: 3.1, size: 28 * scale))
                light(.init(kind: .spark, color: color, origin: pt, velocity: .zero, delay: delay, life: 3.1,
                            size: range(3.2, 4.8) * scale, twinkle: true))
            }
        }
        for index in 0..<count(55) {
            let crystal = index % 4 == 0
            front(.init(kind: .flake, color: .white, origin: CGPoint(x: width * unit(), y: -range(10, 120) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: height * range(0.16, 0.28)),
                        delay: range(0, 1.8), life: range(2.2, 3.0), size: (crystal ? range(5, 8) : range(2.2, 4.4)) * scale,
                        twinkle: crystal, spin: crystal ? range(-1.2, 1.2) : 0,
                        sway: range(8, 18) * scale, swayRate: range(1.4, 2.8), phase: range(0, 6.28)))
        }

        cue(.windChime, at: 0.15, intensity: 0.52, x: width * 0.3, pitch: 1.22)
        cue(.lullaby, at: 0.85, intensity: 0.48, x: width * 0.6, pitch: 1.08)
        cue(.shimmer, at: 2.2, intensity: 0.45, x: width / 2)
    }

    // MARK: - Magic (4)

    /// `crystal_aura`: concentric violet & cyan mystic rings expand from a glowing crystal ball amid floating sparks.
    mutating func crystalAura() {
        script.glyphs = ["🔮"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.05, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let mystic = [Color(red: 0.68, green: 0.36, blue: 1), Color(red: 0.32, green: 0.82, blue: 1),
                      Color(red: 1, green: 0.48, blue: 0.90), .white]

        back(.init(kind: .glow, color: mystic[0], origin: center, velocity: .zero, delay: 0.05, life: 3.5, size: 190 * scale))
        front(.init(kind: .glyph, color: .purple, origin: center, velocity: .zero, delay: 0.05, life: 3.4,
                    size: 102 * scale, trail: 0, beats: [0.5, 1.4, 2.3]))
        for (i, t) in [0.4, 1.0, 1.6, 2.2].enumerated() {
            front(.init(kind: .ring, color: mystic[i % mystic.count], origin: center, velocity: .zero,
                        delay: t, life: 1.15, size: 195 * scale))
        }
        for _ in 0..<count(72) {
            let angle = range(0, .pi * 2), reach = range(42, 165) * scale
            light(.init(kind: .spark, color: pick(mystic), origin: center, velocity: .zero,
                        delay: range(0.1, 1.9), life: range(1.4, 2.3), size: range(1.5, 3.0) * scale,
                        twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: reach, radialVelocity: range(-12, 18) * scale,
                                         angularVelocity: range(1.4, 2.8))))
        }
        for _ in 0..<count(24) {
            front(.init(kind: .shard, color: pick(mystic), origin: CGPoint(x: width * unit(), y: height * range(0.12, 0.85)),
                        velocity: .zero, delay: range(0.2, 2.7), life: range(0.6, 1.0),
                        size: range(4.5, 9.5) * scale, twinkle: true, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }

        cue(.breeze, at: 0.08, intensity: 0.42, x: center.x)
        cue(.harp, at: 0.38, intensity: 0.56, x: center.x, pitch: 0.85)
        cue(.windChime, at: 1.45, intensity: 0.48, x: center.x, pitch: 1.05)
    }

    /// `magic_wand`: a glittering wand sweeps diagonally across the screen leaving a glowing stardust ribbon and burst.
    mutating func magicWand() {
        script.glyphs = ["🪄"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.46
        script.backdropColor = Color(red: 0.04, green: 0.03, blue: 0.14)
        let magic = [Color(red: 1, green: 0.88, blue: 0.36), Color(red: 0.72, green: 0.50, blue: 1),
                     Color(red: 0.42, green: 0.88, blue: 1), .white]

        let sweepStart = CGPoint(x: width * 0.12, y: height * 0.68)
        let sweepEnd = CGPoint(x: width * 0.82, y: height * 0.28)
        let burstAt = 0.75

        let c1 = CGPoint(x: width * 0.32, y: height * 0.24)
        let c2 = CGPoint(x: width * 0.62, y: height * 0.52)
        front(.init(kind: .glyph, color: .white, origin: sweepStart, velocity: .zero,
                    delay: 0.05, life: burstAt + 0.35, size: 78 * scale, trail: 0, spin: -0.6,
                    motion: .bezier(control1: c1, control2: c2, target: sweepEnd)))

        // Glittering arc trail along the sweep path.
        for _ in 0..<count(95) {
            let u = unit()
            let pt = CGPoint(
                x: sweepStart.x + (sweepEnd.x - sweepStart.x) * u + range(-14, 14) * scale,
                y: sweepStart.y + (sweepEnd.y - sweepStart.y) * u - sin(u * .pi) * 55 * scale + range(-14, 14) * scale
            )
            light(.init(kind: .spark, color: pick(magic), origin: pt,
                        velocity: CGVector(dx: range(-35, 35) * scale, dy: range(-20, 60) * scale),
                        gravity: 40 * scale, drag: 1.2, delay: 0.08 + u * burstAt, life: range(1.1, 2.0),
                        size: range(1.6, 3.4) * scale, twinkle: true))
        }
        // Finale burst at the wand tip.
        light(.init(kind: .flash, color: magic[0], origin: sweepEnd, velocity: .zero, delay: burstAt, life: 0.4, size: 155 * scale))
        for index in 0..<count(34) {
            let angle = range(0, .pi * 2), speed = range(70, 240) * scale
            front(.init(kind: index % 2 == 0 ? .shard : .star, color: pick(magic), origin: sweepEnd,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: burstAt + range(0, 0.18), life: range(0.9, 1.6),
                        size: range(5, 11) * scale, twinkle: true, spin: range(-3, 3), phase: range(0, 6.28)))
        }

        cue(.swoosh, at: 0.1, intensity: 0.72, x: width * 0.25)
        cue(.sparklePing, at: burstAt, intensity: 0.82, x: sweepEnd.x, pitch: 1.3)
        cue(.harp, at: burstAt + 0.1, intensity: 0.62, x: sweepEnd.x, pitch: 1.18)
    }

    /// `ufo_beam`: a UFO zips across the top, hovers briefly to cast a neon tractor beam, and lifts glowing alien orbs.
    mutating func ufoBeam() {
        script.glyphs = ["🛸"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.02, green: 0.06, blue: 0.10)
        let hover = CGPoint(x: width * 0.5, y: height * 0.24)
        let alien = [Color(red: 0.22, green: 1, blue: 0.62), Color(red: 0.26, green: 0.90, blue: 1),
                     Color(red: 0.72, green: 1, blue: 0.44)]
        let beamStart = 0.55

        front(.init(kind: .glyph, color: .green, origin: CGPoint(x: -55 * scale, y: hover.y),
                    velocity: .zero, delay: 0, life: 3.3, size: 96 * scale, trail: 0,
                    sway: 10 * scale, swayRate: 3.2, bob: 6 * scale,
                    motion: .spring(target: hover, stiffness: 6.0, damping: 3.4)))
        back(.init(kind: .beam, color: alien[0], origin: CGPoint(x: hover.x, y: hover.y + 18 * scale),
                   velocity: CGVector(dx: 0, dy: 1), delay: beamStart, life: 2.4,
                   size: height * 0.78, trail: 0.24, sway: 0.04, swayRate: 2.2, phase: 0))
        back(.init(kind: .glow, color: alien[0], origin: CGPoint(x: hover.x, y: height * 0.52),
                   velocity: .zero, delay: beamStart, life: 2.3, size: 175 * scale))

        // Tractor beam rings descending & glowing orbs floating up inside the beam.
        for i in 0..<5 {
            front(.init(kind: .ring, color: alien[i % 2], origin: CGPoint(x: hover.x, y: hover.y + 40 * scale),
                        velocity: CGVector(dx: 0, dy: height * 0.22), delay: beamStart + Double(i) * 0.32,
                        life: 1.4, size: 115 * scale, flip: 0.35))
        }
        for _ in 0..<count(65) {
            light(.init(kind: .spark, color: pick(alien),
                        origin: CGPoint(x: hover.x + range(-75, 75) * scale, y: height * range(0.55, 0.96)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -height * range(0.26, 0.44)),
                        delay: beamStart + range(0, 1.5), life: range(1.1, 1.8), size: range(1.8, 3.8) * scale, twinkle: true))
        }
        for _ in 0..<count(20) {
            front(.init(kind: .bubble, color: pick(alien),
                        origin: CGPoint(x: hover.x + range(-55, 55) * scale, y: height * range(0.6, 0.92)),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -height * range(0.22, 0.36)),
                        delay: beamStart + range(0.1, 1.3), life: range(1.2, 1.9), size: range(5, 11) * scale))
        }

        cue(.swoosh, at: 0.08, intensity: 0.7, x: width * 0.2)
        cue(.vortex, at: beamStart, intensity: 0.75, x: hover.x, pitch: 1.2)
        cue(.glitch, at: beamStart + 0.45, intensity: 0.55, x: hover.x, pitch: 1.1)
    }

    /// `comet`: a massive cyan-and-gold comet streaks diagonally across the night sky with a blazing tail and stardust wake.
    mutating func comet() {
        script.backdrop = 0.66
        script.backdropColor = Color(red: 0.02, green: 0.03, blue: 0.11)
        let palette = [Color(red: 0.45, green: 0.92, blue: 1), Color(red: 1, green: 0.86, blue: 0.42), .white]
        let start = CGPoint(x: -width * 0.08, y: height * 0.18)
        let vx = width * 1.15
        let vy = height * 0.48

        light(.init(kind: .comet, color: palette[0], origin: start, velocity: CGVector(dx: vx, dy: vy),
                    delay: 0.18, life: 1.15, size: 7.5 * scale, trail: 0.24))
        light(.init(kind: .comet, color: palette[1], origin: CGPoint(x: start.x - 10 * scale, y: start.y + 8 * scale),
                    velocity: CGVector(dx: vx * 0.96, dy: vy * 0.96), delay: 0.22, life: 1.15, size: 5.5 * scale, trail: 0.2))
        script.flashes.append(.init(time: 0.55, color: palette[0], strength: 0.3, life: 0.35))
        shake(at: 0.55, amplitude: 5.5, life: 0.28, frequency: 24)

        for _ in 0..<count(120) {
            let u = unit()
            let t = 0.22 + u * 0.95
            let pos = CGPoint(x: start.x + vx * u + range(-14, 14) * scale, y: start.y + vy * u + range(-14, 14) * scale)
            light(.init(kind: .spark, color: pick(palette), origin: pos,
                        velocity: CGVector(dx: -vx * range(0.06, 0.18) + range(-30, 30) * scale,
                                           dy: -vy * range(0.06, 0.18) + range(-20, 45) * scale),
                        drag: 1.2, delay: t, life: range(1.2, 2.2), size: range(1.4, 3.2) * scale, trail: 0.04, twinkle: true))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: width * unit(), y: height * range(0.08, 0.85)),
                        velocity: .zero, delay: range(0.3, 2.7), life: range(0.6, 1.0),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.swoosh, at: 0.15, intensity: 0.85, x: width * 0.2)
        cue(.bassDrop, at: 0.55, intensity: 0.82, x: width * 0.55, pitch: 1.05)
        cue(.sparklePing, at: 0.92, intensity: 0.6, x: width * 0.8, pitch: 1.2)
    }

    // MARK: - Support (4)

    /// `standing_ovation`: rhythmic clapping hands rise along the bottom with expanding applause rings and golden sparkles.
    mutating func standingOvation() {
        script.glyphs = ["👏"]  // l10n:exempt: emoji drawn as particles
        let gold = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 1, green: 0.66, blue: 0.24), .white]

        for side in [-1.0, 1.0] {
            back(.init(kind: .beam, color: gold[0], origin: CGPoint(x: side < 0 ? 0 : width, y: 0),
                       velocity: CGVector(dx: -side * 0.45, dy: 0.9), delay: 0.1, life: 2.6,
                       size: height * 1.1, trail: 0.16, sway: 0.08, swayRate: 1.2, phase: side))
        }
        for _ in 0..<max(8, count(18)) {
            let x = width * range(0.08, 0.92)
            let delay = range(0, 1.5)
            front(.init(kind: .glyph, color: .yellow, origin: CGPoint(x: x, y: height * range(0.55, 0.92)),
                        velocity: CGVector(dx: range(-16, 16) * scale, dy: -height * range(0.18, 0.30)),
                        delay: delay, life: range(1.6, 2.3), size: range(42, 62) * scale, trail: 0,
                        beats: [0.25, 0.65, 1.05]))
        }
        for clapTime in [0.2, 0.52, 0.84, 1.16, 1.48] {
            let x = width * range(0.22, 0.78)
            front(.init(kind: .ring, color: gold[0], origin: CGPoint(x: x, y: height * range(0.45, 0.72)),
                        velocity: .zero, delay: clapTime, life: 0.7, size: 115 * scale))
            cue(.clap, at: clapTime, intensity: range(0.65, 0.9), x: x)
        }
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick(gold), origin: CGPoint(x: width * unit(), y: height * range(0.35, 0.95)),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(60, 160) * scale),
                        delay: range(0.15, 2.0), life: range(1.0, 1.7), size: range(1.6, 3.2) * scale, twinkle: true))
        }
        for _ in 0..<count(24) {
            front(.init(kind: .star, color: pick(gold), origin: CGPoint(x: width * unit(), y: height * range(0.12, 0.72)),
                        velocity: .zero, delay: range(0.3, 2.5), life: range(0.6, 1.0),
                        size: range(5, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.applause, at: 0.18, intensity: 0.82, x: width / 2)
        cue(.shimmer, at: 1.65, intensity: 0.55, x: width / 2)
    }

    /// `flower_bouquet`: a vibrant bouquet pops up from the bottom accompanied by assorted petals and ribbons.
    mutating func flowerBouquet() {
        script.glyphs = ["💐", "🌷", "🌼"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let floral = [Color(red: 1, green: 0.42, blue: 0.66), Color(red: 1, green: 0.78, blue: 0.24),
                      Color(red: 0.72, green: 0.46, blue: 1), Color(red: 0.26, green: 0.80, blue: 0.52)]

        back(.init(kind: .glow, color: floral[0], origin: center, velocity: .zero, delay: 0.15, life: 2.9, size: 165 * scale))
        front(.init(kind: .glyph, color: .pink, origin: CGPoint(x: center.x, y: height + 30 * scale),
                    velocity: .zero, delay: 0, life: 3.2, size: 118 * scale, trail: 0, beats: [0.42],
                    motion: .spring(target: center, stiffness: 6.5, damping: 3.6)))
        for _ in 0..<max(6, count(12)) {
            let angle = -.pi / 2 + range(-0.85, 0.85), speed = range(180, 340) * scale
            front(.init(kind: .glyph, color: .pink, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.42, drag: 1.4, delay: 0.35 + range(0, 0.3), life: range(1.9, 2.6),
                        size: range(32, 48) * scale, trail: chance(0.5) ? 1 : 2, spin: range(-3, 3)))
        }
        for _ in 0..<count(85) {
            let angle = -.pi / 2 + range(-1.1, 1.1), speed = range(120, 340) * scale
            front(.init(kind: .confetti, color: pick(floral), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.28, drag: 1.7, delay: 0.35 + range(0, 0.35), life: range(1.9, 2.7),
                        size: range(5, 9) * scale, trail: 3, spin: range(-4, 4), flip: range(1, 2.8),
                        sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }

        cue(.cannon, at: 0.35, intensity: 0.72, x: center.x)
        cue(.harp, at: 0.48, intensity: 0.58, x: center.x, pitch: 1.15)
        cue(.sparklePing, at: 1.1, intensity: 0.52, x: center.x, pitch: 1.2)
    }

    /// `get_well_soon`: soothing mint-and-sunlight glow, gentle floating hearts and calming sparkles.
    mutating func getWellSoon() {
        script.glyphs = ["🩹"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let calm = [Color(red: 0.34, green: 0.88, blue: 0.74), Color(red: 0.62, green: 0.94, blue: 0.84),
                    Color(red: 1, green: 0.88, blue: 0.56), Color(red: 1, green: 0.66, blue: 0.76)]

        back(.init(kind: .glow, color: calm[0], origin: center, velocity: .zero, delay: 0.1, life: 3.4, size: 195 * scale))
        front(.init(kind: .glyph, color: .mint, origin: center, velocity: .zero, delay: 0.1, life: 3.2,
                    size: 92 * scale, trail: 0, beats: [0.6, 1.7]))
        front(.init(kind: .ring, color: calm[0], origin: center, velocity: .zero, delay: 0.6, life: 1.2, size: 165 * scale))
        front(.init(kind: .ring, color: calm[2], origin: center, velocity: .zero, delay: 1.7, life: 1.2, size: 165 * scale))

        for _ in 0..<count(22) {
            front(.init(kind: .heart, color: pick([calm[0], calm[3]]),
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height * range(0.45, 0.92)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: -height * range(0.12, 0.22)),
                        delay: range(0.15, 1.9), life: range(1.8, 2.5), size: range(12, 20) * scale,
                        sway: range(8, 16) * scale, swayRate: range(1.5, 2.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(55) {
            light(.init(kind: .spark, color: pick(calm), origin: CGPoint(x: width * unit(), y: height * range(0.15, 0.88)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(15, 42) * scale),
                        delay: range(0.1, 2.2), life: range(1.2, 2.0), size: range(1.4, 2.8) * scale, twinkle: true))
        }

        cue(.lullaby, at: 0.15, intensity: 0.46, x: center.x, pitch: 1.05)
        cue(.harp, at: 0.65, intensity: 0.48, x: center.x, pitch: 0.95)
        cue(.shimmer, at: 1.7, intensity: 0.42, x: center.x)
    }

    /// `graduation_caps`: mortarboards toss high into the sky in a joyous arc with gold tassels and celebratory confetti.
    mutating func graduationCaps() {
        script.glyphs = ["🎓"]  // l10n:exempt: emoji drawn as particles
        let grad = [Color(red: 1, green: 0.82, blue: 0.26), Color(red: 0.22, green: 0.52, blue: 0.96),
                    Color(red: 1, green: 0.94, blue: 0.62), .white]

        for _ in 0..<max(9, count(18)) {
            let x = width * range(0.10, 0.90)
            front(.init(kind: .glyph, color: .indigo, origin: CGPoint(x: x, y: height + 25 * scale),
                        velocity: CGVector(dx: range(-85, 85) * scale, dy: -height * range(0.82, 1.18)),
                        gravity: height * 0.95, drag: 0.45, delay: range(0.05, 0.95), life: range(2.0, 2.8),
                        size: range(44, 68) * scale, trail: 0, spin: range(-4.5, 4.5), phase: range(0, 6.28)))
        }
        for corner in [0.0, 1.0] {
            let origin = CGPoint(x: width * corner, y: height * 0.94)
            cue(.cannon, at: 0.35 + corner * 0.18, intensity: 0.78, x: origin.x)
            for _ in 0..<count(48) {
                let angle = -.pi / 2 + (corner == 0 ? 1 : -1) * range(0.18, 0.65)
                let speed = range(0.68, 1.02) * height
                confetti(at: origin, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                         time: 0.35 + range(0, 0.25), palette: grad, gravity: height * 0.52, drag: 1.75)
            }
        }
        for _ in 0..<count(24) {
            front(.init(kind: .star, color: grad[0], origin: CGPoint(x: width * unit(), y: height * range(0.1, 0.65)),
                        velocity: .zero, delay: range(0.4, 2.5), life: range(0.6, 1.0),
                        size: range(5, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }

        cue(.fanfare, at: 0.08, intensity: 0.85, x: width / 2, pitch: 1.04)
        cue(.applause, at: 0.72, intensity: 0.68, x: width / 2)
        cue(.bell, at: 1.35, intensity: 0.55, x: width / 2, pitch: 1.2)
    }
}
