import SwiftUI

/// Expanded Express Pack 3 choreographies — Nature & Seasons, Magic, and Support (12 effects).
extension EffectStage {
    // MARK: - Nature & Seasons (4)

    /// `solar_eclipse`: a glowing golden corona ring flares around a dark eclipsed sun with diamond-ring rays.
    mutating func solarEclipse() {
        script.glyphs = ["🌑"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.74
        script.backdropColor = Color(red: 0.02, green: 0.02, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let corona = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 1, green: 0.56, blue: 0.18), .white]
        let totality = 0.72

        back(.init(kind: .glow, color: corona[1], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 185 * scale))
        back(.init(kind: .ray, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 2.6,
                   size: 270 * scale, trail: 14, spin: 0.12, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 3.2,
                    size: 118 * scale, trail: 0, beats: [totality]))
        light(.init(kind: .flash, color: corona[0], origin: CGPoint(x: center.x + 42 * scale, y: center.y - 34 * scale),
                    velocity: .zero, delay: totality, life: 0.45, size: 140 * scale))
        front(.init(kind: .ring, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 1.2, size: 230 * scale))
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(corona),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.85)),
                        velocity: .zero, delay: range(0.2, 2.2), life: range(0.9, 1.5),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.1, intensity: 0.65, x: center.x)
        cue(.shimmer, at: totality, intensity: 0.7, x: center.x)
        cue(.chime, at: totality + 0.3, intensity: 0.6, x: center.x)
    }

    /// `sakura_night`: cool indigo night veil with moonlit bamboo accents and glowing lantern-lit petals drifting across.
    mutating func sakuraNight() {
        script.glyphs = ["🎋", "🌸"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.14)
        let night = [Color(red: 1, green: 0.68, blue: 0.84), Color(red: 0.46, green: 0.88, blue: 0.62),
                     Color(red: 1, green: 0.88, blue: 0.94), .white]

        back(.init(kind: .glow, color: night[0], origin: CGPoint(x: width * 0.78, y: height * 0.22),
                   velocity: .zero, delay: 0.1, life: 3.3, size: 170 * scale))
        for index in 0..<max(6, count(10)) {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: -30 * scale, y: height * range(0.12, 0.80)),
                        velocity: CGVector(dx: width * range(0.32, 0.50), dy: range(20, 75) * scale),
                        delay: range(0, 1.3), life: range(2.2, 3.0), size: range(30, 52) * scale,
                        trail: index % 4 == 0 ? 0 : 1, spin: range(-2.5, 2.5),
                        sway: range(10, 20) * scale, swayRate: range(1.8, 3.0), phase: range(0, 6.28)))
        }
        for _ in 0..<count(50) {
            confetti(at: CGPoint(x: -20 * scale, y: height * range(0.08, 0.78)),
                     velocity: CGVector(dx: width * range(0.28, 0.48), dy: range(15, 65) * scale),
                     time: range(0, 1.6), palette: night, gravity: 45 * scale, drag: 0.6)
        }
        cue(.breeze, at: 0.06, intensity: 0.5, x: width * 0.4)
        cue(.lullaby, at: 0.35, intensity: 0.55, x: width * 0.5)
        cue(.shimmer, at: 1.4, intensity: 0.45, x: width * 0.6)
    }

    /// `coral_reef`: tropical fish dart across sunlit turquoise water rays with rising streams of iridescent bubbles.
    mutating func coralReef() {
        script.glyphs = ["🐠", "🐟"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.02, green: 0.12, blue: 0.22)
        let reef = [Color(red: 0.16, green: 0.88, blue: 0.92), Color(red: 0.44, green: 0.96, blue: 0.88),
                    Color(red: 1, green: 0.60, blue: 0.32), .white]

        back(.init(kind: .ray, color: reef[0], origin: CGPoint(x: width * 0.5, y: -20 * scale),
                   velocity: .zero, delay: 0.05, life: 3.2, size: height * 0.88, trail: 8, spin: 0.04, phase: 0.6))
        for index in 0..<max(7, count(13)) {
            let fromLeft = index % 2 == 0
            let startX = fromLeft ? -40 * scale : width + 40 * scale
            let vx = (fromLeft ? 1 : -1) * width * range(0.36, 0.56)
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: startX, y: height * range(0.18, 0.80)),
                        velocity: CGVector(dx: vx, dy: range(-20, 20) * scale),
                        delay: range(0, 1.3), life: range(2.0, 2.8), size: range(36, 56) * scale,
                        trail: fromLeft ? 0 : 1, swayRate: range(2.5, 4.0), phase: range(0, 6.28), bob: range(10, 22) * scale))
        }
        for _ in 0..<count(48) {
            front(.init(kind: .bubble, color: pick(reef),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height + range(0, 60) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(95, 220) * scale),
                        delay: range(0, 1.8), life: range(1.5, 2.4), size: range(6, 16) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.06, intensity: 0.45, x: width * 0.5)
        cue(.fizz, at: 0.35, intensity: 0.55, x: width * 0.5)
        cue(.chime, at: 1.2, intensity: 0.5, x: width * 0.5)
    }

    /// `alpine_gust`: diagonal alpine snow gusts and crisp silver wind ribbons sweeping across an icy twilight.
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
                        delay: range(0, 1.5), life: range(1.5, 2.4), size: range(2.5, 6.5) * scale,
                        sway: range(8, 20) * scale, swayRate: range(2.5, 4.5), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.65, x: width * 0.35)
        cue(.shimmer, at: 0.85, intensity: 0.5, x: width * 0.65)
    }

    // MARK: - Magic (4)

    /// `dragon_flight`: an emerald-and-gold dragon weaves across screen leaving jade embers, forked lightning, and rumble.
    mutating func dragonFlight() {
        script.glyphs = ["🐉"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.02, green: 0.08, blue: 0.06)
        let jade = [Color(red: 0.18, green: 0.92, blue: 0.56), Color(red: 1, green: 0.84, blue: 0.24),
                    Color(red: 0.32, green: 1, blue: 0.78), .white]
        let strike = 0.68

        back(.init(kind: .ribbon, color: jade[0], origin: CGPoint(x: width / 2, y: height * 0.48),
                   velocity: .zero, delay: 0.05, life: 2.8, size: 70 * scale, sway: 36 * scale, swayRate: 3.4, phase: 0))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: -50 * scale, y: height * 0.54),
                    velocity: CGVector(dx: width * 0.58, dy: -height * 0.08), delay: 0.05, life: 2.4,
                    size: 108 * scale, trail: 0, swayRate: 3.8, phase: 0, bob: 48 * scale))
        var pts = [CGPoint(x: width * 0.68, y: 0)]
        for step in 1...6 {
            pts.append(CGPoint(x: width * 0.55 + range(-45, 45) * scale, y: height * Double(step) / 6.0 * 0.7))
        }
        light(.init(kind: .bolt, color: jade[1], origin: .zero, velocity: .zero, delay: strike, life: 0.45,
                    size: 2.8 * scale, phase: range(0, 6.28), points: pts))
        flash(at: strike, color: jade[0], strength: 0.28, life: 0.22)
        shake(at: strike, amplitude: 11, life: 0.4, frequency: 28)
        for _ in 0..<count(64) {
            light(.init(kind: .spark, color: pick(jade),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.25, 0.72)),
                        velocity: CGVector(dx: range(40, 140) * scale, dy: range(-60, 60) * scale),
                        drag: 1.2, delay: range(0.1, 1.8), life: range(0.7, 1.4),
                        size: range(2, 4.2) * scale, trail: 0.07, twinkle: true))
        }
        cue(.swoosh, at: 0.08, intensity: 0.75, x: width * 0.25)
        cue(.thunder, at: strike, intensity: 0.85, x: width * 0.55)
        cue(.boom, at: strike + 0.06, intensity: 0.85, x: width * 0.6)
    }

    /// `prism_beam`: a faceted diamond catches a white ray and splits it into sweeping spectral rainbow beams and glints.
    mutating func prismBeam() {
        script.glyphs = ["💎"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let spectrum = [Color(red: 1, green: 0.26, blue: 0.42), Color(red: 1, green: 0.80, blue: 0.20),
                        Color(red: 0.22, green: 0.92, blue: 0.64), Color(red: 0.28, green: 0.76, blue: 1),
                        Color(red: 0.72, green: 0.42, blue: 1)]
        let refract = 0.38

        for (index, color) in spectrum.enumerated() {
            back(.init(kind: .ray, color: color, origin: center, velocity: .zero, delay: refract + Double(index) * 0.06,
                       life: 2.5, size: height * 0.72, trail: 3, spin: 0.22 * (index % 2 == 0 ? 1 : -1),
                       phase: Double(index) * 0.65))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, beats: [refract, refract + 0.6]))
        light(.init(kind: .flash, color: .white, origin: center, velocity: .zero, delay: refract, life: 0.35, size: 170 * scale))
        for _ in 0..<count(52) {
            let angle = range(0, 2 * .pi), speed = range(90, 340) * scale
            front(.init(kind: .star, color: pick(spectrum + [.white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.6, delay: refract + range(0, 0.3), life: range(0.8, 1.5),
                        size: range(4, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.clink, at: refract, intensity: 0.9, x: center.x)
        cue(.shimmer, at: refract + 0.15, intensity: 0.65, x: center.x)
        cue(.chime, at: refract + 0.55, intensity: 0.6, x: center.x)
    }

    /// `spellbook`: an arcane grimoire glows at center as violet rings, electric sparks, and stars spiral upward.
    mutating func spellbook() {
        script.glyphs = ["📖"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.60
        script.backdropColor = Color(red: 0.05, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.54)
        let arcane = [Color(red: 0.66, green: 0.36, blue: 1), Color(red: 0.28, green: 0.86, blue: 1),
                      Color(red: 1, green: 0.84, blue: 0.36), .white]

        back(.init(kind: .glow, color: arcane[0], origin: center, velocity: .zero, delay: 0.08, life: 2.9, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, beats: [0.35, 0.95, 1.55]))
        for index in 0..<4 {
            front(.init(kind: .ring, color: arcane[index % 3], origin: CGPoint(x: center.x, y: center.y - 10 * scale),
                        velocity: CGVector(dx: 0, dy: -65 * scale), delay: 0.2 + Double(index) * 0.32, life: 1.1,
                        size: 170 * scale, flip: 0.4))
        }
        for _ in 0..<count(58) {
            light(.init(kind: .spark, color: pick(arcane),
                        origin: CGPoint(x: center.x + range(-55, 55) * scale, y: center.y - 10 * scale),
                        velocity: CGVector(dx: range(-30, 30) * scale, dy: -range(110, 280) * scale),
                        drag: 0.9, delay: range(0.15, 1.8), life: range(0.8, 1.5),
                        size: range(2, 4) * scale, trail: 0.07, twinkle: true,
                        sway: range(18, 42) * scale, swayRate: range(3, 5), phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.12, intensity: 0.7, x: center.x)
        cue(.zap, at: 0.55, intensity: 0.75, x: center.x)
        cue(.shimmer, at: 1.0, intensity: 0.65, x: center.x)
    }

    /// `black_hole`: a deep-violet event horizon pulls surrounding starlight inward, then rebounds in a supernova ring.
    mutating func blackHole() {
        script.glyphs = ["🕳️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.74
        script.backdropColor = Color(red: 0.02, green: 0.01, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let voidColors = [Color(red: 0.58, green: 0.24, blue: 1), Color(red: 0.24, green: 0.78, blue: 1),
                          Color(red: 1, green: 0.46, blue: 0.74), .white]
        let collapse = 1.05

        back(.init(kind: .glow, color: voidColors[0], origin: center, velocity: .zero, delay: 0.05, life: 2.9, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 112 * scale, trail: 0, spin: 3.6, beats: [collapse]))
        for _ in 0..<count(64) {
            let angle = range(0, 2 * .pi), radius = range(110, 240) * scale
            let life = range(0.65, 1.05)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: pick(voidColors), origin: start, velocity: .zero,
                        delay: range(0, collapse - 0.1), life: life,
                        size: range(2, 3.8) * scale, trail: 0.08, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius / life, angularVelocity: range(4.2, 6.8))))
        }
        light(.init(kind: .flash, color: voidColors[1], origin: center, velocity: .zero, delay: collapse, life: 0.4, size: 210 * scale))
        front(.init(kind: .ring, color: voidColors[0], origin: center, velocity: .zero, delay: collapse, life: 0.85, size: 280 * scale))
        front(.init(kind: .ring, color: voidColors[1], origin: center, velocity: .zero, delay: collapse + 0.12, life: 0.85, size: 320 * scale))
        shake(at: collapse, amplitude: 13, life: 0.42, frequency: 30)
        cue(.swoosh, at: 0.08, intensity: 0.75, x: center.x)
        cue(.boom, at: collapse, intensity: 0.95, x: center.x)
        cue(.shimmer, at: collapse + 0.25, intensity: 0.65, x: center.x)
    }

    // MARK: - Support (4)

    /// `shield_up`: a luminous azure energy shield blooms at center with protective shockwave rings and a crisp chime.
    mutating func shieldUp() {
        script.glyphs = ["🛡️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let aegis = [Color(red: 0.22, green: 0.76, blue: 1), Color(red: 0.48, green: 0.92, blue: 1), .white]
        let lock = 0.36

        back(.init(kind: .glow, color: aegis[0], origin: center, velocity: .zero, delay: 0.08, life: 2.7, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.6,
                    size: 116 * scale, trail: 0, beats: [lock, lock + 0.55]))
        for index in 0..<3 {
            front(.init(kind: .ring, color: aegis[index % 2], origin: center, velocity: .zero,
                        delay: lock + Double(index) * 0.16, life: 0.85, size: (185 + Double(index) * 45) * scale))
        }
        for _ in 0..<count(48) {
            let angle = range(0, 2 * .pi), speed = range(100, 320) * scale
            light(.init(kind: .spark, color: pick(aegis), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: lock + range(0, 0.15), life: range(0.7, 1.3),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.clink, at: lock, intensity: 0.85, x: center.x)
        cue(.boom, at: lock + 0.06, intensity: 0.7, x: center.x)
        cue(.shimmer, at: lock + 0.35, intensity: 0.55, x: center.x)
    }

    /// `housewarming`: cozy golden hearth glow, curling chimney smoke, and celebratory blossoms rising around a home.
    mutating func housewarming() {
        script.glyphs = ["🏡"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.52)
        let hearth = [Color(red: 1, green: 0.80, blue: 0.36), Color(red: 1, green: 0.54, blue: 0.68),
                      Color(red: 0.42, green: 0.86, blue: 0.58), .white]

        back(.init(kind: .glow, color: hearth[0], origin: center, velocity: .zero, delay: 0.08, life: 3.1, size: 185 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 3.0,
                    size: 114 * scale, trail: 0, beats: [0.4, 1.2]))
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: Color.white.opacity(0.75),
                       origin: CGPoint(x: center.x + 28 * scale, y: center.y - 44 * scale),
                       velocity: CGVector(dx: range(10, 35) * scale, dy: -range(55, 115) * scale),
                       drag: 0.6, delay: range(0.15, 1.7), life: range(1.3, 2.0), size: range(24, 46) * scale,
                       sway: range(8, 18) * scale, swayRate: 2.0, phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            confetti(at: CGPoint(x: width * range(0.15, 0.85), y: center.y + range(-40, 40) * scale),
                     velocity: CGVector(dx: range(-40, 40) * scale, dy: -range(90, 210) * scale),
                     time: range(0.2, 1.2), palette: hearth, gravity: height * 0.25, drag: 1.2)
        }
        cue(.squeeze, at: 0.15, intensity: 0.7, x: center.x)
        cue(.chime, at: 0.55, intensity: 0.65, x: center.x)
        cue(.shimmer, at: 1.1, intensity: 0.5, x: center.x)
    }

    /// `first_place`: a gold medal swings down from top with gleaming halo rays, sparkles, and standing-ovation applause.
    mutating func firstPlace() {
        script.glyphs = ["🥇"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.06, green: 0.04, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let gold = [Color(red: 1, green: 0.86, blue: 0.22), Color(red: 1, green: 0.94, blue: 0.62),
                    Color(red: 0.28, green: 0.76, blue: 1), .white]
        let land = 0.42

        back(.init(kind: .ray, color: gold[0], origin: center, velocity: .zero, delay: land, life: 2.6,
                   size: 250 * scale, trail: 12, spin: 0.3, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: -40 * scale),
                    velocity: CGVector(dx: 0, dy: (center.y + 40 * scale) * 4.5), drag: 4.5, delay: 0, life: 2.8,
                    size: 118 * scale, trail: 0, sway: 10 * scale, swayRate: 3.0, beats: [land, land + 0.5]))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: land, life: 0.32, size: 170 * scale))
        for _ in 0..<count(54) {
            let angle = range(0, 2 * .pi), speed = range(100, 340) * scale
            front(.init(kind: .star, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: land + range(0, 0.25), life: range(0.8, 1.5),
                        size: range(5, 10) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        cue(.clink, at: land, intensity: 0.85, x: center.x)
        cue(.fanfare, at: land + 0.1, intensity: 0.85, x: center.x)
        cue(.clap, at: land + 0.65, intensity: 0.75, x: center.x)
    }

    /// `new_journey`: a golden compass spins and locks North with sweeping wind ribbons and sparkling trail stars.
    mutating func newJourney() {
        script.glyphs = ["🧭"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.03, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let voyage = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 0.26, green: 0.84, blue: 0.96),
                      Color(red: 0.42, green: 0.92, blue: 0.72), .white]

        for index in 0..<3 {
            back(.init(kind: .ribbon, color: voyage[index % 2 + 1],
                       origin: CGPoint(x: width / 2, y: height * (0.28 + Double(index) * 0.18)),
                       velocity: .zero, delay: Double(index) * 0.15, life: 2.9,
                       size: 50 * scale, sway: 22 * scale, swayRate: 2.2, phase: Double(index) * 1.4))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 112 * scale, trail: 0, spin: 1.8, beats: [0.45, 1.15]))
        front(.init(kind: .ring, color: voyage[0], origin: center, velocity: .zero, delay: 0.45, life: 0.9, size: 220 * scale))
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(voyage),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.14, 0.82)),
                        velocity: CGVector(dx: range(25, 75) * scale, dy: -range(15, 55) * scale),
                        delay: range(0.1, 1.9), life: range(0.8, 1.5),
                        size: range(4, 9.5) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.08, intensity: 0.7, x: width * 0.35)
        cue(.chime, at: 0.55, intensity: 0.7, x: center.x)
        cue(.shimmer, at: 1.15, intensity: 0.55, x: width * 0.65)
    }
}
