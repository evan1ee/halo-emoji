import SwiftUI

/// Expanded Express Pack 2 choreographies — Nature & Seasons, Magic, and Support (12 effects).
extension EffectStage {
    // MARK: - Nature & Seasons (4)

    /// `jellyfish`: bioluminescent jellyfish pulse upward on sinuous ocean waves with trailing glows and rising bubbles.
    mutating func jellyfish() {
        script.glyphs = ["🪼"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.02, green: 0.05, blue: 0.16)
        let bio = [Color(red: 0.22, green: 0.90, blue: 1), Color(red: 0.66, green: 0.46, blue: 1),
                   Color(red: 1, green: 0.44, blue: 0.82)]

        for _ in 0..<max(6, count(12)) {
            let x = width * range(0.1, 0.9)
            let startY = height + range(20, 140) * scale
            let speed = height * range(0.22, 0.34)
            let delay = range(0, 1.2)
            let life = range(2.6, 3.4)
            let size = range(42, 68) * scale
            let waveAmp = range(14, 28) * scale
            let waveFreq = range(1.2, 2.0)
            let phase = range(0, 6.28)
            let motion = EffectScript.Particle.Motion.wave(amplitude: waveAmp, frequency: waveFreq)
            back(.init(kind: .glow, color: pick(bio), origin: CGPoint(x: x, y: startY),
                       velocity: CGVector(dx: 0, dy: -speed), delay: delay, life: life,
                       size: size * 1.45, phase: phase, motion: motion))
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: startY),
                        velocity: CGVector(dx: 0, dy: -speed), delay: delay, life: life,
                        size: size, trail: 0, phase: phase, beats: [0.4, 1.2, 2.0], motion: motion))
        }
        for _ in 0..<count(42) {
            front(.init(kind: .bubble, color: pick(bio + [.white]),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height + range(0, 60) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(90, 210) * scale),
                        delay: range(0, 1.8), life: range(1.6, 2.5), size: range(6, 16) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.splash, at: 0.08, intensity: 0.45, x: width * 0.5, pitch: 0.78)
        cue(.harp, at: 0.55, intensity: 0.5, x: width * 0.4, pitch: 0.86)
        cue(.windChime, at: 1.35, intensity: 0.45, x: width * 0.6, pitch: 1.1)
        cue(.shimmer, at: 1.9, intensity: 0.4, x: width * 0.5)
    }

    /// `tropical_bloom`: hibiscus blossoms and palms ride wave trade winds beneath a warm golden sunbeam and turquoise bubbles.
    mutating func tropicalBloom() {
        script.glyphs = ["🌺", "🌴"]  // l10n:exempt: emoji drawn as particles
        let island = [Color(red: 1, green: 0.28, blue: 0.52), Color(red: 1, green: 0.76, blue: 0.20),
                      Color(red: 0.14, green: 0.84, blue: 0.78), Color(red: 0.22, green: 0.80, blue: 0.42)]

        back(.init(kind: .beam, color: island[1], origin: CGPoint(x: width * 0.88, y: -10 * scale),
                   velocity: .zero, delay: 0, life: 2.9, size: height * 0.9, trail: 0.34, spin: 0.04, phase: 2.18))
        for _ in 0..<max(8, count(15)) {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: -40 * scale, y: height * range(0.14, 0.82)),
                        velocity: CGVector(dx: width * range(0.38, 0.58), dy: range(-36, 36) * scale),
                        delay: range(0, 1.1), life: range(2.0, 2.8), size: range(36, 58) * scale,
                        trail: chance(0.75) ? 0 : 1, spin: range(-2.5, 2.5), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(14, 28) * scale, frequency: range(2.0, 3.4))))
        }
        for _ in 0..<count(38) {
            confetti(at: CGPoint(x: -20 * scale, y: height * range(0.1, 0.85)),
                     velocity: CGVector(dx: width * range(0.32, 0.55), dy: range(-60, 60) * scale),
                     time: range(0, 1.3), palette: island, gravity: 70 * scale, drag: 0.7)
        }
        for _ in 0..<count(20) {
            front(.init(kind: .bubble, color: island[2],
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.5, 0.95)),
                        velocity: CGVector(dx: range(20, 60) * scale, dy: -range(80, 160) * scale),
                        delay: range(0.2, 1.5), life: range(1.2, 1.9), size: range(8, 16) * scale,
                        sway: range(6, 12) * scale, swayRate: 2.5, phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.55, x: width * 0.3, pitch: 1.1)
        cue(.bubblePop, at: 0.55, intensity: 0.55, x: width * 0.5, pitch: 1.2)
        cue(.windChime, at: 1.05, intensity: 0.55, x: width * 0.7, pitch: 1.15)
    }

    /// `spring_sprout`: a quick spring shower falls, then a golden sunbeam breaks through as green sprouts spring up from below.
    mutating func springSprout() {
        script.glyphs = ["🌱", "🌷"]  // l10n:exempt: emoji drawn as particles
        let spring = [Color(red: 0.24, green: 0.84, blue: 0.42), Color(red: 0.62, green: 0.94, blue: 0.44),
                      Color(red: 1, green: 0.58, blue: 0.74), Color(red: 1, green: 0.88, blue: 0.36)]
        let bloom = 0.75

        for _ in 0..<count(44) {
            front(.init(kind: .drop, color: Color(red: 0.56, green: 0.82, blue: 1).opacity(0.75),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: -20 * scale),
                        velocity: CGVector(dx: 25 * scale, dy: height * range(0.95, 1.3)),
                        delay: range(0, 0.7), life: range(0.55, 0.85), size: range(1.5, 2.6) * scale, trail: 0.06))
        }
        back(.init(kind: .beam, color: spring[3], origin: CGPoint(x: width / 2, y: -12 * scale), velocity: .zero,
                   delay: bloom, life: 2.6, size: height * 0.9, trail: 0.45, spin: 0.03, phase: .pi / 2))
        for index in 0..<max(7, count(13)) {
            let x = width * (0.1 + 0.8 * (Double(index) / Double(max(6, count(13) - 1)))) + range(-14, 14) * scale
            let targetY = height * range(0.58, 0.84)
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: height + 36 * scale),
                        velocity: .zero, delay: bloom + range(0, 0.55), life: range(2.0, 2.7), size: range(40, 62) * scale,
                        trail: chance(0.6) ? 0 : 1, sway: range(5, 12) * scale, swayRate: 2.0, phase: range(0, 6.28),
                        motion: .spring(target: CGPoint(x: x, y: targetY), stiffness: 46, damping: 9)))
        }
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(spring),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.3, 0.88)),
                        velocity: CGVector(dx: 0, dy: -range(20, 60) * scale),
                        delay: bloom + range(0.1, 1.4), life: range(0.8, 1.3),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.rain, at: 0.04, intensity: 0.5, x: width * 0.5)
        cue(.splash, at: 0.52, intensity: 0.42, x: width * 0.5, pitch: 1.25)
        cue(.harp, at: bloom, intensity: 0.6, x: width * 0.5, pitch: 1.14)
        cue(.windChime, at: bloom + 0.4, intensity: 0.55, x: width * 0.5, pitch: 1.22)
    }

    /// `volcano`: deep seismic rumble and drawn flame plumes erupt from below with parabolic magma sparks and billowing ash.
    mutating func volcano() {
        script.glyphs = ["🌋"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.12, green: 0.03, blue: 0.02)
        let vent = CGPoint(x: width / 2, y: height * 0.76)
        let lava = [Color(red: 1, green: 0.24, blue: 0.08), Color(red: 1, green: 0.56, blue: 0.10),
                    Color(red: 1, green: 0.88, blue: 0.28)]
        let erupt = 0.32

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: vent.x, y: vent.y + 10 * scale),
                    velocity: .zero, delay: 0, life: 2.8, size: 112 * scale, trail: 0, beats: [erupt, erupt + 0.5]))
        flash(at: erupt, color: lava[1], strength: 0.36, life: 0.3)
        shake(at: erupt, amplitude: 16, life: 0.58, frequency: 28)
        shake(at: erupt + 0.6, amplitude: 9, life: 0.4, frequency: 24)
        for _ in 0..<count(18) {
            let angle = range(-2.1, -1.04), speed = range(150, 340) * scale
            light(.init(kind: .flame, color: pick(lava),
                        origin: CGPoint(x: vent.x + range(-22, 22) * scale, y: vent.y - 26 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.22, drag: 1.2, delay: erupt + range(0, 0.45), life: range(0.75, 1.35),
                        size: range(26, 48) * scale, sway: range(4, 10) * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(28) {
            back(.init(kind: .smoke, color: Color(white: range(0.28, 0.48)), origin: CGPoint(x: vent.x + range(-30, 30) * scale, y: vent.y - 30 * scale),
                       velocity: CGVector(dx: range(-90, 90) * scale, dy: -range(130, 290) * scale),
                       drag: 1.1, delay: erupt + range(0, 0.6), life: range(1.5, 2.4), size: range(48, 92) * scale))
        }
        for _ in 0..<count(74) {
            let angle = range(-2.25, -0.89), speed = range(260, 660) * scale
            light(.init(kind: .spark, color: pick(lava), origin: CGPoint(x: vent.x + range(-18, 18) * scale, y: vent.y - 25 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: height * 0.62, drag: 0.9, delay: erupt + range(0, 0.55), life: range(1.0, 1.9),
                        size: range(2.4, 4.8) * scale, trail: 0.08, twinkle: true))
        }
        cue(.bassDrop, at: erupt, intensity: 1.0, x: vent.x, pitch: 0.72)
        cue(.fire, at: erupt + 0.08, intensity: 0.85, x: vent.x, pitch: 0.9)
        cue(.thunder, at: erupt + 0.3, intensity: 0.75, x: vent.x)
    }

    // MARK: - Magic (4)

    /// `portal`: orbiting arcane shards and sparks spiral inward around a swirling vortex before snapping open in a cyan flash.
    mutating func portal() {
        script.glyphs = ["🌀"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.04, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let rift = [Color(red: 0.56, green: 0.28, blue: 1), Color(red: 0.20, green: 0.86, blue: 1),
                    Color(red: 0.96, green: 0.36, blue: 0.88), .white]
        let open = 0.95

        back(.init(kind: .glow, color: rift[0], origin: center, velocity: .zero, delay: 0.05, life: 2.9, size: 178 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 108 * scale, trail: 0, spin: 4.5, beats: [open]))
        for index in 0..<6 {
            front(.init(kind: .ring, color: rift[index % 3], origin: center, velocity: .zero,
                        delay: 0.1 + Double(index) * 0.22, life: 0.95, size: (140 + Double(index) * 24) * scale))
        }
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi)
            let radius = range(80, 195) * scale
            let life = range(0.6, 1.0)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .shard, color: pick(rift), origin: start, velocity: .zero,
                        delay: range(0, open * 0.85), life: life, size: range(8, 15) * scale,
                        spin: range(-7, 7), phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius * 0.85 / life, angularVelocity: range(4.0, 6.5))))
        }
        for _ in 0..<count(54) {
            let angle = range(0, 2 * .pi)
            let radius = range(90, 210) * scale
            let life = range(0.55, 0.95)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: pick(rift), origin: start, velocity: .zero,
                        delay: range(0, open), life: life,
                        size: range(2, 3.8) * scale, trail: 0.08, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius * 0.9 / life, angularVelocity: range(3.8, 6.2))))
        }
        light(.init(kind: .flash, color: rift[1], origin: center, velocity: .zero, delay: open, life: 0.35, size: 190 * scale))
        cue(.vortex, at: 0.06, intensity: 0.8, x: center.x, pitch: 0.95)
        cue(.zap, at: open, intensity: 0.85, x: center.x, pitch: 1.2)
        cue(.sparklePing, at: open + 0.12, intensity: 0.65, x: center.x, pitch: 1.3)
    }

    /// `phoenix`: fiery wing ribbons unfurl as a phoenix springs upward into a blaze of drawn flames, embers, and a resonant gong.
    mutating func phoenix() {
        script.glyphs = ["🐦‍🔥"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.12, green: 0.03, blue: 0.03)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let flame = [Color(red: 1, green: 0.30, blue: 0.10), Color(red: 1, green: 0.62, blue: 0.12),
                     Color(red: 1, green: 0.90, blue: 0.36), .white]
        let rise = 0.55

        for index in 0..<3 {
            back(.init(kind: .ribbon, color: flame[index], origin: CGPoint(x: center.x, y: height * 0.72),
                       velocity: CGVector(dx: 0, dy: -height * 0.22), delay: Double(index) * 0.1, life: 2.7,
                       size: 62 * scale, sway: 32 * scale, swayRate: 3.2, phase: Double(index) * 1.5))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: height * 0.84),
                    velocity: .zero, delay: 0.05, life: 2.9, size: 118 * scale, trail: 0,
                    beats: [rise, rise + 0.55],
                    motion: .spring(target: center, stiffness: 42, damping: 8.5)))
        light(.init(kind: .flash, color: flame[1], origin: center, velocity: .zero, delay: rise, life: 0.4, size: 195 * scale))
        shake(at: rise, amplitude: 10, life: 0.38, frequency: 28)
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(90, 250) * scale
            light(.init(kind: .flame, color: pick(flame),
                        origin: CGPoint(x: center.x + range(-35, 35) * scale, y: center.y + range(-10, 45) * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 75 * scale),
                        drag: 1.4, delay: rise + range(0, 0.4), life: range(0.75, 1.3),
                        size: range(22, 42) * scale, sway: range(4, 10) * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(62) {
            let angle = range(0, 2 * .pi), speed = range(100, 360) * scale
            light(.init(kind: .spark, color: pick(flame), origin: CGPoint(x: center.x + range(-40, 40) * scale, y: center.y + range(-20, 60) * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 80 * scale),
                        drag: 1.5, delay: rise + range(0, 0.6), life: range(0.8, 1.5),
                        size: range(2, 4.2) * scale, trail: 0.07, twinkle: true))
        }
        cue(.launch, at: 0.05, intensity: 0.75, x: center.x)
        cue(.fire, at: rise - 0.05, intensity: 0.8, x: center.x, pitch: 1.1)
        cue(.gong, at: rise, intensity: 0.9, x: center.x, pitch: 0.92)
        cue(.shimmer, at: rise + 0.35, intensity: 0.65, x: center.x)
    }

    /// `time_warp`: golden hourglass sands cascade while counter-orbiting chrono sparks and silver time rings bend space.
    mutating func timeWarp() {
        script.glyphs = ["⏳"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.04, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let chrono = [Color(red: 1, green: 0.84, blue: 0.36), Color(red: 0.72, green: 0.88, blue: 1), .white]

        back(.init(kind: .glow, color: chrono[0], origin: center, velocity: .zero, delay: 0.1, life: 3.1, size: 155 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.0,
                    size: 108 * scale, trail: 0, spin: 1.05, beats: [0.4, 1.2, 2.0]))
        for beat in [0.35, 1.05, 1.75] {
            front(.init(kind: .ring, color: chrono[1], origin: center, velocity: .zero, delay: beat, life: 1.1, size: 255 * scale))
        }
        for _ in 0..<count(28) {
            let angle = range(0, 2 * .pi)
            let radius = range(70, 155) * scale
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: chrono[1], origin: start, velocity: .zero,
                        delay: range(0.05, 1.6), life: range(0.9, 1.5),
                        size: range(2, 3.6) * scale, trail: 0.07, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius, radialVelocity: 0,
                                         angularVelocity: chance(0.5) ? 3.2 : -3.2)))
        }
        for _ in 0..<count(44) {
            let x = center.x + range(-24, 24) * scale
            light(.init(kind: .spark, color: pick(chrono), origin: CGPoint(x: x, y: center.y - 60 * scale),
                        velocity: CGVector(dx: range(-35, 35) * scale, dy: range(80, 210) * scale),
                        drag: 0.7, delay: range(0.1, 2.1), life: range(0.8, 1.4),
                        size: range(1.8, 3.4) * scale, trail: 0.05, twinkle: true))
        }
        cue(.bell, at: 0.35, intensity: 0.7, x: center.x, pitch: 1.15)
        cue(.vortex, at: 0.95, intensity: 0.65, x: center.x, pitch: 1.25)
        cue(.bell, at: 1.75, intensity: 0.6, x: center.x, pitch: 0.88)
        cue(.shimmer, at: 1.95, intensity: 0.5, x: center.x)
    }

    /// `glitch_rain`: vertical emerald digital rain cascades in staggered columns with cyber glitch bursts and screen jitters.
    mutating func glitchRain() {
        script.glyphs = ["👾"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.68
        script.backdropColor = Color(red: 0.01, green: 0.06, blue: 0.04)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let matrix = [Color(red: 0.14, green: 0.96, blue: 0.46), Color(red: 0.42, green: 1, blue: 0.68),
                      Color(red: 0.22, green: 0.92, blue: 1)]

        for _ in 0..<count(74) {
            let col = Double(Int(range(0, 12))) / 12.0
            let x = width * (0.06 + col * 0.88)
            front(.init(kind: .drop, color: pick(matrix), origin: CGPoint(x: x, y: -30 * scale),
                        velocity: CGVector(dx: 0, dy: height * range(0.55, 1.05)),
                        delay: range(0, 1.8), life: range(1.0, 1.6), size: range(2.2, 4.2) * scale, trail: 0.12))
        }
        for _ in 0..<count(28) {
            light(.init(kind: .spark, color: pick(matrix),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.1, 0.88)),
                        velocity: .zero, delay: range(0.1, 2.2), life: range(0.35, 0.7),
                        size: range(2.2, 4.0) * scale, twinkle: true))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.25, life: 2.3,
                    size: 98 * scale, trail: 0, sway: 14 * scale, swayRate: 20, beats: [0.5, 1.3]))
        flash(at: 0.45, color: matrix[2], strength: 0.2, life: 0.12)
        flash(at: 1.25, color: matrix[0], strength: 0.2, life: 0.12)
        shake(at: 0.45, amplitude: 5, life: 0.16, frequency: 40)
        shake(at: 1.25, amplitude: 5, life: 0.16, frequency: 40)
        cue(.glitch, at: 0.12, intensity: 0.75, x: width * 0.35, pitch: 1.0)
        cue(.arcade, at: 0.55, intensity: 0.65, x: width * 0.5, pitch: 0.88)
        cue(.glitch, at: 1.25, intensity: 0.7, x: width * 0.65, pitch: 1.35)
    }

    // MARK: - Support (4)

    /// `fist_bump`: two fists rush in from left and right, colliding with a punchy sub-bass shockwave, starburst, and shake.
    mutating func fistBump() {
        script.glyphs = ["🤜", "🤛", "👊"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let hit = 0.44
        let energy = [Color(red: 1, green: 0.76, blue: 0.18), Color(red: 1, green: 0.46, blue: 0.20),
                      Color(red: 0.28, green: 0.82, blue: 1), .white]

        cue(.swoosh, at: 0.04, intensity: 0.7, x: width * 0.2, pitch: 1.1)
        cue(.swoosh, at: 0.06, intensity: 0.7, x: width * 0.8, pitch: 1.15)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -50 * scale, y: center.y),
                    velocity: .zero, delay: 0, life: hit + 0.1, size: 92 * scale, trail: 0,
                    motion: .homing(target: CGPoint(x: center.x - 24 * scale, y: center.y), arcHeight: 16 * scale)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width + 50 * scale, y: center.y),
                    velocity: .zero, delay: 0, life: hit + 0.1, size: 92 * scale, trail: 1,
                    motion: .homing(target: CGPoint(x: center.x + 24 * scale, y: center.y), arcHeight: 16 * scale)))
        front(.init(kind: .burst, color: energy[0], origin: center, velocity: .zero, delay: hit, life: 0.65,
                    size: 170 * scale, spin: 0.3, phase: range(0, 6.28)))
        front(.init(kind: .ring, color: energy[0], origin: center, velocity: .zero, delay: hit, life: 0.7, size: 235 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: hit + 0.04, life: 1.9,
                    size: 108 * scale, trail: 2, beats: [0.04]))
        flash(at: hit, color: energy[0], strength: 0.32, life: 0.22)
        shake(at: hit, amplitude: 13, life: 0.38, frequency: 32)
        for _ in 0..<count(48) {
            let angle = range(0, 2 * .pi), speed = range(140, 420) * scale
            light(.init(kind: .spark, color: pick(energy), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: hit + range(0, 0.08), life: range(0.6, 1.1),
                        size: range(2, 4.2) * scale, trail: 0.06, twinkle: true))
        }
        cue(.bassDrop, at: hit, intensity: 0.95, x: center.x, pitch: 1.05)
        cue(.clap, at: hit + 0.04, intensity: 0.85, x: center.x)
    }

    /// `rocket_launch`: launchpad flames and smoke billow as a rocket curves along a Bezier ascent and bursts into orbital stars.
    mutating func rocketLaunch() {
        script.glyphs = ["🚀"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.14)
        let pad = CGPoint(x: width * 0.22, y: height * 0.84)
        let apex = CGPoint(x: width * 0.78, y: height * 0.20)
        let flight = 1.25
        let exhaust = [Color(red: 1, green: 0.64, blue: 0.16), Color(red: 1, green: 0.32, blue: 0.18),
                       Color(red: 0.38, green: 0.86, blue: 1), .white]

        shake(at: 0.08, amplitude: 9, life: 0.58, frequency: 26)
        for _ in 0..<count(14) {
            light(.init(kind: .flame, color: pick([exhaust[0], exhaust[1]]),
                        origin: CGPoint(x: pad.x + range(-22, 22) * scale, y: pad.y + range(-8, 18) * scale),
                        velocity: CGVector(dx: range(-60, 40) * scale, dy: range(20, 80) * scale),
                        drag: 1.8, delay: range(0, 0.45), life: range(0.45, 0.85),
                        size: range(20, 38) * scale, sway: 4 * scale, swayRate: 6, phase: range(0, 6.28)))
        }
        for _ in 0..<count(24) {
            back(.init(kind: .smoke, color: Color(white: range(0.65, 0.9)),
                       origin: CGPoint(x: pad.x + range(-35, 35) * scale, y: pad.y + range(-10, 25) * scale),
                       velocity: CGVector(dx: range(-70, 70) * scale, dy: range(-20, 40) * scale),
                       drag: 1.4, delay: range(0, 0.55), life: range(1.3, 2.1), size: range(42, 80) * scale))
        }
        let trajectory = EffectScript.Particle.Motion.bezier(
            control1: CGPoint(x: width * 0.26, y: height * 0.48),
            control2: CGPoint(x: width * 0.54, y: height * 0.28),
            target: apex
        )
        front(.init(kind: .glyph, color: .white, origin: pad, velocity: .zero,
                    delay: 0.05, life: flight, size: 84 * scale, trail: 0, motion: trajectory))
        light(.init(kind: .comet, color: exhaust[0], origin: pad, velocity: .zero,
                    delay: 0.08, life: flight, size: 6 * scale, trail: 0.22, motion: trajectory))
        light(.init(kind: .flash, color: exhaust[2], origin: apex, velocity: .zero, delay: flight + 0.05, life: 0.4, size: 175 * scale))
        for _ in 0..<count(56) {
            let angle = range(0, 2 * .pi), speed = range(90, 340) * scale
            light(.init(kind: .spark, color: pick(exhaust), origin: apex,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 160 * scale, drag: 1.6, delay: flight + 0.05 + range(0, 0.1), life: range(0.9, 1.6),
                        size: range(2, 4) * scale, trail: 0.06, twinkle: true))
        }
        cue(.launch, at: 0.05, intensity: 0.9, x: pad.x)
        cue(.fire, at: 0.1, intensity: 0.7, x: pad.x, pitch: 0.85)
        cue(.whistle, at: 0.35, intensity: 0.65, x: width * 0.5)
        cue(.boom, at: flight + 0.05, intensity: 0.9, x: apex.x)
        cue(.sparklePing, at: flight + 0.14, intensity: 0.6, x: apex.x, pitch: 1.25)
    }

    /// `warm_bowl`: a cozy amber glow cradles a steaming noodle bowl as sinuous wave steam curls and warm hearts drift upward.
    mutating func warmBowl() {
        script.glyphs = ["🍜"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.54)
        let cozy = [Color(red: 1, green: 0.72, blue: 0.32), Color(red: 1, green: 0.50, blue: 0.56),
                    Color(red: 1, green: 0.92, blue: 0.76)]

        back(.init(kind: .glow, color: cozy[0], origin: center, velocity: .zero, delay: 0.08, life: 3.1, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.0,
                    size: 112 * scale, trail: 0, beats: [0.4, 1.3]))
        for _ in 0..<count(24) {
            back(.init(kind: .smoke, color: cozy[2],
                       origin: CGPoint(x: center.x + range(-36, 36) * scale, y: center.y - 34 * scale),
                       velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(65, 135) * scale),
                       drag: 0.5, delay: range(0.1, 1.6), life: range(1.3, 2.0), size: range(24, 48) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.8, 3.0))))
        }
        for _ in 0..<count(22) {
            front(.init(kind: .heart, color: pick(cozy),
                        origin: CGPoint(x: center.x + range(-70, 70) * scale, y: center.y - range(20, 60) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(55, 120) * scale),
                        drag: 0.7, delay: range(0.25, 1.8), life: range(1.2, 1.9), size: range(12, 22) * scale,
                        sway: range(6, 14) * scale, swayRate: range(2, 3.5), phase: range(0, 6.28)))
        }
        cue(.squeeze, at: 0.15, intensity: 0.7, x: center.x)
        cue(.harp, at: 0.45, intensity: 0.55, x: center.x, pitch: 0.96)
        cue(.shimmer, at: 0.95, intensity: 0.5, x: center.x)
    }

    /// `gold_star`: a gleaming gold star stamps into center via spring physics with halo rays, crystal shards, and crisp fanfare.
    mutating func goldStar() {
        script.glyphs = ["⭐"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.38
        script.backdropColor = Color(red: 0.06, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let stamp = 0.34
        let gold = [Color(red: 1, green: 0.86, blue: 0.22), Color(red: 1, green: 0.95, blue: 0.62), .white]

        back(.init(kind: .ray, color: gold[0], origin: center, velocity: .zero, delay: stamp, life: 2.5,
                   size: 255 * scale, trail: 12, spin: 0.35, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 72 * scale),
                    velocity: .zero, delay: 0.04, life: 2.8, size: 124 * scale, trail: 0, spin: 0.25,
                    beats: [stamp, stamp + 0.5],
                    motion: .spring(target: center, stiffness: 86, damping: 10)))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: stamp, life: 0.35, size: 180 * scale))
        front(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: stamp, life: 0.75, size: 225 * scale))
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(150, 340) * scale
            light(.init(kind: .shard, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: stamp + range(0, 0.12), life: range(0.7, 1.3),
                        size: range(8, 15) * scale, spin: range(-6, 6), phase: range(0, 6.28)))
        }
        for _ in 0..<count(38) {
            let angle = range(0, 2 * .pi), speed = range(110, 350) * scale
            front(.init(kind: .star, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: stamp + range(0, 0.2), life: range(0.8, 1.5),
                        size: range(5, 11) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        cue(.sparklePing, at: stamp, intensity: 0.85, x: center.x, pitch: 1.35)
        cue(.clink, at: stamp + 0.08, intensity: 0.85, x: center.x, pitch: 1.25)
        cue(.fanfare, at: stamp + 0.2, intensity: 0.8, x: center.x, pitch: 1.05)
    }
}
