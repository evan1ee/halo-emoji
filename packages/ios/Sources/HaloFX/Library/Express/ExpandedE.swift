import SwiftUI

/// Expanded Express Pack 3 choreographies — Celebrate, Love & Romance, Fun, and Mood (16 effects).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `wedding_bells`: twin golden bells swing in stereo beneath a pearl-gold halo arc, tolling with drifting petals and harp.
    mutating func weddingBells() {
        script.glyphs = ["🔔"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.34)
        let pearl = [Color(red: 1, green: 0.90, blue: 0.54), Color(red: 1, green: 0.96, blue: 0.88),
                     Color(red: 1, green: 0.78, blue: 0.86), .white]

        back(.init(kind: .arc, color: pearl[0], origin: CGPoint(x: center.x, y: center.y + 36 * scale),
                   velocity: .zero, delay: 0.08, life: 2.9, size: 170 * scale, trail: 0.14))
        for side in [-1.0, 1.0] {
            let bellPos = CGPoint(x: center.x + side * 48 * scale, y: center.y)
            back(.init(kind: .glow, color: pearl[0], origin: bellPos, velocity: .zero, delay: 0.08, life: 2.8, size: 115 * scale))
            front(.init(kind: .glyph, color: .white, origin: bellPos, velocity: .zero, delay: 0.05, life: 2.7,
                        size: 86 * scale, trail: 0, sway: side * 12 * scale, swayRate: 5.5, phase: side * 0.4,
                        beats: [0.3, 0.95, 1.6]))
            front(.init(kind: .ring, color: pearl[0], origin: bellPos, velocity: .zero,
                        delay: side < 0 ? 0.3 : 0.62, life: 0.9, size: 175 * scale))
        }
        for _ in 0..<count(54) {
            confetti(at: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.05, 0.4)),
                     velocity: CGVector(dx: range(-30, 30) * scale, dy: range(40, 120) * scale),
                     time: range(0.15, 1.6), palette: pearl, gravity: height * 0.16, drag: 0.8)
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(pearl),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.75)),
                        velocity: .zero, delay: range(0.2, 2.0), life: range(0.7, 1.2),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.bell, at: 0.28, intensity: 0.85, x: width * 0.35, pitch: 1.0)
        cue(.bell, at: 0.62, intensity: 0.8, x: width * 0.65, pitch: 1.22)
        cue(.harp, at: 0.95, intensity: 0.6, x: center.x, pitch: 1.1)
        cue(.bell, at: 1.28, intensity: 0.65, x: width * 0.38, pitch: 1.0)
    }

    /// `ribbon_cut`: satin crimson ribbon stretches across screen as scissors spring up to snip it open into gala confetti and applause.
    mutating func ribbonCut() {
        script.glyphs = ["🎀", "✂️"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let snip = 0.58
        let gala = [Color(red: 0.94, green: 0.16, blue: 0.30), Color(red: 1, green: 0.82, blue: 0.24),
                    Color(red: 1, green: 0.48, blue: 0.62), .white]

        back(.init(kind: .ribbon, color: gala[0], origin: center, velocity: .zero, delay: 0, life: snip + 0.16,
                   size: 56 * scale, sway: 12 * scale, swayRate: 2.2, phase: 0))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 92 * scale),
                    velocity: .zero, delay: 0.05, life: snip + 0.08, size: 80 * scale, trail: 1,
                    beats: [snip - 0.05],
                    motion: .spring(target: center, stiffness: 68, damping: 10)))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: snip, life: 2.1,
                    size: 108 * scale, trail: 0, beats: [0.04, 0.4]))
        light(.init(kind: .flash, color: gala[1], origin: center, velocity: .zero, delay: snip, life: 0.35, size: 175 * scale))
        front(.init(kind: .ring, color: gala[0], origin: center, velocity: .zero, delay: snip, life: 0.75, size: 225 * scale))
        for _ in 0..<count(74) {
            let angle = range(0, 2 * .pi), speed = range(130, 400) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 100 * scale),
                     time: snip + range(0, 0.12), palette: gala, gravity: height * 0.46, drag: 1.7)
        }
        cue(.swoosh, at: 0.08, intensity: 0.6, x: center.x, pitch: 1.1)
        cue(.clink, at: snip, intensity: 0.85, x: center.x, pitch: 1.55)
        cue(.cannon, at: snip + 0.08, intensity: 0.85, x: center.x)
        cue(.applause, at: snip + 0.35, intensity: 0.75, x: center.x)
    }

    /// `pizza_party`: spinning pizza slices burst outward and bounce off the floor with tricolor confetti and playful party honks.
    mutating func pizzaParty() {
        script.glyphs = ["🍕"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let party = [Color(red: 1, green: 0.76, blue: 0.16), Color(red: 0.96, green: 0.28, blue: 0.20),
                     Color(red: 0.24, green: 0.80, blue: 0.42), .white]

        front(.init(kind: .burst, color: party[0], origin: center, velocity: .zero, delay: 0.15, life: 0.8,
                    size: 165 * scale, spin: 0.3, phase: range(0, 6.28)))
        for _ in 0..<max(8, count(14)) {
            let angle = range(0, 2 * .pi), speed = range(120, 320) * scale
            front(.init(kind: .glyph, color: .white, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 130 * scale),
                        gravity: height * 0.68, delay: range(0.05, 0.5), life: range(1.7, 2.4),
                        size: range(42, 66) * scale, trail: 0, spin: range(-5, 5), phase: range(0, 6.28),
                        motion: .bounce(floorY: height * 0.88, restitution: 0.48)))
        }
        for _ in 0..<count(60) {
            let angle = range(0, 2 * .pi), speed = range(110, 360) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 90 * scale),
                     time: range(0.1, 0.45), palette: party, gravity: height * 0.44, drag: 1.7)
        }
        cue(.pop, at: 0.12, intensity: 0.8, x: width * 0.4, pitch: 1.05)
        cue(.honk, at: 0.34, intensity: 0.65, x: width * 0.62, pitch: 1.3)
        cue(.boing, at: 0.58, intensity: 0.65, x: width * 0.42, pitch: 1.15)
        cue(.clap, at: 0.82, intensity: 0.75, x: center.x)
    }

    /// `crown_royalty`: a gleaming crown springs down onto center against royal violet with jewel shards, halo rays, and stately fanfare.
    mutating func crownRoyalty() {
        script.glyphs = ["👑"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.54
        script.backdropColor = Color(red: 0.08, green: 0.02, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let royal = [Color(red: 1, green: 0.84, blue: 0.20), Color(red: 0.72, green: 0.42, blue: 1),
                     Color(red: 1, green: 0.95, blue: 0.68), .white]
        let land = 0.48

        back(.init(kind: .ray, color: royal[0], origin: center, velocity: .zero, delay: land, life: 2.6,
                   size: 265 * scale, trail: 12, spin: 0.28, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 125 * scale),
                    velocity: .zero, delay: 0, life: 2.9, size: 122 * scale, trail: 0,
                    beats: [land, land + 0.55],
                    motion: .spring(target: center, stiffness: 52, damping: 9)))
        light(.init(kind: .flash, color: royal[0], origin: center, velocity: .zero, delay: land, life: 0.35, size: 180 * scale))
        front(.init(kind: .ring, color: royal[0], origin: center, velocity: .zero, delay: land, life: 0.8, size: 230 * scale))
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(110, 290) * scale
            light(.init(kind: .shard, color: pick(royal), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: land + range(0, 0.25), life: range(0.85, 1.4),
                        size: range(8, 15) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(90, 310) * scale
            front(.init(kind: .star, color: pick(royal), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: land + range(0, 0.35), life: range(0.9, 1.5),
                        size: range(5, 11) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.bell, at: land, intensity: 0.85, x: center.x, pitch: 0.95)
        cue(.fanfare, at: land + 0.12, intensity: 0.85, x: center.x, pitch: 0.92)
        cue(.sparklePing, at: land + 0.55, intensity: 0.6, x: center.x, pitch: 1.25)
    }

    // MARK: - Love & Romance (4)

    /// `love_lock`: a golden padlock clicks shut with a metallic ping, rose shockwave ring, warm heartbeat, and rising hearts.
    mutating func loveLock() {
        script.glyphs = ["🔒"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let lock = 0.42
        let rose = [Color(red: 1, green: 0.24, blue: 0.48), Color(red: 1, green: 0.82, blue: 0.30),
                    Color(red: 1, green: 0.56, blue: 0.72), .white]

        back(.init(kind: .glow, color: rose[0], origin: center, velocity: .zero, delay: 0.1, life: 2.7, size: 155 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                    velocity: .zero, delay: 0.05, life: 2.6, size: 112 * scale, trail: 0,
                    beats: [lock, lock + 0.45],
                    motion: .spring(target: center, stiffness: 80, damping: 10)))
        light(.init(kind: .flash, color: rose[1], origin: center, velocity: .zero, delay: lock, life: 0.3, size: 155 * scale))
        front(.init(kind: .ring, color: rose[0], origin: center, velocity: .zero, delay: lock, life: 0.8, size: 225 * scale))
        for _ in 0..<count(32) {
            front(.init(kind: .heart, color: pick(rose),
                        origin: CGPoint(x: center.x + range(-80, 80) * scale, y: center.y + range(-20, 60) * scale),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(65, 160) * scale),
                        drag: 0.8, delay: lock + range(0, 0.9), life: range(1.3, 2.0),
                        size: range(13, 25) * scale, sway: range(6, 15) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(34) {
            let angle = range(0, 2 * .pi), speed = range(90, 290) * scale
            light(.init(kind: .spark, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: lock + range(0, 0.15), life: range(0.6, 1.1),
                        size: range(2, 3.6) * scale, twinkle: true))
        }
        cue(.clink, at: lock, intensity: 0.9, x: center.x, pitch: 1.28)
        cue(.sparklePing, at: lock + 0.08, intensity: 0.65, x: center.x, pitch: 1.35)
        cue(.heartbeat, at: lock + 0.35, intensity: 0.7, x: center.x)
    }

    /// `cuddle_bear`: warm caramel glow cradles a gently swaying bear surrounded by soft clouds and wave-drifting pastel hearts.
    mutating func cuddleBear() {
        script.glyphs = ["🧸"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let plush = [Color(red: 1, green: 0.78, blue: 0.52), Color(red: 1, green: 0.52, blue: 0.68),
                     Color(red: 1, green: 0.90, blue: 0.78)]

        back(.init(kind: .glow, color: plush[0], origin: center, velocity: .zero, delay: 0.08, life: 3.1, size: 185 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.0,
                    size: 118 * scale, trail: 0, sway: 6 * scale, swayRate: 1.8, beats: [0.35, 1.15]))
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: plush[2],
                       origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.35, 0.78)),
                       velocity: CGVector(dx: range(-16, 16) * scale, dy: -range(20, 55) * scale),
                       drag: 0.6, delay: range(0.1, 1.4), life: range(1.5, 2.3), size: range(42, 74) * scale))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .heart, color: pick(plush),
                        origin: CGPoint(x: width * range(0.14, 0.86), y: height * range(0.32, 0.80)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: -range(45, 105) * scale),
                        drag: 0.7, delay: range(0.15, 1.6), life: range(1.3, 2.0),
                        size: range(13, 24) * scale, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(8, 18) * scale, frequency: range(2.0, 3.4))))
        }
        cue(.squeeze, at: 0.2, intensity: 0.75, x: center.x)
        cue(.lullaby, at: 0.45, intensity: 0.5, x: center.x, pitch: 0.95)
        cue(.harp, at: 1.15, intensity: 0.45, x: center.x, pitch: 1.05)
    }

    /// `starry_kiss`: a wink-kiss launches a graceful Bezier sweep of rose-gold hearts and shimmering stars across an indigo sky.
    mutating func starryKiss() {
        script.glyphs = ["😘"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.14)
        let origin = CGPoint(x: width * 0.28, y: height * 0.54)
        let galaxy = [Color(red: 1, green: 0.30, blue: 0.58), Color(red: 1, green: 0.84, blue: 0.36),
                      Color(red: 0.72, green: 0.52, blue: 1), .white]

        front(.init(kind: .glyph, color: .white, origin: origin, velocity: .zero, delay: 0.05, life: 2.5,
                    size: 108 * scale, trail: 0, beats: [0.35, 0.85]))
        for _ in 0..<count(30) {
            let target = CGPoint(x: width * range(0.68, 0.96), y: height * range(0.14, 0.58))
            front(.init(kind: .heart, color: pick(galaxy), origin: CGPoint(x: origin.x + 30 * scale, y: origin.y - 10 * scale),
                        velocity: .zero, delay: 0.3 + range(0, 0.65), life: range(1.2, 1.9),
                        size: range(14, 28) * scale, phase: range(0, 6.28),
                        motion: .bezier(
                            control1: CGPoint(x: width * range(0.38, 0.52), y: height * range(0.16, 0.42)),
                            control2: CGPoint(x: width * range(0.58, 0.78), y: height * range(0.45, 0.72)),
                            target: target
                        )))
        }
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(galaxy),
                        origin: CGPoint(x: width * range(0.1, 0.95), y: height * range(0.12, 0.82)),
                        velocity: CGVector(dx: range(15, 45) * scale, dy: -range(10, 35) * scale),
                        delay: range(0.15, 1.9), life: range(0.8, 1.4),
                        size: range(4, 9.5) * scale, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }
        cue(.pop, at: 0.32, intensity: 0.8, x: origin.x, pitch: 1.3)
        cue(.swoosh, at: 0.42, intensity: 0.7, x: width * 0.55, pitch: 1.2)
        cue(.sparklePing, at: 0.72, intensity: 0.6, x: width * 0.68, pitch: 1.32)
        cue(.harp, at: 1.0, intensity: 0.5, x: width * 0.72, pitch: 1.15)
    }

    /// `forever_infinity`: twin glowing orbs and stardust trace true figure-eight lemniscates around an endless infinity emblem.
    mutating func foreverInfinity() {
        script.glyphs = ["♾️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.06, green: 0.02, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let loop = [Color(red: 1, green: 0.36, blue: 0.64), Color(red: 1, green: 0.84, blue: 0.34),
                    Color(red: 0.70, green: 0.54, blue: 1), .white]

        back(.init(kind: .glow, color: loop[0], origin: center, velocity: .zero, delay: 0.1, life: 3.1, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 3.0,
                    size: 112 * scale, trail: 0, beats: [0.5, 1.5]))
        for index in 0..<2 {
            let phase = Double(index) * .pi
            back(.init(kind: .glow, color: loop[index], origin: center, velocity: .zero, delay: 0.1, life: 3.0,
                       size: 68 * scale, phase: phase,
                       motion: .figureEight(center: center, radiusX: 96 * scale, radiusY: 42 * scale, rate: 2.6)))
        }
        for _ in 0..<count(56) {
            let phase = range(0, 6.28)
            light(.init(kind: .spark, color: pick(loop), origin: center, velocity: .zero,
                        delay: range(0.1, 1.8), life: range(1.1, 1.7), size: range(2, 3.8) * scale,
                        trail: 0.08, twinkle: true, phase: phase,
                        motion: .figureEight(center: center, radiusX: range(70, 128) * scale,
                                             radiusY: range(28, 56) * scale, rate: range(2.2, 3.4))))
        }
        cue(.harp, at: 0.12, intensity: 0.55, x: width * 0.38, pitch: 0.92)
        cue(.windChime, at: 0.85, intensity: 0.5, x: center.x, pitch: 1.05)
        cue(.harp, at: 1.5, intensity: 0.5, x: width * 0.62, pitch: 1.12)
        cue(.shimmer, at: 1.9, intensity: 0.45, x: center.x)
    }

    // MARK: - Fun (4)

    /// `drumroll`: rapid stereo snare taps build tension with pulsing rings, ending in a cymbal gong crash, confetti, and applause.
    mutating func drumroll() {
        script.glyphs = ["🥁"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let crash = 1.18
        let stageColors = [Color(red: 1, green: 0.82, blue: 0.22), Color(red: 1, green: 0.34, blue: 0.42),
                           Color(red: 0.26, green: 0.82, blue: 1), .white]

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.7,
                    size: 112 * scale, trail: 0, sway: 8 * scale, swayRate: 24, beats: [0.25, 0.55, 0.85, crash]))
        for beat in [0.22, 0.52, 0.82] {
            front(.init(kind: .ring, color: stageColors[0], origin: center, velocity: .zero,
                        delay: beat, life: 0.45, size: 155 * scale))
        }
        front(.init(kind: .burst, color: stageColors[0], origin: center, velocity: .zero, delay: crash, life: 0.75,
                    size: 190 * scale, spin: 0.4, phase: range(0, 6.28)))
        flash(at: crash, color: .white, strength: 0.34, life: 0.22)
        shake(at: crash, amplitude: 12, life: 0.38, frequency: 32)
        for _ in 0..<count(68) {
            let angle = range(0, 2 * .pi), speed = range(140, 410) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 110 * scale),
                     time: crash + range(0, 0.1), palette: stageColors, gravity: height * 0.48, drag: 1.7)
        }
        cue(.drumroll, at: 0.08, intensity: 0.9, x: center.x)
        cue(.gong, at: crash, intensity: 0.95, x: center.x, pitch: 1.45)
        cue(.applause, at: crash + 0.18, intensity: 0.8, x: center.x)
    }

    /// `level_up`: retro neon sparks streak upward as the controller springs into view with dual arcade arpeggios and pixel rings.
    mutating func levelUp() {
        script.glyphs = ["🎮"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.54
        script.backdropColor = Color(red: 0.04, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let neon = [Color(red: 0.18, green: 0.96, blue: 0.62), Color(red: 0.32, green: 0.78, blue: 1),
                    Color(red: 1, green: 0.84, blue: 0.24), Color(red: 0.98, green: 0.34, blue: 0.82)]

        back(.init(kind: .glow, color: neon[0], origin: center, velocity: .zero, delay: 0.08, life: 2.6, size: 168 * scale))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 78 * scale),
                    velocity: .zero, delay: 0.04, life: 2.6, size: 112 * scale, trail: 0,
                    beats: [0.32, 0.62, 0.92],
                    motion: .spring(target: center, stiffness: 74, damping: 9.5)))
        for index in 0..<4 {
            front(.init(kind: .ring, color: neon[index % neon.count], origin: center, velocity: .zero,
                        delay: 0.12 + Double(index) * 0.22, life: 0.75, size: (150 + Double(index) * 32) * scale))
        }
        for _ in 0..<count(62) {
            light(.init(kind: .spark, color: pick(neon),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.55, 0.98)),
                        velocity: CGVector(dx: 0, dy: -range(220, 480) * scale),
                        drag: 1.0, delay: range(0, 1.4), life: range(0.65, 1.25),
                        size: range(2.4, 4.4) * scale, trail: 0.07, twinkle: true))
        }
        cue(.arcade, at: 0.08, intensity: 0.9, x: center.x, pitch: 1.0)
        cue(.arcade, at: 0.48, intensity: 0.75, x: center.x, pitch: 1.25)
        cue(.sparklePing, at: 0.86, intensity: 0.75, x: center.x, pitch: 1.45)
    }

    /// `facepalm`: slow comic drop with a wobble shake, falling sweat drops, orbiting dizzy stars, and a low comic honk.
    mutating func facepalm() {
        script.glyphs = ["🤦", "💧"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let drop = 0.36
        let cool = [Color(red: 0.42, green: 0.78, blue: 1), Color(red: 1, green: 0.86, blue: 0.28), .white]

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 74 * scale),
                    velocity: .zero, delay: 0, life: 2.5, size: 116 * scale, trail: 0, beats: [drop],
                    motion: .spring(target: center, stiffness: 58, damping: 8)))
        shake(at: drop, amplitude: 7, life: 0.35, frequency: 22)
        for _ in 0..<count(28) {
            front(.init(kind: .drop, color: cool[0],
                        origin: CGPoint(x: center.x + range(-95, 95) * scale, y: center.y - range(20, 70) * scale),
                        velocity: CGVector(dx: range(-15, 15) * scale, dy: range(90, 210) * scale),
                        gravity: 160 * scale, delay: drop + range(0, 0.9), life: range(0.7, 1.3),
                        size: range(2, 3.6) * scale, trail: 0.06))
        }
        let haloCenter = CGPoint(x: center.x, y: center.y - 78 * scale)
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi)
            let radius = range(52, 88) * scale
            let start = CGPoint(x: haloCenter.x + cos(angle) * radius, y: haloCenter.y + sin(angle) * radius)
            front(.init(kind: .star, color: pick(cool), origin: start, velocity: .zero,
                        delay: drop + range(0.05, 0.45), life: range(1.1, 1.6),
                        size: range(5, 10) * scale, spin: range(-3, 3), phase: angle,
                        motion: .orbital(center: haloCenter, startRadius: radius, radialVelocity: 0, angularVelocity: 4.0)))
        }
        cue(.swoosh, at: 0.05, intensity: 0.6, x: center.x, pitch: 0.85)
        cue(.boing, at: drop, intensity: 0.75, x: center.x, pitch: 0.78)
        cue(.honk, at: drop + 0.18, intensity: 0.65, x: center.x, pitch: 0.72)
    }

    /// `duck_parade`: a cheerful line of ducks waddles across on bouncy waves with pond bubbles and playful quack honks.
    mutating func duckParade() {
        script.glyphs = ["🦆"]  // l10n:exempt: emoji drawn as particles
        let pond = [Color(red: 0.36, green: 0.86, blue: 1), Color(red: 1, green: 0.88, blue: 0.24), .white]
        let ducks = max(5, count(8))

        for index in 0..<ducks {
            let delay = Double(index) * 0.2
            let y = height * (0.68 + Double(index % 3) * 0.06)
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -50 * scale, y: y),
                        velocity: CGVector(dx: width * 0.52, dy: 0), delay: delay, life: 2.3,
                        size: range(48, 66) * scale, trail: 0, phase: Double(index) * 0.9,
                        motion: .wave(amplitude: 16 * scale, frequency: 6.5)))
        }
        for _ in 0..<count(44) {
            front(.init(kind: .bubble, color: pick(pond),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.62, 0.92)),
                        velocity: CGVector(dx: range(15, 55) * scale, dy: -range(80, 190) * scale),
                        delay: range(0.1, 1.9), life: range(1.1, 1.8), size: range(8, 18) * scale,
                        sway: range(6, 14) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.honk, at: 0.14, intensity: 0.65, x: width * 0.25, pitch: 1.45)
        cue(.bubblePop, at: 0.56, intensity: 0.6, x: width * 0.5, pitch: 1.2)
        cue(.honk, at: 0.96, intensity: 0.65, x: width * 0.72, pitch: 1.55)
        cue(.splash, at: 1.3, intensity: 0.5, x: width * 0.55, pitch: 1.15)
    }

    // MARK: - Mood (4)

    /// `brain_freeze`: frosty cyan lightning bolts strike center as ice shards burst and crystalline 6-arm snowflakes swirl down.
    mutating func brainFreeze() {
        script.glyphs = ["🥶"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.52
        script.backdropColor = Color(red: 0.03, green: 0.10, blue: 0.20)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let ice = [Color(red: 0.48, green: 0.92, blue: 1), Color(red: 0.78, green: 0.96, blue: 1), .white]

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.7,
                    size: 112 * scale, trail: 0, sway: 7 * scale, swayRate: 28, beats: [0.3, 1.0]))
        shake(at: 0.25, amplitude: 8, life: 0.45, frequency: 34)
        for _ in 0..<3 {
            let start = CGPoint(x: width * range(0.15, 0.85), y: 0)
            var pts = [start]
            for step in 1...5 {
                let frac = Double(step) / 5.0
                pts.append(CGPoint(x: start.x + (center.x - start.x) * frac + range(-22, 22) * scale,
                                   y: start.y + (center.y - start.y) * frac))
            }
            light(.init(kind: .bolt, color: ice[0], origin: .zero, velocity: .zero,
                        delay: range(0.15, 0.75), life: 0.45, size: 2.2 * scale, phase: range(0, 6.28), points: pts))
        }
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(110, 290) * scale
            light(.init(kind: .shard, color: pick(ice), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: 0.24 + range(0, 0.3), life: range(0.75, 1.35),
                        size: range(8, 16) * scale, spin: range(-6, 6), phase: range(0, 6.28)))
        }
        for _ in 0..<count(56) {
            front(.init(kind: .flake, color: pick(ice),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: -20 * scale),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: height * range(0.28, 0.5)),
                        delay: range(0, 1.5), life: range(1.6, 2.5), size: range(4, 9) * scale,
                        twinkle: true, spin: range(-2.5, 2.5),
                        sway: range(10, 24) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.ice, at: 0.22, intensity: 0.8, x: center.x, pitch: 1.15)
        cue(.zap, at: 0.34, intensity: 0.7, x: center.x, pitch: 1.3)
        cue(.breeze, at: 0.45, intensity: 0.55, x: center.x, pitch: 1.25)
    }

    /// `spotlight`: dramatic theater darkens as twin warm spotlight beams sweep and lock onto center with applause and harp.
    mutating func spotlight() {
        script.glyphs = ["🎭"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.68
        script.backdropColor = Color(red: 0.04, green: 0.02, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let beam = [Color(red: 1, green: 0.90, blue: 0.58), Color(red: 1, green: 0.68, blue: 0.34), .white]

        back(.init(kind: .beam, color: beam[0], origin: CGPoint(x: width * 0.14, y: -12 * scale), velocity: .zero,
                   delay: 0.05, life: 3.1, size: height * 0.95, trail: 0.28, spin: 0.1, phase: 1.18))
        back(.init(kind: .beam, color: beam[1], origin: CGPoint(x: width * 0.86, y: -12 * scale), velocity: .zero,
                   delay: 0.12, life: 3.0, size: height * 0.95, trail: 0.28, spin: -0.1, phase: 1.96))
        back(.init(kind: .glow, color: beam[0], origin: center, velocity: .zero, delay: 0.35, life: 2.6, size: 170 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.3, life: 2.6,
                    size: 112 * scale, trail: 0, beats: [0.35, 1.1]))
        for _ in 0..<count(44) {
            light(.init(kind: .spark, color: pick(beam),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.85)),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(15, 50) * scale),
                        drag: 0.7, delay: range(0.2, 2.0), life: range(0.9, 1.6),
                        size: range(1.8, 3.6) * scale, twinkle: true))
        }
        cue(.swoosh, at: 0.08, intensity: 0.6, x: width * 0.3, pitch: 0.85)
        cue(.applause, at: 0.55, intensity: 0.8, x: center.x)
        cue(.harp, at: 1.25, intensity: 0.5, x: center.x, pitch: 1.08)
    }

    /// `bubble_tea`: warm milk-tea glow with wave-rising tapioca pearls, translucent bubbles, and crisp layered bubble pops.
    mutating func bubbleTea() {
        script.glyphs = ["🧋"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let boba = [Color(red: 0.84, green: 0.62, blue: 0.38), Color(red: 0.96, green: 0.82, blue: 0.62),
                    Color(red: 0.30, green: 0.20, blue: 0.14), .white]

        back(.init(kind: .glow, color: boba[0], origin: center, velocity: .zero, delay: 0.08, life: 2.9, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 116 * scale, trail: 0, beats: [0.35, 0.95]))
        for _ in 0..<count(48) {
            front(.init(kind: .bubble, color: pick(boba),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height + range(0, 70) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(110, 240) * scale),
                        delay: range(0, 1.6), life: range(1.4, 2.2), size: range(8, 19) * scale,
                        phase: range(0, 6.28),
                        motion: .wave(amplitude: range(8, 18) * scale, frequency: range(2.2, 3.8))))
        }
        cue(.bubblePop, at: 0.2, intensity: 0.7, x: width * 0.4, pitch: 0.95)
        cue(.fizz, at: 0.35, intensity: 0.55, x: center.x)
        cue(.bubblePop, at: 0.72, intensity: 0.65, x: width * 0.58, pitch: 1.25)
        cue(.bubblePop, at: 1.12, intensity: 0.6, x: width * 0.48, pitch: 1.45)
    }

    /// `campfire`: crackling drawn flames and rising orange embers dance over a cozy firepit under a starry night sky.
    mutating func campfire() {
        script.glyphs = ["🏕️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.10)
        let fire = CGPoint(x: width / 2, y: height * 0.72)
        let embers = [Color(red: 1, green: 0.42, blue: 0.12), Color(red: 1, green: 0.72, blue: 0.22),
                      Color(red: 1, green: 0.90, blue: 0.48)]

        back(.init(kind: .glow, color: embers[0], origin: fire, velocity: .zero, delay: 0.05, life: 3.3, size: 205 * scale))
        front(.init(kind: .glyph, color: .white, origin: fire, velocity: .zero, delay: 0.05, life: 3.2,
                    size: 108 * scale, trail: 0))
        for _ in 0..<count(12) {
            light(.init(kind: .flame, color: pick([embers[0], embers[1]]),
                        origin: CGPoint(x: fire.x + range(-28, 28) * scale, y: fire.y - 16 * scale),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(24, 62) * scale),
                        drag: 1.2, delay: range(0.05, 1.9), life: range(0.75, 1.3),
                        size: range(18, 34) * scale, sway: range(4, 10) * scale, swayRate: 5.5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: Color(white: 0.55),
                       origin: CGPoint(x: fire.x + range(-26, 26) * scale, y: fire.y - 30 * scale),
                       velocity: CGVector(dx: range(-18, 18) * scale, dy: -range(65, 130) * scale),
                       drag: 0.6, delay: range(0.1, 1.8), life: range(1.5, 2.3), size: range(34, 62) * scale,
                       sway: range(10, 22) * scale, swayRate: 1.8, phase: range(0, 6.28)))
        }
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick(embers),
                        origin: CGPoint(x: fire.x + range(-45, 45) * scale, y: fire.y - range(0, 30) * scale),
                        velocity: CGVector(dx: range(-28, 28) * scale, dy: -range(95, 240) * scale),
                        drag: 0.9, delay: range(0, 2.1), life: range(0.9, 1.7),
                        size: range(1.8, 3.8) * scale, trail: 0.06, twinkle: true, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(10, 24) * scale, frequency: range(2.0, 3.6))))
        }
        cue(.crackle, at: 0.08, intensity: 0.7, x: fire.x, pitch: 0.95)
        cue(.breeze, at: 0.4, intensity: 0.4, x: fire.x, pitch: 0.85)
        cue(.shimmer, at: 1.3, intensity: 0.45, x: fire.x)
    }
}
