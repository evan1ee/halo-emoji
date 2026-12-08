import SwiftUI

/// Express mood effects: sunshine, rainy mood, good night, fired up and mind blown.
extension EffectStage {
    /// `sunshine`: golden sunrise bloom — blazing orb sun core, sweeping volumetric sunbeams, floating sunlit bokeh,
    /// uplifting D-major morning motif, warm pad swell, and gentle sun-warmth tactile swells.
    mutating func sunshine() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.18
        script.backdropColor = Color(red: 1, green: 0.78, blue: 0.3)
        let left = chance(0.3)
        let sun = CGPoint(x: left ? width * 0.12 : width * 0.88, y: height * 0.08)
        let warm = Color(red: 1, green: 0.82, blue: 0.35)
        vignette(at: 0.1, color: warm, strength: 0.22, life: 3.6)
        back(.init(kind: .ray, color: warm, origin: sun, velocity: .zero, delay: 0, life: 3.9, size: max(width, height) * 1.12,
                   trail: 16, spin: left ? 0.06 : -0.06, phase: range(0, 6.28)))
        for offset in [-0.25, 0.08, 0.38] {
            let dx = left ? (0.7 + offset * 0.3) : (-0.7 + offset * 0.3)
            back(.init(kind: .beam, color: Color(red: 1, green: 0.92, blue: 0.6), origin: sun,
                       velocity: CGVector(dx: dx, dy: 0.9), delay: 0.05, life: 3.8,
                       size: max(width, height) * 1.18, trail: 0.14, sway: 0.06, swayRate: 0.65, phase: offset * 4))
        }
        back(.init(kind: .orb, color: warm, origin: sun, velocity: .zero, delay: 0.02, life: 3.9, size: 78 * scale, trail: 6))
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick([warm, Color(red: 1, green: 0.94, blue: 0.7)]),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.12, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.1, 1.0), life: range(2.4, 3.3), size: range(16, 36) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(45) {
            light(.init(kind: .star, color: pick([warm, .white, Color(red: 1, green: 0.95, blue: 0.75)]),
                        origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.85)),
                        velocity: CGVector(dx: range(-8, 8) * scale, dy: -range(6, 20) * scale), delay: range(0.2, 3.0), life: range(0.8, 1.4),
                        size: range(3, 7) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 0.08, intensity: 0.48, x: sun.x, pitch: 1.335)
        // Bright uplifting D-major sunrise motif (D5-F#5-A5-B5-D6).
        motif([(0.24, 1.335, 0.46), (0.52, 1.682, 0.50), (0.80, 2.0, 0.54), (1.12, 2.245, 0.52), (1.48, 2.670, 0.58)], x: sun.x)
        cue(.breeze, at: 0.35, intensity: 0.24, x: width / 2, pitch: 1.1)
        haptic(.swell, at: 0.2, intensity: 0.26, sharpness: 0.14, duration: 0.75)
        haptic(.pulse, at: 1.48, intensity: 0.22, sharpness: 0.35, duration: 0.32)
    }

    /// `rain`: atmospheric rainy window — drifting dark clouds, slanted silver rain swelling mid-shower,
    /// perspective puddle ripples, melancholic rainy-day minor-7th motif, and delicate raindrop micro-taps.
    mutating func rainyMood() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.36
        script.backdropColor = Color(red: 0.1, green: 0.15, blue: 0.24)
        let slant = range(-0.2, 0.05)
        let blue = Color(red: 0.82, green: 0.9, blue: 1)
        vignette(at: 0.1, color: Color(red: 0.18, green: 0.28, blue: 0.45), strength: 0.28, life: 3.8)
        // Soft slate rain clouds drifting across the upper sky.
        for _ in 0..<count(10) {
            back(.init(kind: .smoke, color: Color(red: 0.28, green: 0.34, blue: 0.46),
                       origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(-0.02, 0.1)),
                       velocity: CGVector(dx: range(8, 20) * scale, dy: 0), delay: range(0, 0.4),
                       life: range(3.3, 3.9), size: range(65, 110) * scale, phase: range(0, 6.28)))
        }
        for _ in 0..<count(128) {
            let speed = height * range(1.1, 1.52)
            front(.init(kind: .drop, color: blue.opacity(range(0.55, 0.92)), origin: CGPoint(x: width * range(-0.1, 1.2), y: -height * range(0.02, 0.2)),
                        velocity: CGVector(dx: speed * slant, dy: speed), delay: range(0, 3.0), life: range(0.68, 1.0),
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
        script.backdropColor = Color(red: 0.03, green: 0.04, blue: 0.16)
        let moon = CGPoint(x: width * 0.72, y: height * 0.22)
        let moonColor = Color(red: 1, green: 0.94, blue: 0.74)
        back(.init(kind: .glow, color: moonColor, origin: moon, velocity: .zero, delay: 0.22, life: 3.8, size: 175 * scale))
        back(.init(kind: .arc, color: Color(red: 1, green: 0.96, blue: 0.8), origin: moon, velocity: .zero, delay: 0.3, life: 3.6,
                   size: 68 * scale, trail: .pi * 1.15, sway: 5 * scale, phase: 2.3))
        // Glowing celestial moon orb rising gently into the night sky.
        front(.init(kind: .orb, color: moonColor, origin: CGPoint(x: moon.x, y: moon.y + 66 * scale), velocity: .zero,
                    delay: 0.16, life: 3.85, size: 44 * scale, trail: 0,
                    motion: .spring(target: moon, stiffness: 3.6, damping: 2.8)))
        for _ in 0..<count(64) {
            light(.init(kind: .spark, color: pick([Color.white, Color(red: 0.8, green: 0.86, blue: 1)]),
                        origin: CGPoint(x: width * unit(), y: height * range(0, 0.75)), velocity: .zero, delay: range(0.2, 2.2),
                        life: range(1.9, 2.7), size: range(0.7, 1.8) * scale, twinkle: true))
        }
        for _ in 0..<count(12) {
            light(.init(kind: .note, color: Color(red: 0.85, green: 0.9, blue: 1),
                        origin: CGPoint(x: width * range(0.15, 0.82), y: height * range(0.45, 0.78)),
                        velocity: CGVector(dx: range(-8, 12) * scale, dy: -range(28, 54) * scale), delay: range(0.5, 2.5),
                        life: range(1.3, 1.9), size: range(11, 16) * scale, sway: 10 * scale, swayRate: 1.8, phase: range(0, 6.28)))
        }
        for index in 0..<3 {
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: width * 0.28 + Double(index) * 14 * scale, y: height * 0.56),
                        velocity: CGVector(dx: 18 * scale, dy: -56 * scale), delay: 1.0 + Double(index) * 0.55, life: 2.0,
                        size: (24 + Double(index) * 8) * scale, trail: 1, sway: 10 * scale, swayRate: 2, phase: Double(index)))
        }
        cue(.padSwell, at: 0.12, intensity: 0.36, x: moon.x, pitch: 0.75)
        cue(.lullaby, at: 0.32, intensity: 0.58, x: width / 2, pitch: 0.94)
        haptic(.pulse, at: 0.32, intensity: 0.18, sharpness: 0.1, duration: 0.45)
        haptic(.pulse, at: 1.82, intensity: 0.16, sharpness: 0.1, duration: 0.48)
    }

    /// `fired_up`: purely drawn roaring blaze — glowing additive flame wall, rising calligraphic heat-ribbons,
    /// swirling embers, ember vignette, mythic ignition roar + bass drop, and rumbling heat-swell haptics.
    mutating func firedUp() {
        script.acousticSpace = .outdoor
        let flames = [Color(red: 1, green: 0.45, blue: 0.05), Color(red: 1, green: 0.24, blue: 0.05), Color(red: 1, green: 0.74, blue: 0.16)]
        vignette(at: 0.08, color: flames[1], strength: 0.34, life: 3.1)
        shake(at: 0.32, amplitude: 6.5, life: 0.34, frequency: 30)
        for _ in 0..<count(38) {
            back(.init(kind: .glow, color: pick(flames), origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(0.92, 1.05)),
                       velocity: CGVector(dx: range(-15, 15) * scale, dy: -height * range(0.14, 0.28)), delay: range(0, 2.5),
                       life: range(0.9, 1.4), size: range(65, 128) * scale))
        }
        // Rising glowing fire tongues rendered additively in the light layer!
        for _ in 0..<count(38) {
            light(.init(kind: .flame, color: pick(flames), origin: CGPoint(x: width * range(0.02, 0.98), y: height * range(0.86, 1.02)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -height * range(0.22, 0.42)), delay: range(0, 2.2),
                        life: range(0.75, 1.3), size: range(20, 40) * scale, phase: range(0, 6.28)))
        }
        // Sweeping heat-wave fire ribbons curling up from the blaze.
        for idx in 0..<3 {
            var pts: [CGPoint] = []
            let bx = width * (0.22 + Double(idx) * 0.28)
            for step in 0...12 {
                let u = Double(step) / 12.0
                pts.append(CGPoint(x: bx + sin(u * 8 + Double(idx)) * 28 * scale, y: height * (0.98 - 0.78 * u)))
            }
            stroke(points: pts, color: flames[idx], delay: 0.24 + Double(idx) * 0.14, life: 1.55,
                   width: 4.5 * scale, segment: 0.45, twinkle: true, additive: true)
        }
        for _ in 0..<count(78) {
            light(.init(kind: .spark, color: pick(flames + [Color(red: 1, green: 0.92, blue: 0.55)]),
                        origin: CGPoint(x: width * range(0, 1), y: height * range(0.85, 1.0)),
                        velocity: CGVector(dx: range(-22, 22) * scale, dy: -height * range(0.32, 0.64)), drag: 0.4, delay: range(0, 2.7),
                        life: range(0.9, 1.5), size: range(1.1, 2.4) * scale, trail: 0.06, twinkle: true, sway: range(8, 24) * scale,
                        swayRate: range(3, 6), phase: range(0, 6.28)))
        }
        cue(.fire, at: 0.06, intensity: 0.85, x: width / 2, pitch: 0.95)
        cue(.roar, at: 0.26, intensity: 0.78, x: width / 2, pitch: 1.05)
        cue(.bassDrop, at: 0.32, intensity: 0.72, x: width / 2, pitch: 0.9)
        haptic(.swell, at: 0.08, intensity: 0.52, sharpness: 0.28, duration: 0.3)
        haptic(.thud, at: 0.32, intensity: 0.88, sharpness: 0.3, duration: 0.26)
        haptic(.flutter, at: 1.15, intensity: 0.32, sharpness: 0.45, duration: 0.55)
        cue(.fire, at: 1.32, intensity: 0.72, x: width * 0.6, pitch: 1.08)
    }

    /// `mind_blown`: coiled anticipation tremor + rising whistle + haptic swell -> cataclysmic psychedelic supernova.
    mutating func mindBlown() {
        script.acousticSpace = .studio
        script.glyphs = ["🤯"]  // l10n:exempt: emoji drawn as particles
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
        script.flashes.append(.init(time: blast, color: Color(red: 1, green: 0.86, blue: 0.62), strength: 0.44, life: 0.3))
        vignette(at: blast, color: Color(red: 0.85, green: 0.28, blue: 1), strength: 0.3, life: 1.1)
        for (index, size) in [155.0, 250, 345].enumerated() {
            light(.init(kind: .ring, color: pick([Color.orange, .purple, .pink, .yellow]), origin: center, velocity: .zero,
                        delay: blast + Double(index) * 0.08, life: 0.92, size: size * scale))
        }
        let palette = [Color.orange, .yellow, .pink, .purple, Color(red: 0.3, green: 0.8, blue: 1)]
        for _ in 0..<count(68) {
            let angle = range(0, 2 * .pi), speed = range(300, 720) * scale
            light(.init(kind: .spark, color: pick(palette), origin: CGPoint(x: center.x, y: center.y - 30 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 220 * scale, drag: 1.6, delay: blast,
                        life: range(0.9, 1.45), size: range(1.5, 2.5) * scale, trail: 0.1, twinkle: chance(0.45)))
        }
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), speed = range(220, 490) * scale
            light(.init(kind: .shard, color: pick(palette), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.0, delay: blast + 0.04,
                        life: range(0.75, 1.25), size: range(5.5, 10.5) * scale, twinkle: true, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(250, 600) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 150 * scale), time: blast,
                     palette: palette, gravity: 420 * scale, drag: 1.9)
        }
        cue(.glitch, at: blast + 0.24, intensity: 0.56, x: center.x, pitch: 1.18)
        cue(.crackle, at: blast + 0.4, intensity: 0.46, x: center.x, pitch: 1.1)
    }
}
