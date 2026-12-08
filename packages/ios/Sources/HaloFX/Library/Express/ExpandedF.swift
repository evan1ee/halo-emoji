import SwiftUI

/// Expanded Express Pack 3 choreographies — Nature & Seasons, Magic, and Support (12 effects).
extension EffectStage {
    // MARK: - Nature & Seasons (4)

    /// `solar_eclipse`: a glowing golden corona arc flares around a dark eclipsed sun with a diamond-ring flash and resonant gong.
    mutating func solarEclipse() {
        script.glyphs = ["🌑"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.74
        script.backdropColor = Color(red: 0.02, green: 0.02, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let corona = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 1, green: 0.56, blue: 0.18), .white]
        let totality = 0.72

        back(.init(kind: .glow, color: corona[1], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 190 * scale))
        back(.init(kind: .arc, color: corona[0], origin: CGPoint(x: center.x, y: center.y + 8 * scale), velocity: .zero,
                   delay: totality - 0.06, life: 2.6, size: 155 * scale, trail: 0.16))
        back(.init(kind: .ray, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 2.6,
                   size: 275 * scale, trail: 14, spin: 0.12, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 3.2,
                    size: 118 * scale, trail: 0, beats: [totality]))
        light(.init(kind: .flash, color: corona[0], origin: CGPoint(x: center.x + 42 * scale, y: center.y - 34 * scale),
                    velocity: .zero, delay: totality, life: 0.48, size: 150 * scale))
        front(.init(kind: .ring, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 1.2, size: 235 * scale))
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(corona),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.85)),
                        velocity: .zero, delay: range(0.2, 2.2), life: range(0.9, 1.5),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.vortex, at: 0.08, intensity: 0.65, x: center.x, pitch: 0.72)
        cue(.gong, at: totality, intensity: 0.85, x: center.x, pitch: 0.85)
        cue(.shimmer, at: totality + 0.3, intensity: 0.6, x: center.x)
    }

    /// `sakura_night`: moonlit indigo night with bamboo accents and glowing cherry petals drifting across on gentle wave currents.
    mutating func sakuraNight() {
        script.glyphs = ["🎋", "🌸"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.14)
        let night = [Color(red: 1, green: 0.68, blue: 0.84), Color(red: 0.46, green: 0.88, blue: 0.62),
                     Color(red: 1, green: 0.88, blue: 0.94), .white]

        back(.init(kind: .glow, color: night[0], origin: CGPoint(x: width * 0.78, y: height * 0.22),
                   velocity: .zero, delay: 0.1, life: 3.3, size: 175 * scale))
        for index in 0..<max(6, count(10)) {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: -30 * scale, y: height * range(0.12, 0.80)),
                        velocity: CGVector(dx: width * range(0.32, 0.50), dy: range(20, 75) * scale),
                        delay: range(0, 1.3), life: range(2.2, 3.0), size: range(30, 52) * scale,
                        trail: index % 4 == 0 ? 0 : 1, spin: range(-2.5, 2.5), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.8, 3.0))))
        }
        for _ in 0..<count(50) {
            confetti(at: CGPoint(x: -20 * scale, y: height * range(0.08, 0.78)),
                     velocity: CGVector(dx: width * range(0.28, 0.48), dy: range(15, 65) * scale),
                     time: range(0, 1.6), palette: night, gravity: 45 * scale, drag: 0.6)
        }
        cue(.breeze, at: 0.06, intensity: 0.48, x: width * 0.4, pitch: 0.9)
        cue(.windChime, at: 0.35, intensity: 0.52, x: width * 0.5, pitch: 1.08)
        cue(.lullaby, at: 0.75, intensity: 0.5, x: width * 0.5, pitch: 0.92)
        cue(.shimmer, at: 1.5, intensity: 0.42, x: width * 0.6)
    }

    /// `coral_reef`: sunlit turquoise caustic beams illuminate opposing schools of wave-swimming fish and iridescent bubbles.
    mutating func coralReef() {
        script.glyphs = ["🐠", "🐟"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.02, green: 0.12, blue: 0.22)
        let reef = [Color(red: 0.16, green: 0.88, blue: 0.92), Color(red: 0.44, green: 0.96, blue: 0.88),
                    Color(red: 1, green: 0.60, blue: 0.32), .white]

        back(.init(kind: .beam, color: reef[0], origin: CGPoint(x: width * 0.35, y: -15 * scale),
                   velocity: .zero, delay: 0.05, life: 3.2, size: height * 0.92, trail: 0.32, spin: 0.04, phase: 1.48))
        back(.init(kind: .beam, color: reef[1], origin: CGPoint(x: width * 0.68, y: -15 * scale),
                   velocity: .zero, delay: 0.12, life: 3.1, size: height * 0.92, trail: 0.28, spin: -0.04, phase: 1.66))
        for index in 0..<max(7, count(13)) {
            let fromLeft = index % 2 == 0
            let startX = fromLeft ? -40 * scale : width + 40 * scale
            let vx = (fromLeft ? 1 : -1) * width * range(0.36, 0.56)
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: startX, y: height * range(0.18, 0.80)),
                        velocity: CGVector(dx: vx, dy: range(-16, 16) * scale),
                        delay: range(0, 1.3), life: range(2.0, 2.8), size: range(36, 56) * scale,
                        trail: fromLeft ? 0 : 1, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(2.5, 4.0))))
        }
        for _ in 0..<count(48) {
            front(.init(kind: .bubble, color: pick(reef),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height + range(0, 60) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(95, 220) * scale),
                        delay: range(0, 1.8), life: range(1.5, 2.4), size: range(6, 16) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.splash, at: 0.06, intensity: 0.45, x: width * 0.5, pitch: 0.92)
        cue(.fizz, at: 0.35, intensity: 0.52, x: width * 0.5)
        cue(.harp, at: 0.78, intensity: 0.48, x: width * 0.45, pitch: 1.05)
        cue(.windChime, at: 1.35, intensity: 0.45, x: width * 0.55, pitch: 1.15)
    }

    /// `alpine_gust`: brisk diagonal 6-arm crystalline snowflakes and silver wind ribbons sweep across an icy alpine twilight.
    mutating func alpineGust() {
        script.glyphs = ["🏔️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.52
        script.backdropColor = Color(red: 0.05, green: 0.10, blue: 0.20)
        let alpine = [Color(red: 0.78, green: 0.92, blue: 1), Color(red: 0.56, green: 0.80, blue: 0.98), .white]

        for index in 0..<3 {
            back(.init(kind: .ribbon, color: alpine[index % 2],
                       origin: CGPoint(x: width / 2, y: height * (0.24 + Double(index) * 0.22)),
                       velocity: .zero, delay: Double(index) * 0.14, life: 2.9,
                       size: 54 * scale, sway: 24 * scale, swayRate: 3.4, phase: Double(index) * 1.2))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width / 2, y: height * 0.68),
                    velocity: .zero, delay: 0.1, life: 2.9, size: 112 * scale, trail: 0))
        for _ in 0..<count(76) {
            front(.init(kind: .flake, color: pick(alpine),
                        origin: CGPoint(x: width * range(-0.15, 0.95), y: -20 * scale),
                        velocity: CGVector(dx: width * range(0.28, 0.52), dy: height * range(0.32, 0.58)),
                        delay: range(0, 1.5), life: range(1.5, 2.4), size: range(3.5, 8.5) * scale,
                        twinkle: true, spin: range(-3, 3),
                        sway: range(8, 20) * scale, swayRate: range(2.5, 4.5), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.65, x: width * 0.35, pitch: 1.22)
        cue(.windChime, at: 0.65, intensity: 0.5, x: width * 0.58, pitch: 1.3)
        cue(.shimmer, at: 1.2, intensity: 0.45, x: width * 0.65)
    }

    // MARK: - Magic (4)

    /// `dragon_flight`: an emerald-gold dragon sweeps across on a Bezier S-curve with flame breath, forked lightning, and a deep gong.
    mutating func dragonFlight() {
        script.glyphs = ["🐉"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.02, green: 0.08, blue: 0.06)
        let jade = [Color(red: 0.18, green: 0.92, blue: 0.56), Color(red: 1, green: 0.84, blue: 0.24),
                    Color(red: 0.32, green: 1, blue: 0.78), .white]
        let strike = 0.68

        back(.init(kind: .ribbon, color: jade[0], origin: CGPoint(x: width / 2, y: height * 0.48),
                   velocity: .zero, delay: 0.05, life: 2.8, size: 70 * scale, sway: 36 * scale, swayRate: 3.4, phase: 0))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -55 * scale, y: height * 0.60),
                    velocity: .zero, delay: 0.05, life: 2.35, size: 110 * scale, trail: 0,
                    motion: .bezier(
                        control1: CGPoint(x: width * 0.34, y: height * 0.22),
                        control2: CGPoint(x: width * 0.66, y: height * 0.70),
                        target: CGPoint(x: width + 60 * scale, y: height * 0.32)
                    )))
        var pts = [CGPoint(x: width * 0.68, y: 0)]
        for step in 1...6 {
            pts.append(CGPoint(x: width * 0.55 + range(-45, 45) * scale, y: height * Double(step) / 6.0 * 0.7))
        }
        light(.init(kind: .bolt, color: jade[1], origin: .zero, velocity: .zero, delay: strike, life: 0.45,
                    size: 2.8 * scale, phase: range(0, 6.28), points: pts))
        flash(at: strike, color: jade[0], strength: 0.28, life: 0.22)
        shake(at: strike, amplitude: 12, life: 0.42, frequency: 28)
        for _ in 0..<count(14) {
            light(.init(kind: .flame, color: pick([jade[0], jade[1]]),
                        origin: CGPoint(x: width * range(0.25, 0.75), y: height * range(0.36, 0.58)),
                        velocity: CGVector(dx: range(70, 170) * scale, dy: range(-40, 20) * scale),
                        drag: 1.4, delay: strike - 0.1 + range(0, 0.6), life: range(0.6, 1.1),
                        size: range(20, 36) * scale, sway: 5 * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(58) {
            light(.init(kind: .spark, color: pick(jade),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.25, 0.72)),
                        velocity: CGVector(dx: range(40, 140) * scale, dy: range(-60, 60) * scale),
                        drag: 1.2, delay: range(0.1, 1.8), life: range(0.7, 1.4),
                        size: range(2, 4.2) * scale, trail: 0.07, twinkle: true))
        }
        cue(.swoosh, at: 0.08, intensity: 0.75, x: width * 0.25, pitch: 0.85)
        cue(.gong, at: strike, intensity: 0.9, x: width * 0.55, pitch: 0.8)
        cue(.thunder, at: strike + 0.06, intensity: 0.8, x: width * 0.6)
        cue(.fire, at: strike + 0.2, intensity: 0.65, x: width * 0.68, pitch: 1.05)
    }

    /// `prism_beam`: an incoming white light beam hits a diamond and refracts into 5 distinct spectral beams and crystal shards.
    mutating func prismBeam() {
        script.glyphs = ["💎"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let spectrum = [Color(red: 1, green: 0.26, blue: 0.42), Color(red: 1, green: 0.80, blue: 0.20),
                        Color(red: 0.22, green: 0.92, blue: 0.64), Color(red: 0.28, green: 0.76, blue: 1),
                        Color(red: 0.72, green: 0.42, blue: 1)]
        let refract = 0.38

        back(.init(kind: .beam, color: .white, origin: CGPoint(x: 0, y: center.y - 30 * scale), velocity: .zero,
                   delay: 0.04, life: 2.7, size: width * 0.58, trail: 0.16, spin: 0, phase: 0.08))
        for (index, color) in spectrum.enumerated() {
            let fanAngle = -0.42 + Double(index) * 0.21
            back(.init(kind: .beam, color: color, origin: center, velocity: .zero, delay: refract + Double(index) * 0.05,
                       life: 2.5, size: width * 0.68, trail: 0.14, spin: 0.04 * (index % 2 == 0 ? 1 : -1),
                       phase: fanAngle))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, beats: [refract, refract + 0.6]))
        light(.init(kind: .flash, color: .white, origin: center, velocity: .zero, delay: refract, life: 0.35, size: 175 * scale))
        for _ in 0..<count(20) {
            let angle = range(0, 2 * .pi), speed = range(120, 320) * scale
            light(.init(kind: .shard, color: pick(spectrum + [.white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: refract + range(0, 0.22), life: range(0.85, 1.45),
                        size: range(8, 16) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(90, 340) * scale
            front(.init(kind: .star, color: pick(spectrum + [.white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.6, delay: refract + range(0, 0.3), life: range(0.8, 1.5),
                        size: range(4, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.sparklePing, at: refract, intensity: 0.9, x: center.x, pitch: 1.4)
        cue(.ice, at: refract + 0.08, intensity: 0.7, x: center.x, pitch: 1.3)
        cue(.harp, at: refract + 0.35, intensity: 0.6, x: center.x, pitch: 1.22)
    }

    /// `spellbook`: an arcane grimoire glows at center as elliptical runes, crystal shards, and sparks spiral upward in waves.
    mutating func spellbook() {
        script.glyphs = ["📖"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.60
        script.backdropColor = Color(red: 0.05, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.54)
        let arcane = [Color(red: 0.66, green: 0.36, blue: 1), Color(red: 0.28, green: 0.86, blue: 1),
                      Color(red: 1, green: 0.84, blue: 0.36), .white]

        back(.init(kind: .glow, color: arcane[0], origin: center, velocity: .zero, delay: 0.08, life: 2.9, size: 178 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, beats: [0.35, 0.95, 1.55]))
        for index in 0..<4 {
            front(.init(kind: .ring, color: arcane[index % 3], origin: CGPoint(x: center.x, y: center.y - 10 * scale),
                        velocity: CGVector(dx: 0, dy: -65 * scale), delay: 0.2 + Double(index) * 0.32, life: 1.1,
                        size: 175 * scale, flip: 0.4))
        }
        for _ in 0..<count(16) {
            light(.init(kind: .shard, color: pick(arcane),
                        origin: CGPoint(x: center.x + range(-45, 45) * scale, y: center.y - 12 * scale),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -range(95, 220) * scale),
                        drag: 0.8, delay: range(0.2, 1.6), life: range(0.9, 1.5),
                        size: range(8, 14) * scale, spin: range(-5, 5), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(18, 36) * scale, frequency: range(2.8, 4.4))))
        }
        for _ in 0..<count(50) {
            light(.init(kind: .spark, color: pick(arcane),
                        origin: CGPoint(x: center.x + range(-55, 55) * scale, y: center.y - 10 * scale),
                        velocity: CGVector(dx: range(-24, 24) * scale, dy: -range(110, 280) * scale),
                        drag: 0.9, delay: range(0.15, 1.8), life: range(0.8, 1.5),
                        size: range(2, 4) * scale, trail: 0.07, twinkle: true, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(20, 44) * scale, frequency: range(3.0, 5.0))))
        }
        cue(.harp, at: 0.12, intensity: 0.65, x: center.x, pitch: 0.95)
        cue(.vortex, at: 0.48, intensity: 0.72, x: center.x, pitch: 1.15)
        cue(.sparklePing, at: 1.05, intensity: 0.65, x: center.x, pitch: 1.25)
    }

    /// `black_hole`: a deep-violet singularity pulls orbiting shards and starlight inward, then rebounds in a sub-bass supernova.
    mutating func blackHole() {
        script.glyphs = ["🕳️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.74
        script.backdropColor = Color(red: 0.02, green: 0.01, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let voidColors = [Color(red: 0.58, green: 0.24, blue: 1), Color(red: 0.24, green: 0.78, blue: 1),
                          Color(red: 1, green: 0.46, blue: 0.74), .white]
        let collapse = 1.05

        back(.init(kind: .glow, color: voidColors[0], origin: center, velocity: .zero, delay: 0.05, life: 2.9, size: 180 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 112 * scale, trail: 0, spin: 4.0, beats: [collapse]))
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), radius = range(100, 225) * scale
            let life = range(0.68, 1.05)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .shard, color: pick(voidColors), origin: start, velocity: .zero,
                        delay: range(0, collapse - 0.15), life: life, size: range(8, 14) * scale,
                        spin: range(-8, 8), phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius / life, angularVelocity: range(4.6, 7.2))))
        }
        for _ in 0..<count(58) {
            let angle = range(0, 2 * .pi), radius = range(110, 240) * scale
            let life = range(0.65, 1.05)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: pick(voidColors), origin: start, velocity: .zero,
                        delay: range(0, collapse - 0.1), life: life,
                        size: range(2, 3.8) * scale, trail: 0.08, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius / life, angularVelocity: range(4.2, 6.8))))
        }
        light(.init(kind: .flash, color: voidColors[1], origin: center, velocity: .zero, delay: collapse, life: 0.4, size: 215 * scale))
        front(.init(kind: .ring, color: voidColors[0], origin: center, velocity: .zero, delay: collapse, life: 0.85, size: 285 * scale))
        front(.init(kind: .ring, color: voidColors[1], origin: center, velocity: .zero, delay: collapse + 0.12, life: 0.85, size: 325 * scale))
        shake(at: collapse, amplitude: 14, life: 0.45, frequency: 30)
        cue(.vortex, at: 0.06, intensity: 0.8, x: center.x, pitch: 0.78)
        cue(.bassDrop, at: collapse, intensity: 1.0, x: center.x, pitch: 0.68)
        cue(.shimmer, at: collapse + 0.25, intensity: 0.65, x: center.x)
    }

    // MARK: - Support (4)

    /// `shield_up`: an azure protective dome arc and concentric aegis rings lock around the shield with metallic bell resonance.
    mutating func shieldUp() {
        script.glyphs = ["🛡️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let aegis = [Color(red: 0.22, green: 0.76, blue: 1), Color(red: 0.48, green: 0.92, blue: 1), .white]
        let lock = 0.36

        back(.init(kind: .glow, color: aegis[0], origin: center, velocity: .zero, delay: 0.08, life: 2.7, size: 178 * scale))
        back(.init(kind: .arc, color: aegis[1], origin: CGPoint(x: center.x, y: center.y + 18 * scale), velocity: .zero,
                   delay: lock, life: 2.3, size: 185 * scale, trail: 0.16))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 116 * scale, trail: 0, beats: [lock, lock + 0.55]))
        for index in 0..<3 {
            front(.init(kind: .ring, color: aegis[index % 2], origin: center, velocity: .zero,
                        delay: lock + Double(index) * 0.16, life: 0.85, size: (185 + Double(index) * 45) * scale))
        }
        for _ in 0..<count(14) {
            let angle = range(0, 2 * .pi), speed = range(120, 290) * scale
            light(.init(kind: .shard, color: pick(aegis), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.9, delay: lock + range(0, 0.12), life: range(0.7, 1.2),
                        size: range(8, 14) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(100, 320) * scale
            light(.init(kind: .spark, color: pick(aegis), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: lock + range(0, 0.15), life: range(0.7, 1.3),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.bell, at: lock, intensity: 0.85, x: center.x, pitch: 1.15)
        cue(.bassDrop, at: lock + 0.05, intensity: 0.72, x: center.x, pitch: 0.95)
        cue(.shimmer, at: lock + 0.35, intensity: 0.55, x: center.x)
    }

    /// `housewarming`: golden hearth glow cradles a home with wave-curling chimney smoke, blossom confetti, and warm wind chimes.
    mutating func housewarming() {
        script.glyphs = ["🏡"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.52)
        let hearth = [Color(red: 1, green: 0.80, blue: 0.36), Color(red: 1, green: 0.54, blue: 0.68),
                      Color(red: 0.42, green: 0.86, blue: 0.58), .white]

        back(.init(kind: .glow, color: hearth[0], origin: center, velocity: .zero, delay: 0.08, life: 3.1, size: 188 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.0,
                    size: 114 * scale, trail: 0, beats: [0.4, 1.2]))
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: Color.white.opacity(0.75),
                       origin: CGPoint(x: center.x + 28 * scale, y: center.y - 44 * scale),
                       velocity: CGVector(dx: range(10, 35) * scale, dy: -range(55, 115) * scale),
                       drag: 0.6, delay: range(0.15, 1.7), life: range(1.3, 2.0), size: range(24, 46) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(10, 20) * scale, frequency: range(1.8, 2.8))))
        }
        for _ in 0..<count(42) {
            confetti(at: CGPoint(x: width * range(0.15, 0.85), y: center.y + range(-40, 40) * scale),
                     velocity: CGVector(dx: range(-40, 40) * scale, dy: -range(90, 210) * scale),
                     time: range(0.2, 1.2), palette: hearth, gravity: height * 0.25, drag: 1.2)
        }
        cue(.squeeze, at: 0.15, intensity: 0.7, x: center.x)
        cue(.windChime, at: 0.5, intensity: 0.65, x: center.x, pitch: 1.05)
        cue(.harp, at: 0.95, intensity: 0.55, x: center.x, pitch: 1.02)
    }

    /// `first_place`: a gold medal springs cleanly into center with halo rays, faceted gold shards, championship fanfare, and applause.
    mutating func firstPlace() {
        script.glyphs = ["🥇"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.06, green: 0.04, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let gold = [Color(red: 1, green: 0.86, blue: 0.22), Color(red: 1, green: 0.94, blue: 0.62),
                    Color(red: 0.28, green: 0.76, blue: 1), .white]
        let land = 0.42

        back(.init(kind: .ray, color: gold[0], origin: center, velocity: .zero, delay: land, life: 2.6,
                   size: 255 * scale, trail: 12, spin: 0.3, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: -40 * scale),
                    velocity: .zero, delay: 0, life: 2.8, size: 118 * scale, trail: 0,
                    sway: 10 * scale, swayRate: 3.0, beats: [land, land + 0.5],
                    motion: .spring(target: center, stiffness: 58, damping: 8.5)))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: land, life: 0.32, size: 175 * scale))
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(130, 320) * scale
            light(.init(kind: .shard, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: land + range(0, 0.2), life: range(0.8, 1.4),
                        size: range(8, 15) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi), speed = range(100, 340) * scale
            front(.init(kind: .star, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: land + range(0, 0.25), life: range(0.8, 1.5),
                        size: range(5, 10) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        cue(.bell, at: land, intensity: 0.85, x: center.x, pitch: 1.25)
        cue(.fanfare, at: land + 0.1, intensity: 0.85, x: center.x, pitch: 1.08)
        cue(.applause, at: land + 0.58, intensity: 0.78, x: center.x)
    }

    /// `new_journey`: a golden compass locks North beneath a horizon arc with sweeping wind ribbons and forward-streaming stars.
    mutating func newJourney() {
        script.glyphs = ["🧭"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.03, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let voyage = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 0.26, green: 0.84, blue: 0.96),
                      Color(red: 0.42, green: 0.92, blue: 0.72), .white]

        back(.init(kind: .arc, color: voyage[0], origin: CGPoint(x: center.x, y: center.y + 38 * scale),
                   velocity: .zero, delay: 0.2, life: 2.7, size: 195 * scale, trail: 0.14))
        for index in 0..<3 {
            back(.init(kind: .ribbon, color: voyage[index % 2 + 1],
                       origin: CGPoint(x: width / 2, y: height * (0.28 + Double(index) * 0.18)),
                       velocity: .zero, delay: Double(index) * 0.15, life: 2.9,
                       size: 50 * scale, sway: 22 * scale, swayRate: 2.2, phase: Double(index) * 1.4))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, spin: 1.8, beats: [0.45, 1.15]))
        front(.init(kind: .ring, color: voyage[0], origin: center, velocity: .zero, delay: 0.45, life: 0.9, size: 225 * scale))
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(voyage),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.14, 0.82)),
                        velocity: CGVector(dx: range(25, 75) * scale, dy: -range(15, 55) * scale),
                        delay: range(0.1, 1.9), life: range(0.8, 1.5),
                        size: range(4, 9.5) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.08, intensity: 0.7, x: width * 0.35, pitch: 1.05)
        cue(.windChime, at: 0.48, intensity: 0.65, x: center.x, pitch: 1.12)
        cue(.harp, at: 0.95, intensity: 0.6, x: width * 0.6, pitch: 1.18)
        cue(.shimmer, at: 1.4, intensity: 0.5, x: width * 0.65)
    }
}
