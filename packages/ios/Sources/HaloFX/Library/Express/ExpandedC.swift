import SwiftUI

/// Expanded Express Pack 2 choreographies — Celebrate, Love & Romance, Fun, and Mood (16 handcrafted masterpieces).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `cheers`: two mugs swoop smoothly in from opposite sides, clink with harmonized twin crystal rings,
    /// sending up golden froth bokeh, rising effervescent bubbles, joyous laugh chime, and crisp double-clink haptics.
    mutating func cheers() {
        script.acousticSpace = .studio
        script.glyphs = ["🍻", "🍺"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let clink = 0.44
        let gold = [Color(red: 1, green: 0.84, blue: 0.28), Color(red: 1, green: 0.94, blue: 0.68), .white]
        vignette(at: clink - 0.06, color: gold[0], strength: 0.22, life: 2.5)

        cue(.swoosh, at: 0.04, intensity: 0.58, x: width * 0.25, pitch: 1.05)
        cue(.swoosh, at: 0.08, intensity: 0.58, x: width * 0.75, pitch: 1.15)
        for side in [-1.0, 1.0] {
            let startX = center.x + side * width * 0.56
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: startX, y: center.y + 38 * scale),
                        velocity: .zero, delay: 0, life: clink + 0.08, size: 84 * scale, trail: 1,
                        spin: -side * 0.55, phase: side * 0.3,
                        motion: .spring(target: CGPoint(x: center.x + side * 22 * scale, y: center.y), stiffness: 7.5, damping: 3.8)))
        }
        back(.init(kind: .glow, color: gold[0], origin: center, velocity: .zero, delay: clink - 0.04, life: 2.3, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: clink, life: 2.25,
                    size: 114 * scale, trail: 0, beats: [0.02, 0.32]))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: clink, life: 0.32, size: 165 * scale))
        light(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: clink, life: 0.68, size: 195 * scale))
        shake(at: clink, amplitude: 5.5, life: 0.2, frequency: 28)

        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(gold),
                       origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.2, 0.78)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(12, 26) * scale),
                       delay: clink + range(0, 0.5), life: range(1.6, 2.3), size: range(14, 26) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi), speed = range(95, 325) * scale
            light(.init(kind: .spark, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 40 * scale),
                        gravity: 220 * scale, drag: 1.8, delay: clink + range(0, 0.1), life: range(0.7, 1.3),
                        size: range(2, 4) * scale, trail: 0.05, twinkle: true))
        }
        for _ in 0..<count(36) {
            front(.init(kind: .bubble, color: pick(gold),
                        origin: CGPoint(x: center.x + range(-95, 95) * scale, y: center.y + range(0, 85) * scale),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -range(95, 220) * scale),
                        drag: 0.6, delay: clink + range(0.05, 0.9), life: range(1.1, 1.9),
                        size: range(8, 18) * scale, sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.clink, at: clink, intensity: 0.96, x: center.x, pitch: 1.0)
        cue(.clink, at: clink + 0.09, intensity: 0.68, x: center.x, pitch: 1.18)
        cue(.fizz, at: clink + 0.12, intensity: 0.62, x: center.x, pitch: 1.05)
        cue(.laughChime, at: clink + 0.42, intensity: 0.46, x: width * 0.55, pitch: 1.15)
        haptic(.tap, at: clink, intensity: 0.82, sharpness: 0.92, duration: 0.04)
        haptic(.tap, at: clink + 0.1, intensity: 0.52, sharpness: 0.96, duration: 0.03)
        haptic(.flutter, at: clink + 0.24, intensity: 0.22, sharpness: 0.78, duration: 0.34)
    }

    /// `pinata`: 3-act fiesta — tethered piñata swings on a hanging cord -> wind-up stick swing cracks it open ->
    /// explosion of wrapped candies (`confetti trail: 8`), bouncing treats, cheerful laugh chime, and fiesta haptics!
    mutating func pinata() {
        script.acousticSpace = .outdoor
        script.glyphs = ["🪅", "🍬", "🍭"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.38)
        let smash = 0.62
        let fiesta = [Color(red: 1, green: 0.25, blue: 0.55), Color(red: 1, green: 0.78, blue: 0.12),
                      Color(red: 0.16, green: 0.84, blue: 0.72), Color(red: 0.58, green: 0.36, blue: 1)]

        // Hanging piñata cord from top edge!
        stroke(points: [CGPoint(x: center.x, y: -10 * scale), CGPoint(x: center.x, y: center.y - 34 * scale)],
               color: Color(red: 0.92, green: 0.84, blue: 0.66), delay: 0, life: smash + 0.08,
               width: 2.2 * scale, segment: 0, twinkle: false, additive: false)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 26 * scale),
                    velocity: .zero, delay: 0, life: smash + 0.08, size: 108 * scale, trail: 0,
                    sway: 26 * scale, swayRate: 6.8, phase: 0.4, beats: [0.34]))
        front(.init(kind: .burst, color: fiesta[1], origin: center, velocity: .zero, delay: smash, life: 0.72,
                    size: 185 * scale, spin: 0.45, phase: range(0, 6.28)))
        light(.init(kind: .ring, color: fiesta[0], origin: center, velocity: .zero, delay: smash, life: 0.65, size: 225 * scale))
        flash(at: smash, color: .white, strength: 0.3, life: 0.22)
        shake(at: smash, amplitude: 12, life: 0.38, frequency: 30)

        for _ in 0..<max(8, count(18)) {
            let angle = range(0, 2 * .pi), speed = range(120, 330) * scale
            front(.init(kind: .glyph, color: .white, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 120 * scale),
                        gravity: height * 0.85, delay: smash + range(0, 0.12), life: range(1.6, 2.3),
                        size: range(26, 40) * scale, trail: chance(0.5) ? 1 : 2, spin: range(-5, 5), phase: range(0, 6.28),
                        motion: .bounce(floorY: height * 0.88, restitution: 0.54)))
        }
        // Handcrafted wrapped candies (confetti trail: 8) + fiesta confetti rain!
        for idx in 0..<count(86) {
            let angle = range(0, 2 * .pi), speed = range(140, 420) * scale
            if idx % 3 == 0 {
                front(.init(kind: .confetti, color: pick(fiesta), origin: center,
                            velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 110 * scale),
                            gravity: height * 0.52, drag: 1.5, delay: smash + range(0, 0.14), life: range(2.0, 2.7),
                            size: range(6.5, 10) * scale, trail: 8, spin: range(-6, 6), flip: range(1.2, 2.8),
                            sway: range(6, 14) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
            } else {
                confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 110 * scale),
                         time: smash + range(0, 0.14), palette: fiesta, gravity: height * 0.48, drag: 1.8)
            }
        }
        cue(.swoosh, at: smash - 0.18, intensity: 0.72, x: width * 0.32, pitch: 1.1)
        cue(.bang, at: smash, intensity: 0.95, x: center.x, pitch: 1.05)
        cue(.cannon, at: smash + 0.08, intensity: 0.82, x: center.x, pitch: 1.08)
        cue(.laughChime, at: smash + 0.24, intensity: 0.62, x: center.x, pitch: 1.08)
        cue(.pop, at: smash + 0.44, intensity: 0.58, x: width * 0.65, pitch: 1.3)
        haptic(.swell, at: smash - 0.18, intensity: 0.35, sharpness: 0.5, duration: 0.18)
        haptic(.thud, at: smash, intensity: 0.94, sharpness: 0.72, duration: 0.16)
        haptic(.flutter, at: smash + 0.26, intensity: 0.38, sharpness: 0.82, duration: 0.45)
    }

    /// `diwali_lamps`: Festival of Lights — deep violet dusk settles as rows of clay oil lamps ignite sequentially with
    /// additive flickering flames, golden rangoli bokeh, Bhupali-raga pentatonic chimes, and warm lamp-lighting taps.
    mutating func diwaliLamps() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🪔"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.6
        script.backdropColor = Color(red: 0.09, green: 0.03, blue: 0.12)
        let warm = [Color(red: 1, green: 0.82, blue: 0.25), Color(red: 1, green: 0.52, blue: 0.16),
                    Color(red: 1, green: 0.94, blue: 0.62)]
        vignette(at: 0.1, color: warm[1], strength: 0.28, life: 3.4)

        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(warm),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.86)),
                       velocity: CGVector(dx: range(-4, 4) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.15, 1.0), life: range(2.2, 3.0), size: range(15, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        let lampCount = max(8, count(15))
        for index in 0..<lampCount {
            let row = index / 5
            let col = index % 5
            let x = width * (0.12 + 0.76 * (Double(col) / 4.0)) + range(-14, 14) * scale
            let y = height * (0.28 + 0.46 * (Double(row) / 2.2)) + range(-10, 10) * scale
            let delay = Double(row) * 0.26 + Double(col) * 0.08
            let life = range(2.4, 3.1)
            back(.init(kind: .glow, color: pick(warm), origin: CGPoint(x: x, y: y - 14 * scale),
                       velocity: .zero, delay: delay, life: life, size: range(68, 112) * scale))
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: y + 18 * scale),
                        velocity: CGVector(dx: 0, dy: -45 * scale), drag: 2.5, delay: delay, life: life,
                        size: range(42, 58) * scale, trail: 0, sway: range(2, 6) * scale, swayRate: range(1.4, 2.0),
                        phase: range(0, 6.28)))
            light(.init(kind: .flame, color: warm[1], origin: CGPoint(x: x, y: y - 19 * scale),
                        velocity: .zero, delay: delay + 0.08, life: life - 0.1, size: range(12, 17) * scale,
                        sway: 2.0 * scale, swayRate: 5.5, phase: range(0, 6.28)))
            light(.init(kind: .ring, color: warm[0], origin: CGPoint(x: x, y: y - 12 * scale),
                        velocity: .zero, delay: delay + 0.16, life: 1.0, size: range(45, 72) * scale))
        }
        for _ in 0..<count(60) {
            light(.init(kind: .spark, color: pick(warm),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.2, 0.85)),
                        velocity: CGVector(dx: range(-16, 16) * scale, dy: -range(35, 95) * scale),
                        drag: 1.1, delay: range(0.1, 2.0), life: range(0.8, 1.5),
                        size: range(1.6, 3.2) * scale, twinkle: true))
        }
        // Bhupali-raga serene Indian pentatonic motif (C5-D5-E5-G5-A5-C6) + warm lamp-ignition pulses!
        cue(.padSwell, at: 0.1, intensity: 0.42, x: width / 2, pitch: 0.78)
        motif([(0.16, 1.189, 0.46), (0.44, 1.335, 0.48), (0.72, 1.498, 0.52),
               (1.02, 1.782, 0.54), (1.34, 2.0, 0.56), (1.72, 2.378, 0.60)])
        cue(.windChime, at: 1.5, intensity: 0.48, x: width / 2, pitch: 1.08)
        haptic(.tap, at: 0.16, intensity: 0.24, sharpness: 0.72, duration: 0.03)
        haptic(.tap, at: 0.44, intensity: 0.26, sharpness: 0.72, duration: 0.03)
        haptic(.tap, at: 0.72, intensity: 0.28, sharpness: 0.72, duration: 0.03)
        haptic(.pulse, at: 1.34, intensity: 0.24, sharpness: 0.18, duration: 0.45)
    }

    /// `full_moon`: purely drawn luminous cratered harvest moon orb rising smoothly behind drifting silver clouds,
    /// lunar corona & starfield, serene moonbeam melody, and gentle nocturnal-tide pulse haptics.
    mutating func fullMoon() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.68
        script.backdropColor = Color(red: 0.03, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.34)
        let lunar = [Color(red: 1, green: 0.93, blue: 0.68), Color(red: 0.85, green: 0.90, blue: 1), .white]
        vignette(at: 0.1, color: lunar[1], strength: 0.2, life: 3.5)

        back(.init(kind: .glow, color: lunar[0], origin: center, velocity: .zero, delay: 0.1, life: 3.5, size: 215 * scale))
        back(.init(kind: .arc, color: lunar[0], origin: CGPoint(x: center.x, y: center.y + 8 * scale), velocity: .zero,
                   delay: 0.25, life: 3.2, size: 175 * scale, trail: 0.14))
        back(.init(kind: .ray, color: lunar[0], origin: center, velocity: .zero, delay: 0.2, life: 3.3,
                   size: 255 * scale, trail: 10, spin: 0.08, phase: range(0, 6.28)))
        // Purely drawn cratered luminous harvest moon (.orb trail: 0) with silky spring rise!
        front(.init(kind: .orb, color: lunar[0], origin: CGPoint(x: center.x, y: center.y + 86 * scale),
                    velocity: .zero, delay: 0, life: 3.55, size: 56 * scale, trail: 0,
                    motion: .spring(target: center, stiffness: 3.8, damping: 2.9)))
        for _ in 0..<count(16) {
            let y = center.y + range(-40, 120) * scale
            front(.init(kind: .smoke, color: Color(red: 0.76, green: 0.82, blue: 0.96).opacity(0.68),
                        origin: CGPoint(x: -60 * scale, y: y),
                        velocity: CGVector(dx: range(65, 130) * scale, dy: range(-5, 5) * scale),
                        delay: range(0, 1.2), life: range(2.4, 3.2), size: range(65, 110) * scale))
        }
        for _ in 0..<count(52) {
            light(.init(kind: .star, color: pick(lunar),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.82)),
                        velocity: .zero, delay: range(0.15, 2.2), life: range(0.8, 1.5),
                        size: range(3.5, 8.5) * scale, spin: range(-1.8, 1.8), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.36, x: width / 2, pitch: 0.84)
        cue(.padSwell, at: 0.18, intensity: 0.44, x: center.x, pitch: 0.749)
        // Serene silver moonlight motif (D5-F#5-A5-C#6-A5-F#5).
        motif([(0.34, 1.335, 0.44), (0.76, 1.682, 0.46), (1.20, 2.0, 0.48),
               (1.66, 2.52, 0.50), (2.14, 2.0, 0.44), (2.60, 1.682, 0.40)])
        haptic(.pulse, at: 0.45, intensity: 0.2, sharpness: 0.1, duration: 0.55)
        haptic(.pulse, at: 1.7, intensity: 0.18, sharpness: 0.1, duration: 0.58)
    }

    // MARK: - Love & Romance (4)

    /// `cupid_arrow`: a drawn golden arrow stroke arcs along a cubic Bezier to pierce a beating ruby heart at center,
    /// bursting into mini hearts, rose sparks, playful kiss-pop, warm heartbeat, and arrow-strike haptic thud!
    mutating func cupidArrow() {
        script.acousticSpace = .intimate
        script.glyphs = ["💘"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let strike = 0.54
        let rose = [Color(red: 1, green: 0.22, blue: 0.46), Color(red: 1, green: 0.48, blue: 0.66),
                    Color(red: 1, green: 0.84, blue: 0.36), .white]
        vignette(at: strike - 0.06, color: rose[0], strength: 0.24, life: 2.5)

        // Pre-existing beating ruby heart awaiting Cupid's shot!
        front(.init(kind: .heart, color: rose[0], origin: center, velocity: .zero, delay: 0.02, life: strike + 0.04,
                    size: 72 * scale, beats: [0.16]))

        let start = CGPoint(x: -40 * scale, y: height * 0.74)
        let c1 = CGPoint(x: width * 0.18, y: height * 0.26)
        let c2 = CGPoint(x: width * 0.38, y: height * 0.32)
        var arrowPts: [CGPoint] = []
        for step in 0...16 {
            let t = Double(step) / 16.0
            let mt = 1 - t
            let x = mt * mt * mt * start.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * center.x
            let y = mt * mt * mt * start.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * center.y
            arrowPts.append(CGPoint(x: x, y: y))
        }
        stroke(points: arrowPts, color: rose[2], delay: 0, life: strike + 0.28, width: 4.2 * scale, segment: 0.38, twinkle: true, additive: true)
        light(.init(kind: .comet, color: rose[2], origin: start, velocity: .zero, delay: 0, life: strike + 0.04,
                    size: 5.5 * scale, trail: 0.16, motion: .bezier(control1: c1, control2: c2, target: center)))

        // Impact: pierced heart blooms into swirling hearts & golden sparks!
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: strike - 0.02, life: 2.35,
                    size: 114 * scale, trail: 0, beats: [0.05, 0.44, 0.84]))
        light(.init(kind: .flash, color: rose[0], origin: center, velocity: .zero, delay: strike, life: 0.36, size: 165 * scale))
        light(.init(kind: .ring, color: rose[0], origin: center, velocity: .zero, delay: strike, life: 0.78, size: 220 * scale))
        for _ in 0..<count(38) {
            let angle = range(0, 2 * .pi), speed = range(90, 315) * scale
            front(.init(kind: .heart, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                        gravity: 160 * scale, drag: 1.5, delay: strike + range(0, 0.16), life: range(1.3, 2.1),
                        size: range(14, 28) * scale, twinkle: true, sway: range(6, 14) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(40) {
            let angle = range(0, 2 * .pi), speed = range(110, 340) * scale
            light(.init(kind: .spark, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: strike + range(0, 0.1), life: range(0.6, 1.1),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.swoosh, at: 0.04, intensity: 0.82, x: width * 0.2, pitch: 1.32)
        cue(.kissPop, at: strike, intensity: 0.85, x: center.x, pitch: 1.12)
        cue(.sparklePing, at: strike + 0.06, intensity: 0.72, x: center.x, pitch: 1.3)
        cue(.heartbeat, at: strike + 0.38, intensity: 0.74, x: center.x, pitch: 0.96)
        haptic(.thud, at: strike, intensity: 0.82, sharpness: 0.82, duration: 0.12)
        haptic(.pulse, at: strike + 0.38, intensity: 0.44, sharpness: 0.22, duration: 0.16)
        haptic(.pulse, at: strike + 0.56, intensity: 0.32, sharpness: 0.18, duration: 0.14)
    }

    /// `blush`: shy rosy edge warmth, twin glowing cheek halos & pastel bokeh, gently swaying smile with fluttering
    /// hearts, coy 4-note acoustic motif, and delicate bashful double-pulse haptics.
    mutating func blush() {
        script.acousticSpace = .intimate
        script.glyphs = ["😊"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let pink = [Color(red: 1, green: 0.44, blue: 0.62), Color(red: 1, green: 0.62, blue: 0.76),
                    Color(red: 1, green: 0.80, blue: 0.86)]
        vignette(at: 0.1, color: pink[0], strength: 0.28, life: 3.1)

        for side in [-1.0, 1.0] {
            back(.init(kind: .glow, color: pink[0],
                       origin: CGPoint(x: center.x + side * width * 0.28, y: center.y + 28 * scale),
                       velocity: .zero, delay: 0.1, life: 3.1, size: 170 * scale))
        }
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(pink),
                       origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.22, 0.8)),
                       velocity: CGVector(dx: range(-5, 5) * scale, dy: -range(8, 18) * scale),
                       delay: range(0.15, 1.0), life: range(2.0, 2.8), size: range(15, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 2.9,
                    size: 108 * scale, trail: 0, sway: 6 * scale, swayRate: 2.2, phase: 0, beats: [0.42, 1.25]))
        for _ in 0..<count(30) {
            front(.init(kind: .heart, color: pick(pink),
                        origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.35, 0.78)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: -range(45, 110) * scale),
                        drag: 0.7, delay: range(0.1, 1.5), life: range(1.4, 2.2),
                        size: range(12, 24) * scale, twinkle: true, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(10, 22) * scale, frequency: range(2.2, 3.8))))
        }
        for _ in 0..<count(36) {
            light(.init(kind: .star, color: pick(pink + [.white]),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.18, 0.75)),
                        velocity: .zero, delay: range(0.15, 2.0), life: range(0.7, 1.2),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        // Coy shy fluttering 4-note motif (E5-G#5-B5-A5) + delicate bashful double-pulse haptics!
        motif([(0.18, 1.498, 0.44), (0.48, 1.888, 0.48), (0.82, 2.245, 0.50), (1.22, 2.0, 0.46)])
        cue(.shimmer, at: 0.65, intensity: 0.44, x: width * 0.4, pitch: 1.18)
        haptic(.pulse, at: 0.42, intensity: 0.24, sharpness: 0.2, duration: 0.22)
        haptic(.pulse, at: 1.25, intensity: 0.22, sharpness: 0.2, duration: 0.24)
    }

    /// `red_thread`: purely drawn legend of fate — two glowing crimson calligraphic silk threads weave from opposite
    /// edges to intertwine at center in a golden-ruby heart knot bloom, scored by tender squeeze & fate-knot haptics.
    mutating func redThread() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.10, green: 0.02, blue: 0.05)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let crimson = [Color(red: 0.96, green: 0.16, blue: 0.28), Color(red: 1, green: 0.42, blue: 0.52),
                       Color(red: 1, green: 0.84, blue: 0.46)]
        let meet = 0.82
        vignette(at: 0.12, color: crimson[0], strength: 0.26, life: 3.1)

        // Two glowing crimson silk threads weaving from left & right edges and tying together at center!
        for side in [-1.0, 1.0] {
            var pts: [CGPoint] = []
            for step in 0...18 {
                let u = Double(step) / 18.0
                let x = (side < 0 ? -20 * scale : width + 20 * scale) + (center.x - (side < 0 ? -20 * scale : width + 20 * scale)) * u
                let y = center.y + sin(u * .pi * 2.5) * 44 * scale * side * (1 - u * 0.55)
                pts.append(CGPoint(x: x, y: y))
            }
            // Add a small infinity loop right at center as the fate knot!
            for loop in 1...10 {
                let a = Double(loop) / 10.0 * 2 * .pi
                pts.append(CGPoint(x: center.x + sin(a) * 26 * scale * side,
                                   y: center.y + sin(2 * a) * 14 * scale))
            }
            stroke(points: pts, color: crimson[side < 0 ? 0 : 1], delay: 0.04, life: 3.1,
                   width: 4.0 * scale, segment: 0, twinkle: true, additive: true)
        }
        back(.init(kind: .glow, color: crimson[0], origin: center, velocity: .zero, delay: meet - 0.12, life: 2.4, size: 195 * scale))
        front(.init(kind: .heart, color: crimson[0], origin: center, velocity: .zero, delay: meet, life: 2.2,
                    size: 56 * scale, beats: [0.05, 0.55]))
        light(.init(kind: .flash, color: crimson[2], origin: center, velocity: .zero, delay: meet, life: 0.42, size: 165 * scale))
        light(.init(kind: .ring, color: crimson[0], origin: center, velocity: .zero, delay: meet, life: 0.95, size: 225 * scale))
        for _ in 0..<count(48) {
            let fromLeft = chance(0.5)
            let start = CGPoint(x: fromLeft ? -range(10, 45) * scale : width + range(10, 45) * scale,
                                y: center.y + range(-95, 95) * scale)
            light(.init(kind: .spark, color: pick(crimson), origin: start, velocity: .zero,
                        delay: range(0.05, meet - 0.12), life: range(0.75, 1.25),
                        size: range(2, 3.6) * scale, trail: 0.08, twinkle: true,
                        motion: .homing(target: center, arcHeight: range(-55, 55) * scale)))
        }
        cue(.swoosh, at: 0.06, intensity: 0.56, x: width * 0.2, pitch: 0.92)
        cue(.swoosh, at: 0.1, intensity: 0.56, x: width * 0.8, pitch: 1.06)
        cue(.squeeze, at: meet, intensity: 0.8, x: center.x, pitch: 0.96)
        motif([(meet + 0.06, 1.335, 0.48), (meet + 0.30, 1.498, 0.52), (meet + 0.56, 1.782, 0.56), (meet + 0.88, 2.0, 0.52)], x: center.x)
        haptic(.swell, at: 0.1, intensity: 0.34, sharpness: 0.22, duration: 0.68)
        haptic(.pulse, at: meet, intensity: 0.56, sharpness: 0.35, duration: 0.38)
    }

    /// `slow_dance`: romantic ballroom — twin sweeping stage spotlights, figure-8 waltzing dancers, warm bokeh,
    /// additive golden music notes, an authentic 3/4 waltz rhythm motif, and gentle 3/4 waltz-step haptics!
    mutating func slowDance() {
        script.acousticSpace = .cathedral
        script.glyphs = ["💃", "🕺"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.64
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let warm = [Color(red: 1, green: 0.78, blue: 0.42), Color(red: 1, green: 0.52, blue: 0.72),
                    Color(red: 0.74, green: 0.66, blue: 1)]

        back(.init(kind: .beam, color: warm[0], origin: CGPoint(x: width * 0.24, y: -10 * scale), velocity: .zero,
                   delay: 0.05, life: 3.5, size: height * 0.88, trail: 0.24, spin: 0.12, phase: 1.38))
        back(.init(kind: .beam, color: warm[1], origin: CGPoint(x: width * 0.76, y: -10 * scale), velocity: .zero,
                   delay: 0.15, life: 3.4, size: height * 0.88, trail: 0.24, spin: -0.12, phase: 1.76))
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(warm),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.1, 1.0), life: range(2.3, 3.2), size: range(16, 32) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for index in 0..<2 {
            let phase = Double(index) * .pi
            let waltz = EffectScript.Particle.Motion.figureEight(center: center, radiusX: 64 * scale, radiusY: 28 * scale, rate: 1.85)
            back(.init(kind: .glow, color: warm[index], origin: center, velocity: .zero, delay: 0.1, life: 3.3,
                       size: 92 * scale, phase: phase, motion: waltz))
            front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.1, life: 3.3,
                        size: 76 * scale, trail: Double(index), phase: phase, motion: waltz))
        }
        for _ in 0..<count(16) {
            light(.init(kind: .note, color: pick(warm),
                        origin: CGPoint(x: center.x + range(-110, 110) * scale, y: center.y + range(-40, 80) * scale),
                        velocity: CGVector(dx: range(-14, 14) * scale, dy: -range(38, 80) * scale),
                        drag: 0.5, delay: range(0.2, 2.0), life: range(1.3, 2.0),
                        size: range(12, 19) * scale, sway: range(8, 16) * scale, swayRate: range(1.8, 2.8), phase: range(0, 6.28)))
        }
        for _ in 0..<count(42) {
            light(.init(kind: .star, color: pick(warm + [.white]),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.1, 0.85)),
                        velocity: CGVector(dx: 0, dy: -range(10, 28) * scale),
                        delay: range(0.1, 2.2), life: range(0.9, 1.5),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        // Authentic 3/4 waltz rhythm (ONE-two-three, ONE-two-three) + warm pad + gentle waltz haptics!
        cue(.padSwell, at: 0.1, intensity: 0.42, x: center.x, pitch: 0.794)
        motif([(0.16, 0.794, 0.52), (0.50, 1.189, 0.36), (0.84, 1.498, 0.36),
               (1.18, 0.891, 0.52), (1.52, 1.335, 0.38), (1.86, 1.782, 0.38),
               (2.20, 1.0, 0.50), (2.54, 1.498, 0.36)], x: center.x)
        haptic(.pulse, at: 0.16, intensity: 0.32, sharpness: 0.16, duration: 0.24)
        haptic(.pulse, at: 1.18, intensity: 0.32, sharpness: 0.16, duration: 0.24)
        haptic(.pulse, at: 2.20, intensity: 0.28, sharpness: 0.16, duration: 0.24)
    }

    // MARK: - Fun (4)

    /// `mic_drop`: stage spotlight locks on as a spinning mic drops & bounces with a crisp metallic floor clink,
    /// seismic bass drop, 15pt shake, twin elliptical shockwaves, roaring applause, and heavyweight thud haptics.
    mutating func micDrop() {
        script.acousticSpace = .studio
        script.glyphs = ["🎤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.5
        script.backdropColor = Color(red: 0.04, green: 0.04, blue: 0.09)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let floorY = height * 0.72
        let impact = 0.50
        let stageColors = [Color(red: 0.36, green: 0.84, blue: 1), Color(red: 0.82, green: 0.44, blue: 1), .white]

        back(.init(kind: .beam, color: stageColors[0], origin: CGPoint(x: center.x, y: -12 * scale), velocity: .zero,
                   delay: 0, life: 2.8, size: height * 0.92, trail: 0.28, spin: 0.03, phase: .pi / 2))
        let dropDist = floorY - (height * 0.20)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: height * 0.20),
                    velocity: CGVector(dx: 16 * scale, dy: 0), gravity: 2 * dropDist / (impact * impact),
                    delay: 0, life: 2.4, size: 96 * scale, trail: 0, spin: 3.6,
                    motion: .bounce(floorY: floorY, restitution: 0.42)))
        light(.init(kind: .ring, color: stageColors[0], origin: CGPoint(x: center.x, y: floorY), velocity: .zero,
                    delay: impact, life: 0.72, size: 235 * scale, flip: 0.35))
        light(.init(kind: .ring, color: stageColors[1], origin: CGPoint(x: center.x, y: floorY), velocity: .zero,
                    delay: impact + 0.12, life: 0.72, size: 295 * scale, flip: 0.35))
        flash(at: impact, color: stageColors[0], strength: 0.3, life: 0.22)
        shake(at: impact, amplitude: 15, life: 0.44, frequency: 32)
        for _ in 0..<count(58) {
            let angle = range(-.pi, 0), speed = range(120, 390) * scale
            light(.init(kind: .spark, color: pick(stageColors), origin: CGPoint(x: center.x, y: floorY),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 340 * scale, drag: 1.5, delay: impact + range(0, 0.08), life: range(0.7, 1.3),
                        size: range(2, 4) * scale, trail: 0.05, twinkle: true))
        }
        cue(.swoosh, at: 0.08, intensity: 0.56, x: center.x, pitch: 0.85)
        cue(.bassDrop, at: impact, intensity: 1.0, x: center.x, pitch: 0.82)
        cue(.clink, at: impact + 0.42, intensity: 0.55, x: center.x, pitch: 0.72)
        cue(.applause, at: impact + 0.56, intensity: 0.84, x: center.x, pitch: 1.02)
        haptic(.thud, at: impact, intensity: 1.0, sharpness: 0.45, duration: 0.22)
        haptic(.tap, at: impact + 0.42, intensity: 0.48, sharpness: 0.72, duration: 0.05)
    }

    /// `chefs_kiss`: refined culinary perfection — authentic `kissPop` ("muah!"), radiating golden additive diamond
    /// shards, warm bokeh, rosy hearts, fine-dining harp/celesta flourish, and crisp kiss-pop haptic tap!
    mutating func chefsKiss() {
        script.acousticSpace = .intimate
        script.glyphs = ["🤌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let kiss = 0.45
        let gold = [Color(red: 1, green: 0.86, blue: 0.32), Color(red: 1, green: 0.46, blue: 0.66), .white]
        vignette(at: kiss - 0.05, color: gold[0], strength: 0.2, life: 2.3)

        back(.init(kind: .glow, color: gold[0], origin: center, velocity: .zero, delay: 0.1, life: 2.4, size: 150 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.5,
                    size: 110 * scale, trail: 0, beats: [kiss, kiss + 0.4]))
        light(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: kiss, life: 0.68, size: 190 * scale))
        for _ in 0..<count(30) {
            let angle = range(-2.6, -0.5), speed = range(140, 360) * scale
            light(.init(kind: .star, color: pick(gold), origin: CGPoint(x: center.x, y: center.y - 20 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 160 * scale, drag: 1.6, delay: kiss + range(0, 0.25), life: range(0.9, 1.5),
                        size: range(5, 11) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(16) {
            let angle = range(-2.5, -0.6), speed = range(150, 320) * scale
            light(.init(kind: .shard, color: pick(gold), origin: CGPoint(x: center.x, y: center.y - 20 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 120 * scale, drag: 1.8, delay: kiss + range(0.02, 0.2), life: range(0.8, 1.3),
                        size: range(6, 11) * scale, spin: range(-5, 5), phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            let angle = range(-2.4, -0.7), speed = range(110, 260) * scale
            front(.init(kind: .heart, color: gold[1], origin: CGPoint(x: center.x, y: center.y - 20 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 90 * scale, drag: 1.5, delay: kiss + range(0.05, 0.35), life: range(1.1, 1.7),
                        size: range(14, 24) * scale, sway: range(5, 12) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.kissPop, at: kiss, intensity: 0.92, x: center.x, pitch: 1.08)
        cue(.sparklePing, at: kiss + 0.1, intensity: 0.72, x: center.x, pitch: 1.45)
        motif([(kiss + 0.16, 1.498, 0.44), (kiss + 0.28, 1.782, 0.48), (kiss + 0.42, 2.245, 0.52), (kiss + 0.58, 2.378, 0.56)], x: center.x)
        haptic(.tap, at: kiss, intensity: 0.62, sharpness: 0.88, duration: 0.04)
        haptic(.tap, at: kiss + 0.42, intensity: 0.32, sharpness: 0.92, duration: 0.03)
    }

    /// `ninja_vanish`: instant smoke-bomb vanish — poised ninja detonates a billowing volumetric cloud with razor-sharp
    /// silver blade slash strokes and spinning additive shuriken shards, crisp bang + swoosh, and razor haptics.
    mutating func ninjaVanish() {
        script.acousticSpace = .studio
        script.glyphs = ["🥷"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.05, green: 0.06, blue: 0.10)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let poof = 0.42
        let silver = [Color(white: 0.88), Color(red: 0.65, green: 0.78, blue: 0.96), .white]

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: poof + 0.03,
                    size: 108 * scale, trail: 0))
        flash(at: poof, color: .white, strength: 0.4, life: 0.16)
        shake(at: poof, amplitude: 9, life: 0.28, frequency: 36)
        // Twin razor-sharp silver katana slash strokes crossing at poof!
        stroke(points: [CGPoint(x: center.x - 135 * scale, y: center.y + 75 * scale),
                        CGPoint(x: center.x + 135 * scale, y: center.y - 75 * scale)],
               color: .white, delay: poof, life: 0.42, width: 4.0 * scale, segment: 0.38, twinkle: false, additive: true)
        stroke(points: [CGPoint(x: center.x + 125 * scale, y: center.y + 70 * scale),
                        CGPoint(x: center.x - 125 * scale, y: center.y - 70 * scale)],
               color: silver[1], delay: poof + 0.05, life: 0.42, width: 3.4 * scale, segment: 0.38, twinkle: false, additive: true)

        for _ in 0..<count(34) {
            let angle = range(0, 2 * .pi), speed = range(70, 260) * scale
            back(.init(kind: .smoke, color: Color(white: range(0.55, 0.85)), origin: center,
                       velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35 * scale),
                       drag: 1.3, delay: poof + range(0, 0.14), life: range(1.4, 2.2), size: range(52, 96) * scale))
        }
        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(260, 560) * scale
            light(.init(kind: .shard, color: pick(silver), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: poof + range(0, 0.06), life: range(0.45, 0.8),
                        size: range(6, 11) * scale, spin: range(-14, 14), phase: range(0, 6.28)))
        }
        for _ in 0..<count(30) {
            let angle = range(0, 2 * .pi), speed = range(220, 520) * scale
            light(.init(kind: .spark, color: pick(silver), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.2, delay: poof + range(0, 0.1), life: range(0.45, 0.85),
                        size: range(2, 3.6) * scale, trail: 0.07, twinkle: true))
        }
        cue(.bang, at: poof, intensity: 0.92, x: center.x, pitch: 1.18)
        cue(.swoosh, at: poof + 0.08, intensity: 0.85, x: width * 0.65, pitch: 1.55)
        cue(.breeze, at: poof + 0.3, intensity: 0.45, x: center.x, pitch: 1.12)
        haptic(.thud, at: poof, intensity: 0.9, sharpness: 0.88, duration: 0.12)
        haptic(.flutter, at: poof + 0.12, intensity: 0.4, sharpness: 0.95, duration: 0.28)
    }

    /// `red_alert`: urgent crimson perimeter vignette, three counter-rotating siren beams, strobe flashes, shakes,
    /// pitch-stepped dual siren wails, electric zap, and urgent alarm-pulse haptics!
    mutating func redAlert() {
        script.acousticSpace = .studio
        script.glyphs = ["🚨"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.14, green: 0.02, blue: 0.03)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let crimson = Color(red: 1, green: 0.14, blue: 0.2)
        let amber = Color(red: 1, green: 0.62, blue: 0.12)

        back(.init(kind: .beam, color: crimson, origin: center, velocity: .zero, delay: 0, life: 2.8,
                   size: height * 0.78, trail: 0.34, spin: 3.2, phase: 0))
        back(.init(kind: .beam, color: crimson, origin: center, velocity: .zero, delay: 0, life: 2.8,
                   size: height * 0.78, trail: 0.34, spin: 3.2, phase: .pi))
        back(.init(kind: .beam, color: amber, origin: center, velocity: .zero, delay: 0.08, life: 2.7,
                   size: height * 0.66, trail: 0.26, spin: -2.4, phase: .pi / 2))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.75,
                    size: 112 * scale, trail: 0, beats: [0.2, 0.85, 1.5, 2.15]))
        for beat in [0.15, 0.85, 1.55] {
            flash(at: beat, color: crimson, strength: 0.32, life: 0.28)
            vignette(at: beat, color: crimson, strength: 0.45, life: 0.55)
            light(.init(kind: .ring, color: crimson, origin: center, velocity: .zero, delay: beat, life: 0.65, size: 245 * scale))
            haptic(.thud, at: beat, intensity: 0.84, sharpness: 0.72, duration: 0.18)
        }
        shake(at: 0.15, amplitude: 8, life: 0.32, frequency: 30)
        shake(at: 0.85, amplitude: 7, life: 0.28, frequency: 30)
        for _ in 0..<count(44) {
            let angle = range(0, 2 * .pi), speed = range(120, 340) * scale
            light(.init(kind: .spark, color: pick([crimson, amber, .white]), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 1.8, delay: range(0.15, 2.0), life: range(0.5, 0.9),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.siren, at: 0.05, intensity: 0.86, x: center.x, pitch: 1.0)
        cue(.zap, at: 0.15, intensity: 0.7, x: center.x, pitch: 1.15)
        cue(.bang, at: 0.85, intensity: 0.66, x: center.x, pitch: 0.95)
        cue(.siren, at: 1.3, intensity: 0.78, x: center.x, pitch: 1.22)
    }

    // MARK: - Mood (4)

    /// `music_vibe`: neon club groove — glowing additive musical notes riding sine waves, pulsing equalizer rings,
    /// neon bokeh, authentic `discoBeat` rhythm + funky synth plucks, and beat-locked haptic groove taps!
    mutating func musicVibe() {
        script.acousticSpace = .studio
        script.glyphs = ["🎵", "🎶"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.5
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let neon = [Color(red: 0.22, green: 0.86, blue: 1), Color(red: 0.98, green: 0.34, blue: 0.78),
                    Color(red: 0.64, green: 0.42, blue: 1), Color(red: 0.32, green: 0.96, blue: 0.68)]
        vignette(at: 0.12, color: neon[1], strength: 0.24, life: 3.0)

        let beatDur = 60.0 / 122.0
        for step in 0..<5 {
            let beat = 0.16 + Double(step) * beatDur
            light(.init(kind: .ring, color: neon[step % neon.count], origin: center, velocity: .zero,
                        delay: beat, life: 0.72, size: 235 * scale))
            haptic(.tap, at: beat, intensity: step % 2 == 0 ? 0.62 : 0.44, sharpness: 0.55, duration: 0.05)
        }
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(neon),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.85)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(12, 24) * scale),
                       delay: range(0.1, 1.0), life: range(2.0, 2.9), size: range(15, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<max(8, count(14)) {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height + range(10, 75) * scale),
                        velocity: CGVector(dx: range(-16, 16) * scale, dy: -height * range(0.28, 0.42)),
                        delay: range(0, 1.3), life: range(2.0, 2.9), size: range(34, 54) * scale,
                        trail: chance(0.5) ? 0 : 1, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(18, 34) * scale, frequency: range(2.6, 4.4))))
        }
        for _ in 0..<count(26) {
            light(.init(kind: .note, color: pick(neon),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.55, 0.98)),
                        velocity: CGVector(dx: range(-18, 18) * scale, dy: -range(95, 190) * scale),
                        drag: 0.5, delay: range(0.05, 1.6), life: range(1.3, 2.2),
                        size: range(13, 20) * scale, phase: range(0, 6.28),
                        motion: .wave(amplitude: range(14, 28) * scale, frequency: range(2.4, 4.0))))
        }
        for _ in 0..<count(42) {
            light(.init(kind: .spark, color: pick(neon),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.2, 0.9)),
                        velocity: CGVector(dx: range(-24, 24) * scale, dy: -range(45, 120) * scale),
                        drag: 1.0, delay: range(0.1, 2.0), life: range(0.7, 1.3),
                        size: range(2, 3.8) * scale, twinkle: true))
        }
        cue(.discoBeat, at: 0.16, intensity: 0.82, x: center.x, pitch: 1.0)
        // Funky syncopated synth-pluck bass/melody line!
        motif([(0.40, 1.189, 0.48), (0.65, 1.414, 0.52), (1.02, 1.587, 0.54),
               (1.38, 1.782, 0.56), (1.76, 2.119, 0.58)], x: center.x)
        cue(.sparklePing, at: 1.95, intensity: 0.5, x: center.x, pitch: 1.32)
    }

    /// `zen_lotus`: meditative temple sanctuary — resonant singing-bowl gong + warm pad swell, breathing lotus over
    /// elliptical water ripples, serene teal bokeh, and calm meditative slow-breath pulse haptics.
    mutating func zenLotus() {
        script.acousticSpace = .cathedral
        script.glyphs = ["🪷"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.48
        script.backdropColor = Color(red: 0.03, green: 0.10, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let zen = [Color(red: 0.42, green: 0.88, blue: 0.84), Color(red: 1, green: 0.66, blue: 0.82),
                   Color(red: 0.78, green: 0.74, blue: 1)]
        vignette(at: 0.1, color: zen[0], strength: 0.24, life: 3.5)

        back(.init(kind: .glow, color: zen[0], origin: center, velocity: .zero, delay: 0.1, life: 3.4, size: 195 * scale))
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(zen),
                       origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.18, 0.84)),
                       velocity: CGVector(dx: range(-4, 4) * scale, dy: -range(6, 14) * scale),
                       delay: range(0.15, 1.0), life: range(2.3, 3.1), size: range(15, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.1, life: 3.3,
                    size: 108 * scale, trail: 0, swayRate: 1.4, bob: 9 * scale))
        for index in 0..<5 {
            light(.init(kind: .ring, color: zen[index % zen.count], origin: CGPoint(x: center.x, y: center.y + 30 * scale),
                        velocity: .zero, delay: 0.2 + Double(index) * 0.48, life: 1.55, size: 265 * scale, flip: 0.36))
        }
        for _ in 0..<count(40) {
            light(.init(kind: .spark, color: pick(zen + [.white]),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.22, 0.8)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: -range(16, 48) * scale),
                        drag: 0.6, delay: range(0.15, 2.2), life: range(1.0, 1.7),
                        size: range(1.6, 3.0) * scale, twinkle: true))
        }
        cue(.gong, at: 0.12, intensity: 0.52, x: center.x, pitch: 0.82)
        cue(.padSwell, at: 0.24, intensity: 0.42, x: center.x, pitch: 0.75)
        cue(.windChime, at: 0.95, intensity: 0.46, x: center.x, pitch: 0.95)
        cue(.crystalChoir, at: 1.55, intensity: 0.36, x: center.x, pitch: 1.0)
        haptic(.pulse, at: 0.2, intensity: 0.22, sharpness: 0.08, duration: 0.65)
        haptic(.pulse, at: 1.55, intensity: 0.2, sharpness: 0.08, duration: 0.65)
    }

    /// `recharge`: electric power-up — homing green currents + 5 glowing neon pixel charge bars filling upward ->
    /// accelerating power pulses -> full-charge supernova flash, ascending arcade + crisp lockClick, and rising swell -> thud!
    mutating func recharge() {
        script.acousticSpace = .studio
        script.glyphs = ["🔋"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.46
        script.backdropColor = Color(red: 0.02, green: 0.09, blue: 0.06)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let full = 1.45
        let volt = [Color(red: 0.18, green: 0.94, blue: 0.48), Color(red: 0.48, green: 1, blue: 0.72), .white]
        vignette(at: 0.1, color: volt[0], strength: 0.24, life: 2.8)

        back(.init(kind: .glow, color: volt[0], origin: center, velocity: .zero, delay: 0.1, life: 2.8, size: 175 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.85,
                    size: 110 * scale, trail: 0, beats: [0.45, 0.95, full]))
        // Five sequential glowing neon pixel charge bars lighting up bottom-to-top beside the battery!
        for bar in 0..<5 {
            let t = 0.18 + Double(bar) * 0.24
            let y = center.y + 44 * scale - Double(bar) * 22 * scale
            for side in [-1.0, 1.0] {
                light(.init(kind: .pixel, color: bar == 4 ? .white : volt[0],
                            origin: CGPoint(x: center.x + side * 66 * scale, y: y), velocity: .zero,
                            delay: t, life: 2.2 - t * 0.5, size: 12 * scale, trail: 0))
            }
            haptic(.tap, at: t, intensity: 0.26 + Double(bar) * 0.08, sharpness: 0.85, duration: 0.03)
        }
        for _ in 0..<count(58) {
            let x = center.x + range(-105, 105) * scale
            let startY = height * range(0.68, 0.98)
            light(.init(kind: .spark, color: pick(volt), origin: CGPoint(x: x, y: startY),
                        velocity: .zero, delay: range(0, full - 0.18), life: range(0.55, 0.88),
                        size: range(2, 3.8) * scale, trail: 0.08, twinkle: true,
                        motion: .homing(target: center, arcHeight: range(-45, 45) * scale)))
        }
        flash(at: full, color: volt[0], strength: 0.34, life: 0.26)
        light(.init(kind: .flash, color: volt[0], origin: center, velocity: .zero, delay: full, life: 0.38, size: 185 * scale))
        light(.init(kind: .ring, color: volt[0], origin: center, velocity: .zero, delay: full, life: 0.78, size: 240 * scale))
        light(.init(kind: .ring, color: volt[1], origin: center, velocity: .zero, delay: full + 0.14, life: 0.78, size: 295 * scale))

        cue(.zap, at: 0.22, intensity: 0.52, x: center.x, pitch: 0.9)
        cue(.zap, at: 0.72, intensity: 0.6, x: center.x, pitch: 1.18)
        cue(.arcade, at: 1.15, intensity: 0.62, x: center.x, pitch: 1.24)
        cue(.lockClick, at: full, intensity: 0.86, x: center.x, pitch: 1.2)
        cue(.sparklePing, at: full + 0.06, intensity: 0.82, x: center.x, pitch: 1.42)
        haptic(.swell, at: 0.9, intensity: 0.48, sharpness: 0.55, duration: 0.52)
        haptic(.thud, at: full, intensity: 0.88, sharpness: 0.85, duration: 0.14)
    }

    /// `sunset_glow`: purely drawn painterly golden-hour twilight (no flat emoji) — blazing horizon sun orb, coral/violet
    /// sky ribbons, warm bokeh & golden embers, wistful twilight pad & dusk motif, and slow warm fading pulse haptics.
    mutating func sunsetGlow() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.56
        script.backdropColor = Color(red: 0.18, green: 0.05, blue: 0.14)
        let horizon = CGPoint(x: width / 2, y: height * 0.56)
        let dusk = [Color(red: 1, green: 0.48, blue: 0.24), Color(red: 1, green: 0.32, blue: 0.52),
                    Color(red: 1, green: 0.80, blue: 0.34), Color(red: 0.62, green: 0.36, blue: 0.88)]
        vignette(at: 0.1, color: dusk[1], strength: 0.28, life: 3.5)

        back(.init(kind: .glow, color: dusk[0], origin: horizon, velocity: .zero, delay: 0.05, life: 3.5, size: 265 * scale))
        back(.init(kind: .arc, color: dusk[2], origin: CGPoint(x: horizon.x, y: horizon.y + 18 * scale), velocity: .zero,
                   delay: 0.12, life: 3.3, size: 215 * scale, trail: 0.18))
        back(.init(kind: .ray, color: dusk[2], origin: horizon, velocity: .zero, delay: 0.1, life: 3.4,
                   size: height * 0.82, trail: 12, spin: 0.06, phase: range(0, 6.28)))
        for index in 0..<3 {
            back(.init(kind: .ribbon, color: dusk[index], origin: CGPoint(x: width / 2, y: height * (0.26 + Double(index) * 0.14)),
                       velocity: .zero, delay: Double(index) * 0.15, life: 3.2,
                       size: 78 * scale, sway: 20 * scale, swayRate: 1.3, phase: Double(index) * 1.6))
        }
        // Purely drawn blazing horizon sun (.orb trail: 6) setting gently toward the horizon!
        front(.init(kind: .orb, color: dusk[2], origin: CGPoint(x: horizon.x, y: height * 0.44),
                    velocity: CGVector(dx: 0, dy: 26 * scale), delay: 0.05, life: 3.45, size: 54 * scale, trail: 6))
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(dusk),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.82)),
                       velocity: CGVector(dx: range(6, 18) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.15, 1.1), life: range(2.2, 3.0), size: range(16, 32) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(48) {
            light(.init(kind: .spark, color: pick(dusk),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.22, 0.85)),
                        velocity: CGVector(dx: range(15, 45) * scale, dy: -range(15, 48) * scale),
                        drag: 0.6, delay: range(0.1, 2.2), life: range(1.0, 1.8),
                        size: range(1.8, 3.4) * scale, twinkle: true))
        }
        cue(.breeze, at: 0.08, intensity: 0.36, x: width / 2, pitch: 0.84)
        cue(.padSwell, at: 0.16, intensity: 0.48, x: width / 2, pitch: 0.841)
        // Warm nostalgic sunset motif (A4-C#5-E5-F#5-E5-C#5).
        motif([(0.42, 1.0, 0.44), (0.82, 1.26, 0.46), (1.24, 1.498, 0.50),
               (1.68, 1.682, 0.48), (2.14, 1.498, 0.44), (2.60, 1.26, 0.38)])
        haptic(.pulse, at: 0.5, intensity: 0.22, sharpness: 0.12, duration: 0.52)
        haptic(.pulse, at: 1.7, intensity: 0.18, sharpness: 0.1, duration: 0.58)
    }
}
