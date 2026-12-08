import SwiftUI

/// Expanded Express Pack 3 choreographies — Nature & Seasons, Magic, and Support (12 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Nature & Seasons (4)

    /// `solar_eclipse`: cinematic totality — blazing golden sun orb at center -> dark lunar disc physically glides
    /// smoothly across the sun into totality at `t=0.78` as dynamic backdrop darkens -> dazzling diamond-ring flare,
    /// blazing corona rays, deep cosmic vortex + gong + crystal choir, and awe-inspiring totality swell -> thud!
    mutating func solarEclipse() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.8
        script.backdropColor = Color(red: 0.02, green: 0.02, blue: 0.08)
        script.backdropDelay = 0.22
        script.backdropFadeIn = 0.56
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let corona = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 1, green: 0.56, blue: 0.18), .white]
        let totality = 0.78
        vignette(at: totality - 0.18, color: corona[1], strength: 0.28, life: 2.8)

        back(.init(kind: .glow, color: corona[1], origin: center, velocity: .zero, delay: 0.05, life: 3.4, size: 210 * scale))
        back(.init(kind: .arc, color: corona[0], origin: CGPoint(x: center.x, y: center.y + 8 * scale), velocity: .zero,
                   delay: totality - 0.06, life: 2.7, size: 165 * scale, trail: 0.16))
        back(.init(kind: .ray, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 2.7,
                   size: 295 * scale, trail: 14, spin: 0.12, phase: range(0, 6.28)))
        // Blazing sun orb (.orb trail: 6) at center!
        front(.init(kind: .orb, color: corona[0], origin: center, velocity: .zero, delay: 0.04, life: 3.35, size: 52 * scale, trail: 6))
        // Dark lunar occulting disc (.orb trail: 3) gliding smoothly from upper-left straight into totality!
        front(.init(kind: .orb, color: corona[0], origin: CGPoint(x: center.x - 108 * scale, y: center.y - 34 * scale),
                    velocity: .zero, delay: 0.04, life: 3.35, size: 51 * scale, trail: 3, beats: [totality],
                    motion: .spring(target: center, stiffness: 4.0, damping: 3.2)))
        // Dazzling off-center diamond-ring flare right at totality!
        flash(at: totality, color: corona[0], strength: 0.36, life: 0.28)
        light(.init(kind: .flash, color: .white, origin: CGPoint(x: center.x + 42 * scale, y: center.y - 32 * scale),
                    velocity: .zero, delay: totality, life: 0.52, size: 165 * scale))
        light(.init(kind: .star, color: .white, origin: CGPoint(x: center.x + 42 * scale, y: center.y - 32 * scale),
                    velocity: .zero, delay: totality, life: 0.9, size: 38 * scale, spin: 0.5))
        light(.init(kind: .ring, color: corona[0], origin: center, velocity: .zero, delay: totality, life: 1.25, size: 245 * scale))
        for _ in 0..<count(52) {
            light(.init(kind: .star, color: pick(corona),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.85)),
                        velocity: .zero, delay: totality - 0.15 + range(0, 1.9), life: range(0.9, 1.5),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.vortex, at: 0.08, intensity: 0.65, x: center.x, pitch: 0.7)
        cue(.gong, at: totality, intensity: 0.9, x: center.x, pitch: 0.82)
        cue(.crystalChoir, at: totality + 0.25, intensity: 0.56, x: center.x, pitch: 1.05)
        haptic(.swell, at: 0.12, intensity: 0.56, sharpness: 0.2, duration: totality - 0.14)
        haptic(.thud, at: totality, intensity: 0.86, sharpness: 0.45, duration: 0.28)
    }

    /// `sakura_night`: nocturnal Kyoto serenity (distinct from `cherry_blossom` — NO paper confetti, NO tumbling bamboo!)
    /// — moonlit indigo sky, glowing paper-lantern bokeh, purely drawn moonlit pink & silver petals, Hirajoshi nocturnal
    /// celesta motif, and delicate night-breeze flutter haptics.
    mutating func sakuraNight() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.66
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.14)
        let night = [Color(red: 1, green: 0.68, blue: 0.84), Color(red: 1, green: 0.86, blue: 0.60),
                     Color(red: 1, green: 0.88, blue: 0.94), .white]
        vignette(at: 0.1, color: night[0], strength: 0.22, life: 3.5)

        // Luminous moon orb in upper-right Kyoto night sky!
        back(.init(kind: .orb, color: night[1], origin: CGPoint(x: width * 0.78, y: height * 0.20),
                   velocity: .zero, delay: 0.05, life: 3.5, size: 36 * scale, trail: 0))
        back(.init(kind: .glow, color: night[0], origin: CGPoint(x: width * 0.78, y: height * 0.20),
                   velocity: .zero, delay: 0.1, life: 3.5, size: 190 * scale))
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick([night[0], night[1], night[2]]),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.16, 0.88)),
                       velocity: CGVector(dx: range(6, 18) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.05, 1.1), life: range(2.3, 3.2), size: range(15, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Purely drawn moonlit sakura petals drifting gracefully across the night!
        for _ in 0..<count(78) {
            petal(at: CGPoint(x: -20 * scale, y: height * range(0.06, 0.82)),
                  velocity: CGVector(dx: width * range(0.28, 0.48), dy: range(15, 65) * scale),
                  time: range(0, 1.65), palette: [night[0], night[2], .white], gravity: 42 * scale, drag: 0.65)
        }
        for _ in 0..<count(28) {
            light(.init(kind: .spark, color: pick(night),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.1, 0.85)),
                        velocity: CGVector(dx: range(12, 32) * scale, dy: -range(8, 22) * scale),
                        delay: range(0.1, 2.2), life: range(1.0, 1.8), size: range(1.4, 2.6) * scale, twinkle: true))
        }
        cue(.breeze, at: 0.06, intensity: 0.42, x: width * 0.4, pitch: 0.88)
        cue(.padSwell, at: 0.18, intensity: 0.38, x: width / 2, pitch: 0.749)
        // Nocturnal Kyoto Hirajoshi celesta motif (D5-Eb5-G5-A5-Bb5-D6)!
        motif([(0.28, 1.335, 0.42), (0.64, 1.414, 0.44), (1.02, 1.782, 0.48),
               (1.42, 2.0, 0.50), (1.84, 2.119, 0.48), (2.28, 2.670, 0.46)])
        haptic(.flutter, at: 0.22, intensity: 0.18, sharpness: 0.55, duration: 0.4)
        haptic(.pulse, at: 1.42, intensity: 0.18, sharpness: 0.16, duration: 0.48)
    }

    /// `coral_reef`: sunlit turquoise reef — ALL fish face FORWARD (`flip: -1` for left-to-right schools!), underwater
    /// caustic sunbeams, coral bokeh, rising bubbles, aquatic marimba/harp motif, and gentle ocean-current haptics!
    mutating func coralReef() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🐠", "🐟"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.52
        script.backdropColor = Color(red: 0.02, green: 0.12, blue: 0.22)
        let reef = [Color(red: 0.16, green: 0.88, blue: 0.92), Color(red: 0.44, green: 0.96, blue: 0.88),
                    Color(red: 1, green: 0.60, blue: 0.32), .white]
        vignette(at: 0.1, color: reef[0], strength: 0.24, life: 3.3)

        back(.init(kind: .beam, color: reef[0], origin: CGPoint(x: width * 0.35, y: -15 * scale),
                   velocity: .zero, delay: 0.05, life: 3.3, size: height * 0.94, trail: 0.32, spin: 0.04, phase: 1.48))
        back(.init(kind: .beam, color: reef[1], origin: CGPoint(x: width * 0.68, y: -15 * scale),
                   velocity: .zero, delay: 0.12, life: 3.2, size: height * 0.94, trail: 0.28, spin: -0.04, phase: 1.66))
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(reef),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.1, 1.0), life: range(2.2, 3.0), size: range(15, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for index in 0..<max(8, count(14)) {
            let fromLeft = index % 2 == 0
            let startX = fromLeft ? -40 * scale : width + 40 * scale
            let vx = (fromLeft ? 1 : -1) * width * range(0.36, 0.56)
            // 🐠/🐟 face left natively, so mirror horizontally (flip: -1) when swimming left-to-right!
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: startX, y: height * range(0.18, 0.80)),
                        velocity: CGVector(dx: vx, dy: range(-16, 16) * scale),
                        delay: range(0, 1.3), life: range(2.0, 2.8), size: range(36, 56) * scale,
                        trail: fromLeft ? 0 : 1, flip: fromLeft ? -1 : 0, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(2.5, 4.0))))
        }
        for _ in 0..<count(52) {
            front(.init(kind: .bubble, color: pick(reef),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height + range(0, 60) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(95, 220) * scale),
                        delay: range(0, 1.8), life: range(1.5, 2.4), size: range(6, 16) * scale,
                        sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.splash, at: 0.06, intensity: 0.45, x: width / 2, pitch: 0.92)
        cue(.fizz, at: 0.34, intensity: 0.48, x: width / 2, pitch: 1.04)
        // Bright aquatic reef marimba-harp motif (C5-E5-G5-B5-D6-G5)!
        motif([(0.44, 1.189, 0.44), (0.72, 1.498, 0.46), (1.0, 1.782, 0.48),
               (1.30, 2.245, 0.50), (1.64, 2.670, 0.48), (2.0, 1.782, 0.44)])
        haptic(.pulse, at: 0.25, intensity: 0.22, sharpness: 0.16, duration: 0.48)
        haptic(.pulse, at: 1.35, intensity: 0.2, sharpness: 0.16, duration: 0.48)
    }

    /// `alpine_gust`: purely drawn dramatic mountain blizzard (no flat `🏔️` emoji!) — sweeping icy calligraphic wind
    /// stroke gusts, 3 diagonal layers of swirling 6-arm snow crystals, arctic vignette, howling breeze + high ice, and wind-swell haptics!
    mutating func alpineGust() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.05, green: 0.10, blue: 0.20)
        let alpine = [Color(red: 0.78, green: 0.92, blue: 1), Color(red: 0.56, green: 0.80, blue: 0.98), .white]
        vignette(at: 0.08, color: alpine[1], strength: 0.38, life: 3.1)

        for index in 0..<3 {
            back(.init(kind: .ribbon, color: alpine[index % 2],
                       origin: CGPoint(x: width / 2, y: height * (0.24 + Double(index) * 0.22)),
                       velocity: .zero, delay: Double(index) * 0.14, life: 3.0,
                       size: 56 * scale, sway: 24 * scale, swayRate: 3.4, phase: Double(index) * 1.2))
        }
        // Sweeping icy diagonal calligraphic blizzard wind strokes!
        for idx in 0..<3 {
            var pts: [CGPoint] = []
            let baseY = height * (0.22 + Double(idx) * 0.26)
            for step in 0...14 {
                let u = Double(step) / 14.0
                pts.append(CGPoint(x: -25 + (width + 50) * u,
                                   y: baseY + u * height * 0.18 + sin(u * 7.0 + Double(idx)) * 22 * scale))
            }
            stroke(points: pts, color: .white, delay: 0.06 + Double(idx) * 0.38, life: 1.3,
                   width: 3.2 * scale, segment: 0.36, twinkle: true, additive: true)
        }
        for _ in 0..<count(92) {
            front(.init(kind: .flake, color: pick(alpine),
                        origin: CGPoint(x: width * range(-0.15, 0.95), y: -20 * scale),
                        velocity: CGVector(dx: width * range(0.32, 0.62), dy: height * range(0.32, 0.58)),
                        delay: range(0, 1.5), life: range(1.5, 2.4), size: range(3.5, 9.0) * scale,
                        twinkle: true, spin: range(-3, 3),
                        sway: range(8, 20) * scale, swayRate: range(2.5, 4.5), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.78, x: width * 0.28, pitch: 1.24)
        cue(.ice, at: 0.46, intensity: 0.62, x: width * 0.55, pitch: 1.35)
        cue(.breeze, at: 1.05, intensity: 0.64, x: width * 0.78, pitch: 1.34)
        cue(.windChime, at: 1.35, intensity: 0.44, x: width * 0.62, pitch: 1.36)
        haptic(.swell, at: 0.06, intensity: 0.46, sharpness: 0.35, duration: 0.72)
        haptic(.swell, at: 1.02, intensity: 0.38, sharpness: 0.42, duration: 0.62)
    }

    // MARK: - Magic (4)

    /// `dragon_flight`: mythic emerald dragon facing FORWARD (`flip: -1`!) sweeps along an S-curve trailing a glowing
    /// jade energy stroke ribbon, breathing additive flames with golden lightning, mythic `roar`, gong, 13pt shake & epic haptics!
    mutating func dragonFlight() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🐉"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.02, green: 0.08, blue: 0.06)
        let jade = [Color(red: 0.18, green: 0.92, blue: 0.56), Color(red: 1, green: 0.84, blue: 0.24),
                    Color(red: 0.32, green: 1, blue: 0.78), .white]
        let strike = 0.68
        vignette(at: 0.08, color: jade[0], strength: 0.3, life: 3.0)

        let start = CGPoint(x: -55 * scale, y: height * 0.60)
        let c1 = CGPoint(x: width * 0.34, y: height * 0.22)
        let c2 = CGPoint(x: width * 0.66, y: height * 0.70)
        let end = CGPoint(x: width + 60 * scale, y: height * 0.32)

        // Undulating glowing jade energy ribbon tracing the dragon's exact flight curve!
        var dragonPts: [CGPoint] = []
        for step in 0...22 {
            let t = Double(step) / 22.0
            let mt = 1 - t
            let x = mt * mt * mt * start.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * end.x
            let y = mt * mt * mt * start.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * end.y
            dragonPts.append(CGPoint(x: x, y: y))
        }
        stroke(points: dragonPts, color: jade[0], delay: 0.05, life: 2.45, width: 7.5 * scale, segment: 0.44, twinkle: true, additive: true)

        back(.init(kind: .ribbon, color: jade[0], origin: CGPoint(x: width / 2, y: height * 0.48),
                   velocity: .zero, delay: 0.05, life: 2.85, size: 70 * scale, sway: 36 * scale, swayRate: 3.4, phase: 0))
        // 🐉 faces left natively, so mirror horizontally (flip: -1) to fly forward left-to-right!
        front(.init(kind: .glyph, color: .white, origin: start, velocity: .zero, delay: 0.05, life: 2.35,
                    size: 112 * scale, trail: 0, flip: -1,
                    motion: .bezier(control1: c1, control2: c2, target: end)))

        var pts = [CGPoint(x: width * 0.68, y: 0)]
        for step in 1...6 {
            pts.append(CGPoint(x: width * 0.55 + range(-45, 45) * scale, y: height * Double(step) / 6.0 * 0.7))
        }
        light(.init(kind: .bolt, color: jade[1], origin: .zero, velocity: .zero, delay: strike, life: 0.45,
                    size: 2.8 * scale, phase: range(0, 6.28), points: pts))
        flash(at: strike, color: jade[0], strength: 0.34, life: 0.24)
        shake(at: strike, amplitude: 13, life: 0.44, frequency: 28)
        for _ in 0..<count(16) {
            light(.init(kind: .flame, color: pick([jade[0], jade[1]]),
                        origin: CGPoint(x: width * range(0.25, 0.75), y: height * range(0.36, 0.58)),
                        velocity: CGVector(dx: range(70, 170) * scale, dy: range(-40, 20) * scale),
                        drag: 1.4, delay: strike - 0.1 + range(0, 0.6), life: range(0.6, 1.1),
                        size: range(15, 26) * scale, sway: 5 * scale, swayRate: 5, phase: range(0, 6.28)))
        }
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick(jade),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.25, 0.72)),
                        velocity: CGVector(dx: range(40, 140) * scale, dy: range(-60, 60) * scale),
                        drag: 1.2, delay: range(0.1, 1.8), life: range(0.7, 1.4),
                        size: range(2, 4.2) * scale, trail: 0.07, twinkle: true))
        }
        cue(.swoosh, at: 0.08, intensity: 0.78, x: width * 0.22, pitch: 0.84)
        cue(.roar, at: strike - 0.06, intensity: 0.94, x: width * 0.55, pitch: 0.88)
        cue(.gong, at: strike, intensity: 0.9, x: width * 0.55, pitch: 0.78)
        cue(.thunder, at: strike + 0.08, intensity: 0.8, x: width * 0.62, pitch: 0.95)
        haptic(.swell, at: 0.1, intensity: 0.54, sharpness: 0.35, duration: strike - 0.12)
        haptic(.thud, at: strike, intensity: 0.96, sharpness: 0.52, duration: 0.28)
    }

    /// `prism_beam`: optical masterpiece — pure white laser strikes a gleaming diamond & translucent hexagonal prism
    /// core, refracting into 6 sweeping spectral beams + calligraphic light rays, ascending prism scale + crystal choir, and crisp haptics!
    mutating func prismBeam() {
        script.acousticSpace = .cathedral
        script.glyphs = ["💎"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.6
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let spectrum = [Color(red: 1, green: 0.26, blue: 0.42), Color(red: 1, green: 0.62, blue: 0.18),
                        Color(red: 1, green: 0.86, blue: 0.22), Color(red: 0.22, green: 0.92, blue: 0.64),
                        Color(red: 0.28, green: 0.76, blue: 1), Color(red: 0.72, green: 0.42, blue: 1)]
        let refract = 0.38

        // Incoming pure white laser stroke + beam!
        stroke(points: [CGPoint(x: -10, y: center.y - 30 * scale), center],
               color: .white, delay: 0.02, life: 2.6, width: 4.5 * scale, segment: 0, twinkle: true, additive: true)
        back(.init(kind: .beam, color: .white, origin: CGPoint(x: 0, y: center.y - 30 * scale), velocity: .zero,
                   delay: 0.04, life: 2.7, size: width * 0.58, trail: 0.16, spin: 0, phase: 0.08))
        for (index, color) in spectrum.enumerated() {
            let fanAngle = -0.50 + Double(index) * 0.20
            back(.init(kind: .beam, color: color, origin: center, velocity: .zero, delay: refract + Double(index) * 0.045,
                       life: 2.55, size: width * 0.72, trail: 0.12, spin: 0.04 * (index % 2 == 0 ? 1 : -1),
                       phase: fanAngle))
            let endPt = CGPoint(x: center.x + cos(fanAngle) * width * 0.68, y: center.y + sin(fanAngle) * width * 0.68)
            stroke(points: [center, endPt], color: color, delay: refract + Double(index) * 0.045,
                   life: 2.35, width: 3.2 * scale, segment: 0, twinkle: true, additive: true)
        }
        // Faceted hexagonal crystal core around the diamond!
        light(.init(kind: .hex, color: .white, origin: center, velocity: .zero, delay: 0.06, life: 2.8,
                    size: 56 * scale, spin: 0.55))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.85,
                    size: 108 * scale, trail: 0, beats: [refract, refract + 0.6]))
        flash(at: refract, color: .white, strength: 0.34, life: 0.22)
        light(.init(kind: .flash, color: .white, origin: center, velocity: .zero, delay: refract, life: 0.38, size: 185 * scale))
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), speed = range(120, 320) * scale
            light(.init(kind: .shard, color: pick(spectrum + [.white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: refract + range(0, 0.22), life: range(0.85, 1.45),
                        size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(90, 340) * scale
            light(.init(kind: .star, color: pick(spectrum + [.white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.6, delay: refract + range(0, 0.3), life: range(0.8, 1.5),
                        size: range(4, 10) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.sparklePing, at: refract, intensity: 0.9, x: center.x, pitch: 1.44)
        cue(.ice, at: refract + 0.06, intensity: 0.68, x: center.x, pitch: 1.35)
        cue(.crystalChoir, at: refract + 0.16, intensity: 0.56, x: center.x, pitch: 1.24)
        motif([(refract + 0.1, 1.189, 0.44), (refract + 0.2, 1.335, 0.46), (refract + 0.3, 1.498, 0.48),
               (refract + 0.4, 1.782, 0.52), (refract + 0.52, 2.378, 0.56)], x: center.x)
        haptic(.tap, at: refract, intensity: 0.72, sharpness: 0.98, duration: 0.04)
        haptic(.flutter, at: refract + 0.16, intensity: 0.28, sharpness: 0.92, duration: 0.38)
    }

    /// `spellbook`: arcane enchantment — grimoire opens with papery page-flip `flutter`, releasing orbiting violet
    /// hexagonal arcane rune circles (`.hex`), glowing golden calligraphic spell-sigil arcs, harmonic-minor spell motif & haptics!
    mutating func spellbook() {
        script.acousticSpace = .cathedral
        script.glyphs = ["📖"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.05, green: 0.02, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.56)
        let arcane = [Color(red: 0.66, green: 0.36, blue: 1), Color(red: 0.28, green: 0.86, blue: 1),
                      Color(red: 1, green: 0.84, blue: 0.36), .white]
        vignette(at: 0.1, color: arcane[0], strength: 0.3, life: 3.1)

        back(.init(kind: .glow, color: arcane[0], origin: center, velocity: .zero, delay: 0.08, life: 3.0, size: 195 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.9,
                    size: 112 * scale, trail: 0, beats: [0.35, 0.95, 1.55]))
        // Orbiting violet & cyan hexagonal arcane rune sigils!
        for idx in 0..<count(10) {
            let a = Double(idx) / 10.0 * 2 * .pi
            light(.init(kind: .hex, color: arcane[idx % 3], origin: CGPoint(x: center.x, y: center.y - 34 * scale),
                        velocity: CGVector(dx: 0, dy: -36 * scale), delay: 0.22 + Double(idx) * 0.08,
                        life: range(1.5, 2.2), size: range(10, 16) * scale, spin: idx % 2 == 0 ? 1.5 : -1.5, phase: a,
                        motion: .orbital(center: CGPoint(x: center.x, y: center.y - 52 * scale),
                                         startRadius: range(65, 128) * scale, radialVelocity: 8 * scale, angularVelocity: 1.6)))
        }
        // Glowing golden calligraphic spell-sigil spiral rising out of the open pages!
        var sigilPts: [CGPoint] = []
        for step in 0...20 {
            let u = Double(step) / 20.0
            let a = u * 3.5 * .pi
            sigilPts.append(CGPoint(x: center.x + cos(a) * (24 + u * 64) * scale,
                                    y: center.y - 20 * scale - u * height * 0.34))
        }
        stroke(points: sigilPts, color: arcane[2], delay: 0.25, life: 2.1, width: 3.4 * scale, segment: 0.44, twinkle: true, additive: true)

        for index in 0..<4 {
            light(.init(kind: .ring, color: arcane[index % 3], origin: CGPoint(x: center.x, y: center.y - 10 * scale),
                        velocity: CGVector(dx: 0, dy: -65 * scale), delay: 0.2 + Double(index) * 0.32, life: 1.1,
                        size: 175 * scale, flip: 0.4))
        }
        for _ in 0..<count(16) {
            light(.init(kind: .shard, color: pick(arcane),
                        origin: CGPoint(x: center.x + range(-45, 45) * scale, y: center.y - 12 * scale),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -range(95, 220) * scale),
                        drag: 0.8, delay: range(0.2, 1.6), life: range(0.9, 1.5),
                        size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28),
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
        cue(.flutter, at: 0.08, intensity: 0.62, x: center.x, pitch: 0.95)
        cue(.vortex, at: 0.42, intensity: 0.68, x: center.x, pitch: 1.18)
        // Mysterious harmonic-minor arcane spell phrase (A4-C5-E5-F5-G#5-A5)!
        motif([(0.30, 1.0, 0.44), (0.56, 1.189, 0.46), (0.82, 1.498, 0.50),
               (1.08, 1.587, 0.52), (1.36, 1.888, 0.54), (1.66, 2.0, 0.58)], x: center.x)
        haptic(.flutter, at: 0.08, intensity: 0.3, sharpness: 0.72, duration: 0.24)
        haptic(.swell, at: 0.42, intensity: 0.44, sharpness: 0.45, duration: 0.65)
        haptic(.tap, at: 1.66, intensity: 0.45, sharpness: 0.88, duration: 0.04)
    }

    /// `black_hole`: cosmic gravity beast (distinct from `portal`, no cartoon manhole!) — handcrafted pitch-black event
    /// horizon `.orb` (`trail: 2`) with blazing relativistic photon ring, 70 inward-spiraling stars, rising vortex & haptic
    /// swell -> brief singularity breath -> colossal sub-bass supernova, 15pt shake, twin shockwave rings & seismic thud!
    mutating func blackHole() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.82
        script.backdropColor = Color(red: 0.02, green: 0.01, blue: 0.08)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let voidColors = [Color(red: 0.58, green: 0.24, blue: 1), Color(red: 0.24, green: 0.78, blue: 1),
                          Color(red: 1, green: 0.46, blue: 0.74), .white]
        let collapse = 1.08
        vignette(at: 0.05, color: voidColors[0], strength: 0.42, life: 3.1)

        back(.init(kind: .glow, color: voidColors[0], origin: center, velocity: .zero, delay: 0.05, life: 3.0, size: 205 * scale))
        // Handcrafted pitch-black event horizon orb (.orb trail: 2) with blazing relativistic photon ring!
        front(.init(kind: .orb, color: voidColors[0], origin: center, velocity: .zero, delay: 0.04, life: 2.75,
                    size: 54 * scale, trail: 2, spin: 3.2, beats: [collapse]))
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), radius = range(100, 225) * scale, life = range(0.68, 1.02)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .shard, color: pick(voidColors), origin: start, velocity: .zero,
                        delay: range(0, collapse - 0.18), life: life, size: range(6, 11) * scale,
                        spin: range(-8, 8), phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius / life, angularVelocity: range(4.6, 7.2))))
        }
        for _ in 0..<count(68) {
            let angle = range(0, 2 * .pi), radius = range(110, 240) * scale, life = range(0.65, 1.02)
            let start = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            light(.init(kind: .spark, color: pick(voidColors), origin: start, velocity: .zero,
                        delay: range(0, collapse - 0.14), life: life, size: range(2, 3.8) * scale,
                        trail: 0.08, twinkle: true, phase: angle,
                        motion: .orbital(center: center, startRadius: radius,
                                         radialVelocity: -radius / life, angularVelocity: range(4.2, 6.8))))
        }
        flash(at: collapse, color: voidColors[1], strength: 0.42, life: 0.28)
        light(.init(kind: .flash, color: voidColors[1], origin: center, velocity: .zero, delay: collapse, life: 0.42, size: 225 * scale))
        light(.init(kind: .ring, color: voidColors[0], origin: center, velocity: .zero, delay: collapse, life: 0.88, size: 290 * scale))
        light(.init(kind: .ring, color: voidColors[1], origin: center, velocity: .zero, delay: collapse + 0.12, life: 0.88, size: 335 * scale))
        shake(at: collapse, amplitude: 15, life: 0.48, frequency: 30)

        cue(.vortex, at: 0.06, intensity: 0.84, x: center.x, pitch: 0.72)
        haptic(.swell, at: 0.08, intensity: 0.72, sharpness: 0.25, duration: collapse - 0.18)
        // Brief dramatic breath before colossal singularity detonation!
        cue(.bassDrop, at: collapse, intensity: 1.0, x: center.x, pitch: 0.64)
        cue(.crystalChoir, at: collapse + 0.28, intensity: 0.56, x: center.x, pitch: 0.96)
        haptic(.thud, at: collapse, intensity: 1.0, sharpness: 0.35, duration: 0.32)
    }

    // MARK: - Support (4)

    /// `shield_up`: sci-fi energy barrier deployment — translucent azure hexagonal `.hex` force-field lattice snapping
    /// into place across a glowing protective `.arc` dome with metallic `lockClick` + bell + bass drop & lock-in haptics!
    mutating func shieldUp() {
        script.acousticSpace = .studio
        script.glyphs = ["🛡️"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let aegis = [Color(red: 0.22, green: 0.76, blue: 1), Color(red: 0.48, green: 0.92, blue: 1), .white]
        let lock = 0.36
        vignette(at: lock, color: aegis[0], strength: 0.32, life: 2.4)

        back(.init(kind: .glow, color: aegis[0], origin: center, velocity: .zero, delay: 0.08, life: 2.75, size: 195 * scale))
        back(.init(kind: .arc, color: aegis[1], origin: CGPoint(x: center.x, y: center.y + 18 * scale), velocity: .zero,
                   delay: lock, life: 2.35, size: 195 * scale, trail: 0.16))
        // Hexagonal azure energy barrier lattice snapping into defensive dome formation!
        for idx in 0..<12 {
            let a = Double(idx) / 12.0 * 2 * .pi
            let r = (idx % 2 == 0 ? 96.0 : 138.0) * scale
            light(.init(kind: .hex, color: aegis[idx % 2],
                        origin: CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r),
                        velocity: .zero, delay: lock + Double(idx) * 0.025, life: 2.0,
                        size: 26 * scale, phase: a))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.65,
                    size: 116 * scale, trail: 0, beats: [lock, lock + 0.55]))
        flash(at: lock, color: aegis[1], strength: 0.28, life: 0.2)
        for index in 0..<3 {
            light(.init(kind: .ring, color: aegis[index % 2], origin: center, velocity: .zero,
                        delay: lock + Double(index) * 0.16, life: 0.85, size: (185 + Double(index) * 45) * scale))
        }
        for _ in 0..<count(16) {
            let angle = range(0, 2 * .pi), speed = range(120, 290) * scale
            light(.init(kind: .shard, color: pick(aegis), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.9, delay: lock + range(0, 0.12), life: range(0.7, 1.2),
                        size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(100, 320) * scale
            light(.init(kind: .spark, color: pick(aegis), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: lock + range(0, 0.15), life: range(0.7, 1.3),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.lockClick, at: lock, intensity: 0.94, x: center.x, pitch: 0.92)
        cue(.bell, at: lock + 0.04, intensity: 0.8, x: center.x, pitch: 1.18)
        cue(.bassDrop, at: lock + 0.06, intensity: 0.72, x: center.x, pitch: 0.95)
        cue(.crystalChoir, at: lock + 0.36, intensity: 0.46, x: center.x, pitch: 1.15)
        haptic(.thud, at: lock, intensity: 0.94, sharpness: 0.9, duration: 0.14)
        haptic(.pulse, at: lock + 0.34, intensity: 0.38, sharpness: 0.45, duration: 0.38)
    }

    /// `housewarming`: warm homecoming (distinct from `cozy_steam`/`warm_bowl`) — golden hearth glow brightening from
    /// inside `🏡`, curling chimney smoke, purely drawn warm garden petals (`petal`, never paper confetti!), welcoming
    /// home-bell + warm major-pentatonic chord motif, and comforting welcome pulse haptics!
    mutating func housewarming() {
        script.acousticSpace = .intimate
        script.glyphs = ["🏡"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.52)
        let hearth = [Color(red: 1, green: 0.80, blue: 0.36), Color(red: 1, green: 0.54, blue: 0.68),
                      Color(red: 0.42, green: 0.86, blue: 0.58), .white]
        vignette(at: 0.12, color: hearth[0], strength: 0.24, life: 3.3)

        back(.init(kind: .glow, color: hearth[0], origin: center, velocity: .zero, delay: 0.12, life: 3.2, size: 210 * scale))
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(hearth),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.18, 0.84)),
                       velocity: CGVector(dx: range(-5, 5) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.15, 1.0), life: range(2.1, 2.9), size: range(15, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 28 * scale),
                    velocity: .zero, delay: 0.05, life: 3.1, size: 114 * scale, trail: 0, beats: [0.42, 1.25],
                    motion: .spring(target: center, stiffness: 5.0, damping: 3.6)))
        for _ in 0..<count(18) {
            back(.init(kind: .smoke, color: Color.white.opacity(0.75),
                       origin: CGPoint(x: center.x + 28 * scale, y: center.y - 44 * scale),
                       velocity: CGVector(dx: range(10, 35) * scale, dy: -range(55, 115) * scale),
                       drag: 0.6, delay: range(0.15, 1.7), life: range(1.3, 2.0), size: range(24, 46) * scale,
                       phase: range(0, 6.28),
                       motion: .wave(amplitude: range(10, 20) * scale, frequency: range(1.8, 2.8))))
        }
        // Purely drawn warm garden flower petals blooming around the new home!
        for _ in 0..<count(48) {
            petal(at: CGPoint(x: width * range(0.15, 0.85), y: center.y + range(-40, 40) * scale),
                  velocity: CGVector(dx: range(-40, 40) * scale, dy: -range(85, 195) * scale),
                  time: range(0.2, 1.2), palette: hearth, gravity: height * 0.24, drag: 1.25)
        }
        // Welcoming home-bell + warm homecoming major-pentatonic motif (F4-A4-C5-D5-C5)!
        cue(.bell, at: 0.18, intensity: 0.54, x: center.x, pitch: 1.18)
        motif([(0.42, 0.794, 0.44), (0.72, 1.0, 0.48), (1.02, 1.189, 0.52),
               (1.34, 1.335, 0.54), (1.70, 1.189, 0.50)], x: center.x)
        cue(.windChime, at: 1.25, intensity: 0.46, x: center.x, pitch: 1.08)
        haptic(.tap, at: 0.18, intensity: 0.3, sharpness: 0.8, duration: 0.04)
        haptic(.pulse, at: 0.42, intensity: 0.26, sharpness: 0.16, duration: 0.48)
        haptic(.pulse, at: 1.34, intensity: 0.24, sharpness: 0.16, duration: 0.48)
    }

    /// `first_place`: Olympic podium glory (distinct from `victory`/`crown_royalty`/`gold_star`) — silky medal descent
    /// (`stiffness: 7.0`), crisp `cameraSnap` podium flashbulbs, metallic gold/silver/bronze bokeh, stadium applause,
    /// proud podium brass-chime motif, and crisp medal-drop thud haptic!
    mutating func firstPlace() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🥇"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.46
        script.backdropColor = Color(red: 0.06, green: 0.04, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let gold = [Color(red: 1, green: 0.86, blue: 0.22), Color(red: 1, green: 0.94, blue: 0.62),
                    Color(red: 0.28, green: 0.76, blue: 1), .white]
        let land = 0.44
        vignette(at: land, color: gold[0], strength: 0.24, life: 2.6)

        back(.init(kind: .ray, color: gold[0], origin: center, velocity: .zero, delay: land, life: 2.65,
                   size: 265 * scale, trail: 12, spin: 0.3, phase: range(0, 6.28)))
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(gold),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.14, 0.82)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(10, 22) * scale),
                       delay: land + range(0, 0.5), life: range(1.8, 2.5), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: -40 * scale),
                    velocity: .zero, delay: 0, life: 2.85, size: 120 * scale, trail: 0,
                    sway: 10 * scale, swayRate: 2.8, beats: [land, land + 0.52],
                    motion: .spring(target: center, stiffness: 7.0, damping: 3.6)))
        flash(at: land, color: .white, strength: 0.34, life: 0.2)
        flash(at: land + 0.42, color: gold[1], strength: 0.22, life: 0.16)
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: land, life: 0.35, size: 185 * scale))
        light(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: land, life: 0.82, size: 235 * scale))
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(130, 320) * scale
            light(.init(kind: .shard, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: land + range(0, 0.2), life: range(0.8, 1.4),
                        size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi), speed = range(100, 340) * scale
            light(.init(kind: .star, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.7, delay: land + range(0, 0.25), life: range(0.8, 1.5),
                        size: range(5, 10) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        // Stadium podium flashbulbs + Olympic chime motif (G5-G5-A5-B5-D6) + roaring crowd!
        cue(.cameraSnap, at: land, intensity: 0.72, x: width * 0.32, pitch: 1.15)
        cue(.bell, at: land + 0.04, intensity: 0.82, x: center.x, pitch: 1.25)
        cue(.cameraSnap, at: land + 0.42, intensity: 0.62, x: width * 0.72, pitch: 1.28)
        motif([(land + 0.14, 1.782, 0.56), (land + 0.28, 1.782, 0.56), (land + 0.44, 2.0, 0.60),
               (land + 0.62, 2.245, 0.64), (land + 0.82, 2.670, 0.70)], x: center.x)
        cue(.applause, at: land + 0.48, intensity: 0.84, x: center.x, pitch: 1.04)
        haptic(.thud, at: land, intensity: 0.88, sharpness: 0.78, duration: 0.14)
        haptic(.tap, at: land + 0.42, intensity: 0.46, sharpness: 0.94, duration: 0.03)
    }

    /// `new_journey`: adventure compass — `🧭` spins briskly in Act 1 then locks True North (`t=0.95`) with a crisp
    /// magnetic `lockClick`, golden flash, sweeping northeast calligraphic trajectory `stroke` into starlight,
    /// adventurous rising voyage motif, and crisp lock-North -> horizon swell haptics!
    mutating func newJourney() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🧭"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.03, green: 0.07, blue: 0.16)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let lockNorth = 0.95
        let voyage = [Color(red: 1, green: 0.84, blue: 0.34), Color(red: 0.26, green: 0.84, blue: 0.96),
                      Color(red: 0.42, green: 0.92, blue: 0.72), .white]
        vignette(at: 0.1, color: voyage[1], strength: 0.22, life: 3.1)

        back(.init(kind: .arc, color: voyage[0], origin: CGPoint(x: center.x, y: center.y + 38 * scale),
                   velocity: .zero, delay: 0.2, life: 2.8, size: 205 * scale, trail: 0.14))
        for index in 0..<3 {
            back(.init(kind: .ribbon, color: voyage[index % 2 + 1],
                       origin: CGPoint(x: width / 2, y: height * (0.28 + Double(index) * 0.18)),
                       velocity: .zero, delay: Double(index) * 0.15, life: 3.0,
                       size: 50 * scale, sway: 22 * scale, swayRate: 2.2, phase: Double(index) * 1.4))
        }
        // Act 1: Compass needle spins briskly searching for True North!
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.04, life: lockNorth,
                    size: 112 * scale, trail: 0, spin: 5.5))
        // Act 2: Locks True North cleanly!
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: lockNorth, life: 2.05,
                    size: 116 * scale, trail: 0, beats: [0.02, 0.55]))

        // Sweeping calligraphic golden adventure trajectory heading northeast into starlight!
        var pathPts: [CGPoint] = []
        for step in 0...16 {
            let u = Double(step) / 16.0
            pathPts.append(CGPoint(x: center.x + u * width * 0.54,
                                   y: center.y - u * height * 0.44 - sin(u * .pi) * 28 * scale))
        }
        stroke(points: pathPts, color: voyage[0], delay: lockNorth, life: 1.85,
               width: 4.0 * scale, segment: 0.46, twinkle: true, additive: true)

        flash(at: lockNorth, color: voyage[0], strength: 0.28, life: 0.22)
        light(.init(kind: .ring, color: voyage[0], origin: center, velocity: .zero, delay: lockNorth, life: 0.95, size: 235 * scale))
        for _ in 0..<count(52) {
            light(.init(kind: .star, color: pick(voyage),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.14, 0.82)),
                        velocity: CGVector(dx: range(28, 82) * scale, dy: -range(18, 58) * scale),
                        delay: range(0.1, 1.9), life: range(0.8, 1.5),
                        size: range(4, 9.5) * scale, spin: range(-3, 3), phase: range(0, 6.28)))
        }
        cue(.swoosh, at: 0.08, intensity: 0.62, x: width * 0.35, pitch: 1.05)
        cue(.lockClick, at: lockNorth, intensity: 0.88, x: center.x, pitch: 1.15)
        // Adventurous rising voyage melody (C5-G5-A5-B5-C6-D6)!
        motif([(lockNorth + 0.08, 1.189, 0.48), (lockNorth + 0.28, 1.782, 0.54), (lockNorth + 0.48, 2.0, 0.56),
               (lockNorth + 0.70, 2.245, 0.58), (lockNorth + 0.94, 2.378, 0.62)], x: width * 0.62)
        cue(.breeze, at: lockNorth + 0.2, intensity: 0.44, x: width * 0.68, pitch: 1.15)
        haptic(.flutter, at: 0.14, intensity: 0.22, sharpness: 0.78, duration: 0.65)
        haptic(.tap, at: lockNorth, intensity: 0.82, sharpness: 0.94, duration: 0.04)
        haptic(.swell, at: lockNorth + 0.12, intensity: 0.42, sharpness: 0.4, duration: 0.68)
    }
}
