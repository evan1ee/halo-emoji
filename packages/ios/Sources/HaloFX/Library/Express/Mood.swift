import Foundation

/// Express mood effects: sunshine, rainy mood, good night, fired up and mind blown.
extension EffectStage {
    /// `sunshine`: warm golden morning sunlight — crisp top-corner sun disc, honey-amber volumetric god-rays engineered
    /// to read vividly on both light and dark themes (zero whiteout haze, zero soap-bubble bokeh), sunlit dust motes,
    /// warm harp sunrise arpeggio, and a single gentle morning-warmth haptic swell.
    mutating func sunshine() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.05
        script.backdropColor = EffectColor(red: 0.96, green: 0.66, blue: 0.14)
        let left = chance(0.3)
        let sun = CGPoint(x: left ? width * 0.12 : width * 0.88, y: height * 0.08)
        let amber = EffectColor(red: 0.96, green: 0.62, blue: 0.10)
        let honey = EffectColor(red: 1, green: 0.78, blue: 0.22)
        vignette(at: 0.08, color: amber, strength: 0.18, life: 3.5)
        back(.init(kind: .ray, color: amber, origin: sun, velocity: .zero, delay: 0, life: 3.7, size: max(width, height) * 1.1,
                   trail: 12, spin: left ? 0.05 : -0.05, phase: range(0, 6.28)))
        for offset in [-0.28, -0.04, 0.22, 0.44] {
            let dx = left ? (0.68 + offset * 0.35) : (-0.68 + offset * 0.35)
            back(.init(kind: .beam, color: honey, origin: sun,
                       velocity: EffectVector(dx: dx, dy: 0.92), delay: 0.04, life: 3.6,
                       size: max(width, height) * 1.15, trail: 0.13, sway: 0.05, swayRate: 0.58, phase: offset * 4))
        }
        back(.init(kind: .orb, color: honey, origin: sun, velocity: .zero, delay: 0.02, life: 3.7, size: 72 * scale, trail: 6))
        // Front-layer honey-gold sunbeams/motes so sunshine sparkles cleanly on light-mode chat bubbles too.
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick([amber, honey, EffectColor(red: 0.92, green: 0.56, blue: 0.08)]),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.10, 0.84)),
                        velocity: EffectVector(dx: (left ? 1 : -1) * range(4, 14) * scale, dy: -range(6, 18) * scale),
                        delay: range(0.18, 2.7), life: range(0.75, 1.3),
                        size: range(3.6, 7.2) * scale, spin: range(-0.9, 0.9), phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            light(.init(kind: .spark, color: honey,
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.08, 0.78)),
                        velocity: EffectVector(dx: range(-8, 8) * scale, dy: -range(4, 14) * scale),
                        delay: range(0.15, 2.6), life: range(0.9, 1.5), size: range(1.4, 2.4) * scale, twinkle: true))
        }
        cue(.padSwell, at: 0.06, intensity: 0.44, x: sun.x, pitch: 1.335)
        motif([(0.22, 1.335, 0.42), (0.50, 1.682, 0.46), (0.80, 2.0, 0.50), (1.14, 2.670, 0.52)], kind: .harp, x: sun.x)
        cue(.breeze, at: 0.35, intensity: 0.22, x: width / 2, pitch: 1.12)
        haptic(.swell, at: 0.2, intensity: 0.16, sharpness: 0.12, duration: 0.72)
    }

    /// `rain`: atmospheric rainy window — drifting dark clouds, slanted silver rain swelling mid-shower,
    /// perspective puddle ripples, melancholic rainy-day minor-7th motif, and delicate raindrop micro-taps.
    mutating func rainyMood() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.36
        script.backdropColor = EffectColor(red: 0.1, green: 0.15, blue: 0.24)
        let slant = range(-0.2, 0.05)
        let blue = EffectColor(red: 0.82, green: 0.9, blue: 1)
        vignette(at: 0.1, color: EffectColor(red: 0.18, green: 0.28, blue: 0.45), strength: 0.28, life: 3.8)
        // Soft slate rain clouds drifting across the upper sky.
        for _ in 0..<count(10) {
            back(.init(kind: .smoke, color: EffectColor(red: 0.28, green: 0.34, blue: 0.46),
                       origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(-0.02, 0.1)),
                       velocity: EffectVector(dx: range(8, 20) * scale, dy: 0), delay: range(0, 0.4),
                       life: range(3.3, 3.9), size: range(65, 110) * scale, phase: range(0, 6.28)))
        }
        for _ in 0..<count(128) {
            let speed = height * range(1.1, 1.52)
            front(.init(kind: .drop, color: blue.opacity(range(0.55, 0.92)), origin: CGPoint(x: width * range(-0.1, 1.2), y: -height * range(0.02, 0.2)),
                        velocity: EffectVector(dx: speed * slant, dy: speed), delay: range(0, 3.0), life: range(0.68, 1.0),
                        size: range(1.2, 2.2) * scale, trail: range(0.05, 0.085)))
        }
        for _ in 0..<count(38) {
            front(.init(kind: .ring, color: blue, origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.78, 0.97)), velocity: .zero,
                        delay: range(0.55, 3.45), life: range(0.45, 0.68), size: range(11, 22) * scale, flip: 0.3))
        }
        cue(.rain, at: 0, intensity: 0.72, x: width / 2, pitch: 0.95)
        // Melancholic rainy-window Dm9 motif (D5-F5-A5-C6-E5-D5).
        motif([(0.48, 1.335, 0.36), (0.94, 1.587, 0.38), (1.38, 2.0, 0.40),
               (1.88, 2.378, 0.36), (2.38, 1.498, 0.34), (2.82, 1.335, 0.38)])
        haptic(.flutter, at: 0.55, intensity: 0.15, sharpness: 0.72, duration: 0.32)
        haptic(.flutter, at: 1.85, intensity: 0.16, sharpness: 0.68, duration: 0.35)
    }

    /// `good_night`: tranquil night sky — glowing cratered moon orb rising gracefully, starlight constellations,
    /// floating musical notes, tender music-box lullaby, and slow sleep-breath pulse haptics.
    mutating func goodNight() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🌙", "💤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.66
        script.backdropColor = EffectColor(red: 0.03, green: 0.04, blue: 0.16)
        let moon = CGPoint(x: width * 0.72, y: height * 0.22)
        let moonColor = EffectColor(red: 1, green: 0.94, blue: 0.74)
        back(.init(kind: .glow, color: moonColor, origin: moon, velocity: .zero, delay: 0.22, life: 3.8, size: 175 * scale))
        // Glowing celestial moon orb rising gently into the night sky (zero UI spinner arc).
        front(.init(kind: .orb, color: moonColor, origin: CGPoint(x: moon.x, y: moon.y + 66 * scale), velocity: .zero,
                    delay: 0.16, life: 3.85, size: 44 * scale, trail: 0,
                    motion: .spring(target: moon, stiffness: 3.6, damping: 2.8)))
        for _ in 0..<count(64) {
            light(.init(kind: .spark, color: pick([EffectColor.white, EffectColor(red: 0.8, green: 0.86, blue: 1)]),
                        origin: CGPoint(x: width * unit(), y: height * range(0, 0.75)), velocity: .zero, delay: range(0.2, 2.2),
                        life: range(1.9, 2.7), size: range(0.7, 1.8) * scale, twinkle: true))
        }
        for _ in 0..<count(12) {
            light(.init(kind: .note, color: EffectColor(red: 0.85, green: 0.9, blue: 1),
                        origin: CGPoint(x: width * range(0.15, 0.82), y: height * range(0.45, 0.78)),
                        velocity: EffectVector(dx: range(-8, 12) * scale, dy: -range(28, 54) * scale), delay: range(0.5, 2.5),
                        life: range(1.3, 1.9), size: range(11, 16) * scale, sway: 10 * scale, swayRate: 1.8, phase: range(0, 6.28)))
        }
        for index in 0..<3 {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * 0.28 + Double(index) * 14 * scale, y: height * 0.56),
                        velocity: EffectVector(dx: 18 * scale, dy: -56 * scale), delay: 1.0 + Double(index) * 0.55, life: 2.0,
                        size: (24 + Double(index) * 8) * scale, trail: 1, sway: 10 * scale, swayRate: 2, phase: Double(index)))
        }
        cue(.padSwell, at: 0.12, intensity: 0.36, x: moon.x, pitch: 0.75)
        cue(.lullaby, at: 0.32, intensity: 0.58, x: width / 2, pitch: 0.94)
        haptic(.swell, at: 0.45, intensity: 0.10, sharpness: 0.06, duration: 0.68)
    }

    /// `fired_up`: visceral bottom-anchored roaring flame wall — warm dark ember contrast scrim so fire blazes on both
    /// light and dark themes, three overlapping heat tiers of asymmetric organic flame tongues (zero floating teardrops
    /// or neon wire worms), swirling turbulent embers, ignition roar + bass drop, and heavy surge-thud haptics.
    mutating func firedUp() {
        script.acousticSpace = .studio
        script.backdrop = 0.24
        script.backdropColor = EffectColor(red: 0.14, green: 0.03, blue: 0.01)
        let crimson = EffectColor(red: 0.92, green: 0.18, blue: 0.04)
        let orange = EffectColor(red: 1, green: 0.44, blue: 0.05)
        let gold = EffectColor(red: 1, green: 0.78, blue: 0.16)
        let flames = [crimson, orange, gold]
        vignette(at: 0.06, color: crimson, strength: 0.38, life: 3.1)
        shake(at: 0.32, amplitude: 6.5, life: 0.34, frequency: 30)
        // Anchored radiant ember bed hugging the bottom edge.
        for _ in 0..<count(28) {
            back(.init(kind: .glow, color: pick(flames), origin: CGPoint(x: width * range(-0.04, 1.04), y: height * range(0.92, 1.04)),
                       velocity: EffectVector(dx: range(-10, 10) * scale, dy: -height * range(0.06, 0.14)), delay: range(0, 2.2),
                       life: range(0.85, 1.35), size: range(75, 140) * scale))
        }
        // Dense bottom-anchored roaring flame wall in front (strong body on Light mode) + incandescent inner flames in light.
        for index in 0..<count(34) {
            let xFrac = (Double(index % 17) + range(0.1, 0.9)) / 17.0
            let isFront = index % 2 == 0
            let p = EffectScript.Particle(kind: .flame, color: isFront ? crimson : orange,
                                          origin: CGPoint(x: width * xFrac, y: height * range(0.90, 1.03)),
                                          velocity: EffectVector(dx: range(-14, 14) * scale, dy: -height * range(0.10, 0.22)),
                                          delay: range(0, 2.0), life: range(0.72, 1.2),
                                          size: range(26, 52) * scale, phase: range(0, 6.28))
            if isFront { front(p) } else { light(p) }
        }
        for _ in 0..<count(18) {
            light(.init(kind: .flame, color: gold, origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.94, 1.04)),
                        velocity: EffectVector(dx: range(-10, 10) * scale, dy: -height * range(0.08, 0.18)), delay: range(0.08, 2.1),
                        life: range(0.6, 1.0), size: range(18, 32) * scale, phase: range(0, 6.28)))
        }
        // Turbulent swirling embers erupting upward on wave trajectories.
        for _ in 0..<count(64) {
            let isFront = chance(0.35)
            let ember = EffectScript.Particle(kind: .spark, color: pick([orange, gold, EffectColor(red: 1, green: 0.92, blue: 0.55)]),
                                              origin: CGPoint(x: width * range(0.02, 0.98), y: height * range(0.84, 1.0)),
                                              velocity: EffectVector(dx: range(-26, 26) * scale, dy: -height * range(0.30, 0.62)),
                                              drag: 0.35, delay: range(0, 2.4), life: range(0.85, 1.45),
                                              size: range(1.3, 2.6) * scale, trail: 0.065, twinkle: true,
                                              phase: range(0, 6.28),
                                              motion: .wave(amplitude: range(10, 26) * scale, frequency: range(3.2, 6.0)))
            if isFront {
                front(.init(kind: .star, color: orange, origin: ember.origin, velocity: ember.velocity, drag: 0.4,
                            delay: ember.delay, life: ember.life * 0.85, size: range(2.8, 5.2) * scale,
                            spin: range(-3, 3), phase: ember.phase, motion: ember.motion))
            } else {
                light(ember)
            }
        }
        cue(.fire, at: 0.06, intensity: 0.85, x: width / 2, pitch: 0.95)
        cue(.crackle, at: 0.22, intensity: 0.62, x: width * 0.42, pitch: 1.08)
        cue(.roar, at: 0.26, intensity: 0.78, x: width / 2, pitch: 1.02)
        cue(.bassDrop, at: 0.32, intensity: 0.72, x: width / 2, pitch: 0.9)
        haptic(.swell, at: 0.08, intensity: 0.54, sharpness: 0.28, duration: 0.3)
        haptic(.thud, at: 0.32, intensity: 0.88, sharpness: 0.3, duration: 0.26)
        haptic(.flutter, at: 1.15, intensity: 0.32, sharpness: 0.45, duration: 0.55)
        cue(.fire, at: 1.32, intensity: 0.72, x: width * 0.6, pitch: 1.08)
        // Advanced materials: layered combustion tongues, black-body cooling embers.
        script.assignMaterial([.flame], .combustion)
        script.assignMaterial([.spark], .ember) { EffectScript.isWarmEmber($0.color) }
    }

    /// `mind_blown`: coiled anticipation tremor + rising whistle + haptic swell -> cataclysmic psychedelic supernova.
    mutating func mindBlown() {
        script.acousticSpace = .studio
        script.glyphs = ["🤯"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = EffectColor(red: 0.08, green: 0.02, blue: 0.18)
        script.backdropDelay = 0.80
        script.backdropHoldEnd = 2.45
        let center = CGPoint(x: width / 2, y: height * 0.4)
        let blast = 0.85
        front(.init(kind: .glyph, color: .orange, origin: center, velocity: .zero, delay: 0.05, life: 2.65, size: 112 * scale, trail: 0,
                    beats: [0.35, 0.6, blast - 0.05]))
        cue(.whistle, at: 0.14, intensity: 0.54, x: center.x, pitch: 1.15)
        haptic(.swell, at: 0.18, intensity: 0.58, sharpness: 0.65, duration: 0.62)
        shake(at: 0.54, amplitude: 3.8, life: 0.29, frequency: 38)
        cue(.bassDrop, at: blast, intensity: 0.96, x: center.x, pitch: 0.88)
        cue(.bang, at: blast + 0.02, intensity: 0.92, x: center.x, pitch: 1.06)
        shake(at: blast, amplitude: 13.5, life: 0.4, frequency: 30)
        haptic(.thud, at: blast, intensity: 1.0, sharpness: 0.48, duration: 0.28)
        script.flashes.append(.init(time: blast, color: EffectColor(red: 1, green: 0.86, blue: 0.62), strength: 0.44, life: 0.3))
        vignette(at: blast, color: EffectColor(red: 0.85, green: 0.28, blue: 1), strength: 0.3, life: 1.1)
        for (index, size) in [155.0, 250, 345].enumerated() {
            light(.init(kind: .ring, color: pick([EffectColor.orange, .purple, .pink, .yellow]), origin: center, velocity: .zero,
                        delay: blast + Double(index) * 0.08, life: 0.92, size: size * scale))
        }
        let palette = [EffectColor.orange, .yellow, .pink, .purple, EffectColor(red: 0.3, green: 0.8, blue: 1)]
        for _ in 0..<count(68) {
            let angle = range(0, 2 * .pi), speed = range(300, 720) * scale
            light(.init(kind: .spark, color: pick(palette), origin: CGPoint(x: center.x, y: center.y - 30 * scale),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 220 * scale, drag: 1.6, delay: blast,
                        life: range(0.9, 1.45), size: range(1.5, 2.5) * scale, trail: 0.1, twinkle: chance(0.45)))
        }
        for _ in 0..<count(14) {
            light(.init(kind: .spark, color: pick(palette), origin: center, velocity: .zero, delay: blast + 0.04,
                        life: range(1.0, 1.5), size: range(2.0, 3.4) * scale, trail: 0.14, twinkle: true, phase: range(0, 6.28),
                        motion: .orbital(center: center, startRadius: 24 * scale, radialVelocity: range(140, 240) * scale,
                                         angularVelocity: range(3.2, 5.2))))
        }
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), speed = range(220, 490) * scale
            light(.init(kind: .shard, color: pick(palette), origin: center,
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.0, delay: blast + 0.04,
                        life: range(0.75, 1.25), size: range(5.5, 10.5) * scale, twinkle: true, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(250, 600) * scale
            confetti(at: center, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 150 * scale), time: blast,
                     palette: palette, gravity: 420 * scale, drag: 1.9)
        }
        cue(.glitch, at: blast + 0.24, intensity: 0.56, x: center.x, pitch: 1.18)
        cue(.crackle, at: blast + 0.4, intensity: 0.46, x: center.x, pitch: 1.1)
    }
}
