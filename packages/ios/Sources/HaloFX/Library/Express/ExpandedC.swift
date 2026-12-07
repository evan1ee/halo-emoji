import SwiftUI

/// Expanded Express Pack 2 choreographies — Celebrate, Love & Romance, Fun, and Mood (16 effects).
extension EffectStage {
    // MARK: - Celebrate (4)

    /// `cheers`: two mugs swing in from opposite sides, clink at center with a golden flash, and send up foam bubbles and fizz.
    mutating func cheers() {
        script.glyphs = ["🍻", "🍺"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let clink = 0.42
        let gold = [Color(red: 1, green: 0.84, blue: 0.28), Color(red: 1, green: 0.94, blue: 0.68), .white]

        cue(.swoosh, at: 0.05, intensity: 0.65, x: width * 0.25)
        cue(.swoosh, at: 0.08, intensity: 0.65, x: width * 0.75)
        for side in [-1.0, 1.0] {
            let startX = center.x + side * width * 0.65
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: startX, y: center.y + 40 * scale),
                        velocity: CGVector(dx: -side * width * 0.65 * 5.2, dy: -40 * scale * 5.2), drag: 5.2,
                        delay: 0, life: clink + 0.06, size: 84 * scale, trail: 1, spin: -side * 0.6, phase: side * 0.3))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: clink, life: 2.2,
                    size: 112 * scale, trail: 0, beats: [0.02, 0.35]))
        light(.init(kind: .flash, color: gold[0], origin: center, velocity: .zero, delay: clink, life: 0.32, size: 150 * scale))
        front(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: clink, life: 0.65, size: 185 * scale))
        for _ in 0..<count(42) {
            let angle = range(0, 2 * .pi), speed = range(90, 320) * scale
            light(.init(kind: .spark, color: pick(gold), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 40 * scale),
                        gravity: 220 * scale, drag: 1.8, delay: clink + range(0, 0.1), life: range(0.7, 1.3),
                        size: range(2, 4) * scale, trail: 0.05, twinkle: true))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .bubble, color: pick(gold),
                        origin: CGPoint(x: center.x + range(-90, 90) * scale, y: center.y + range(0, 80) * scale),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -range(90, 210) * scale),
                        drag: 0.6, delay: clink + range(0.05, 0.9), life: range(1.1, 1.9),
                        size: range(8, 18) * scale, sway: range(6, 16) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.clink, at: clink, intensity: 1.0, x: center.x)
        cue(.fizz, at: clink + 0.1, intensity: 0.65, x: center.x)
    }

    /// `pinata`: a swinging piñata gets smashed with a comic impact burst and shake, showering candy and bright confetti.
    mutating func pinata() {
        script.glyphs = ["🪅", "🍬", "🍭"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.38)
        let smash = 0.62
        let fiesta = [Color(red: 1, green: 0.25, blue: 0.55), Color(red: 1, green: 0.78, blue: 0.12),
                      Color(red: 0.16, green: 0.84, blue: 0.72), Color(red: 0.58, green: 0.36, blue: 1)]

        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y - 30 * scale),
                    velocity: .zero, delay: 0, life: smash + 0.08, size: 108 * scale, trail: 0,
                    sway: 26 * scale, swayRate: 6.5, phase: 0.4, beats: [0.35]))
        front(.init(kind: .burst, color: fiesta[1], origin: center, velocity: .zero, delay: smash, life: 0.7,
                    size: 165 * scale, spin: 0.4, phase: range(0, 6.28)))
        front(.init(kind: .ring, color: fiesta[0], origin: center, velocity: .zero, delay: smash, life: 0.6, size: 210 * scale))
        flash(at: smash, color: .white, strength: 0.28, life: 0.2)
        shake(at: smash, amplitude: 11, life: 0.38, frequency: 30)

        for _ in 0..<count(18) {
            let angle = range(0, 2 * .pi), speed = range(120, 320) * scale
            front(.init(kind: .glyph, color: .white, origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 120 * scale),
                        gravity: height * 0.85, delay: smash + range(0, 0.12), life: range(1.6, 2.3),
                        size: range(26, 40) * scale, trail: chance(0.5) ? 1 : 2, spin: range(-5, 5), phase: range(0, 6.28),
                        motion: .bounce(floorY: height * 0.88, restitution: 0.50)))
        }
        for _ in 0..<count(80) {
            let angle = range(0, 2 * .pi), speed = range(140, 420) * scale
            confetti(at: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 110 * scale),
                     time: smash + range(0, 0.14), palette: fiesta, gravity: height * 0.48, drag: 1.8)
        }
        cue(.bang, at: smash, intensity: 0.95, x: center.x)
        cue(.cannon, at: smash + 0.08, intensity: 0.85, x: center.x)
        cue(.pop, at: smash + 0.28, intensity: 0.6, x: width * 0.35)
        cue(.pop, at: smash + 0.42, intensity: 0.6, x: width * 0.65)
    }

    /// `diwali_lamps`: warm dusk settles as glowing oil lamps float into view with flickering flame sparks and golden rings.
    mutating func diwaliLamps() {
        script.glyphs = ["🪔"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.09, green: 0.03, blue: 0.12)
        let warm = [Color(red: 1, green: 0.82, blue: 0.25), Color(red: 1, green: 0.52, blue: 0.16),
                    Color(red: 1, green: 0.94, blue: 0.62)]

        for index in 0..<max(7, count(14)) {
            let x = width * (0.12 + 0.76 * (Double(index % 5) / 4.0)) + range(-22, 22) * scale
            let y = height * range(0.24, 0.78)
            let delay = range(0, 0.9)
            let life = range(2.3, 3.1)
            back(.init(kind: .glow, color: pick(warm), origin: CGPoint(x: x, y: y - 10 * scale),
                       velocity: .zero, delay: delay, life: life, size: range(65, 110) * scale))
            front(.init(kind: .glyph, color: .white, origin: CGPoint(x: x, y: y + 24 * scale),
                        velocity: CGVector(dx: 0, dy: -24 * scale * 2.5), drag: 2.5, delay: delay, life: life,
                        size: range(42, 62) * scale, trail: 0, sway: range(4, 10) * scale, swayRate: range(1.4, 2.2),
                        phase: range(0, 6.28)))
            front(.init(kind: .ring, color: warm[0], origin: CGPoint(x: x, y: y - 12 * scale),
                        velocity: .zero, delay: delay + 0.2, life: 1.0, size: range(45, 75) * scale))
        }
        for _ in 0..<count(64) {
            light(.init(kind: .spark, color: pick(warm),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.2, 0.85)),
                        velocity: CGVector(dx: range(-16, 16) * scale, dy: -range(35, 95) * scale),
                        drag: 1.1, delay: range(0.1, 2.0), life: range(0.8, 1.5),
                        size: range(1.8, 3.4) * scale, twinkle: true))
        }
        cue(.shimmer, at: 0.1, intensity: 0.65, x: width * 0.5)
        cue(.chime, at: 0.55, intensity: 0.6, x: width * 0.35)
        cue(.chime, at: 1.15, intensity: 0.55, x: width * 0.65)
    }

    /// `full_moon`: a luminous harvest moon rises behind soft drifting clouds and shimmering golden stardust.
    mutating func fullMoon() {
        script.glyphs = ["🌕"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.66
        script.backdropColor = Color(red: 0.03, green: 0.05, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.34)
        let lunar = [Color(red: 1, green: 0.93, blue: 0.68), Color(red: 0.85, green: 0.90, blue: 1), .white]

        back(.init(kind: .glow, color: lunar[0], origin: center, velocity: .zero, delay: 0.1, life: 3.4, size: 190 * scale))
        back(.init(kind: .ray, color: lunar[0], origin: center, velocity: .zero, delay: 0.2, life: 3.2,
                   size: 240 * scale, trail: 10, spin: 0.08, phase: range(0, 6.28)))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: center.y + 90 * scale),
                    velocity: CGVector(dx: 0, dy: -90 * scale * 2.2), drag: 2.2, delay: 0, life: 3.5,
                    size: 118 * scale, trail: 0))
        for _ in 0..<count(14) {
            let y = center.y + range(-40, 120) * scale
            back(.init(kind: .smoke, color: Color(red: 0.76, green: 0.82, blue: 0.96),
                       origin: CGPoint(x: -60 * scale, y: y),
                       velocity: CGVector(dx: range(70, 140) * scale, dy: range(-6, 6) * scale),
                       delay: range(0, 1.2), life: range(2.4, 3.2), size: range(65, 110) * scale))
        }
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(lunar),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.08, 0.82)),
                        velocity: .zero, delay: range(0.15, 2.2), life: range(0.8, 1.4),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0.05, intensity: 0.45, x: width * 0.5)
        cue(.lullaby, at: 0.3, intensity: 0.6, x: width * 0.5)
        cue(.shimmer, at: 1.4, intensity: 0.45, x: width * 0.5)
    }

    // MARK: - Love & Romance (4)

    /// `cupid_arrow`: a golden arrow streaks diagonally across screen and pierces a pulsing heart into a shower of mini hearts.
    mutating func cupidArrow() {
        script.glyphs = ["💘"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let strike = 0.52
        let rose = [Color(red: 1, green: 0.22, blue: 0.46), Color(red: 1, green: 0.48, blue: 0.66),
                    Color(red: 1, green: 0.84, blue: 0.36), .white]

        light(.init(kind: .comet, color: rose[2], origin: CGPoint(x: -40 * scale, y: height * 0.72),
                    velocity: CGVector(dx: (center.x + 40 * scale) / strike, dy: (center.y - height * 0.72) / strike),
                    delay: 0, life: strike + 0.12, size: 5.5 * scale, trail: 0.14))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: strike - 0.05, life: 2.3,
                    size: 112 * scale, trail: 0, beats: [0.05, 0.42, 0.8]))
        light(.init(kind: .flash, color: rose[0], origin: center, velocity: .zero, delay: strike, life: 0.35, size: 150 * scale))
        front(.init(kind: .ring, color: rose[0], origin: center, velocity: .zero, delay: strike, life: 0.75, size: 210 * scale))
        for _ in 0..<count(34) {
            let angle = range(0, 2 * .pi), speed = range(90, 310) * scale
            front(.init(kind: .heart, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * scale),
                        gravity: 160 * scale, drag: 1.5, delay: strike + range(0, 0.16), life: range(1.3, 2.1),
                        size: range(14, 28) * scale, sway: range(6, 14) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(38) {
            let angle = range(0, 2 * .pi), speed = range(110, 340) * scale
            light(.init(kind: .spark, color: pick(rose), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.0, delay: strike + range(0, 0.1), life: range(0.6, 1.1),
                        size: range(2, 3.8) * scale, trail: 0.05, twinkle: true))
        }
        cue(.swoosh, at: 0.04, intensity: 0.8, x: width * 0.2)
        cue(.pop, at: strike, intensity: 0.9, x: center.x)
        cue(.heartbeat, at: strike + 0.35, intensity: 0.7, x: center.x)
    }

    /// `blush`: soft rose-pink cheek glows bloom on left and right edges with floating sparkles and shy little hearts.
    mutating func blush() {
        script.glyphs = ["😊"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let pink = [Color(red: 1, green: 0.44, blue: 0.62), Color(red: 1, green: 0.62, blue: 0.76),
                    Color(red: 1, green: 0.80, blue: 0.86)]

        for side in [-1.0, 1.0] {
            back(.init(kind: .glow, color: pink[0],
                       origin: CGPoint(x: center.x + side * width * 0.28, y: center.y + 30 * scale),
                       velocity: .zero, delay: 0.1, life: 3.0, size: 155 * scale))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.08, life: 2.8,
                    size: 108 * scale, trail: 0, sway: 6 * scale, swayRate: 2.2, phase: 0, beats: [0.4, 1.2]))
        for _ in 0..<count(28) {
            front(.init(kind: .heart, color: pick(pink),
                        origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.35, 0.78)),
                        velocity: CGVector(dx: range(-15, 15) * scale, dy: -range(45, 110) * scale),
                        drag: 0.7, delay: range(0.1, 1.5), life: range(1.4, 2.2),
                        size: range(12, 24) * scale, sway: range(8, 18) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(36) {
            front(.init(kind: .star, color: pick(pink + [.white]),
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.18, 0.75)),
                        velocity: .zero, delay: range(0.15, 2.0), life: range(0.7, 1.2),
                        size: range(4, 9) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.12, intensity: 0.55, x: center.x)
        cue(.chime, at: 0.6, intensity: 0.5, x: width * 0.38)
        cue(.chime, at: 1.1, intensity: 0.45, x: width * 0.62)
    }

    /// `red_thread`: twin crimson ribbons weave across screen, meet in a warm center knot flash, and lift upward in hearts.
    mutating func redThread() {
        script.glyphs = ["🪢"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.36
        script.backdropColor = Color(red: 0.10, green: 0.02, blue: 0.05)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let crimson = [Color(red: 0.96, green: 0.16, blue: 0.28), Color(red: 1, green: 0.42, blue: 0.52),
                       Color(red: 1, green: 0.84, blue: 0.46)]
        let meet = 0.78

        for index in 0..<4 {
            let yOffset = (Double(index) - 1.5) * 32 * scale
            back(.init(kind: .ribbon, color: crimson[index % 2], origin: CGPoint(x: center.x, y: center.y + yOffset),
                       velocity: CGVector(dx: 0, dy: -20 * scale), delay: Double(index) * 0.12, life: 2.9,
                       size: 46 * scale, sway: 28 * scale, swayRate: 2.6 + Double(index) * 0.4, phase: Double(index) * 1.4))
        }
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: meet, life: 2.2,
                    size: 96 * scale, trail: 0, beats: [0.05, 0.5]))
        light(.init(kind: .flash, color: crimson[0], origin: center, velocity: .zero, delay: meet, life: 0.4, size: 150 * scale))
        front(.init(kind: .ring, color: crimson[0], origin: center, velocity: .zero, delay: meet, life: 0.9, size: 220 * scale))
        for _ in 0..<count(44) {
            let fromLeft = chance(0.5)
            let start = CGPoint(x: fromLeft ? -range(10, 45) * scale : width + range(10, 45) * scale,
                                y: center.y + range(-95, 95) * scale)
            light(.init(kind: .spark, color: pick(crimson),
                        origin: start, velocity: .zero,
                        delay: range(0.05, meet - 0.12), life: range(0.75, 1.25),
                        size: range(2, 3.6) * scale, trail: 0.08, twinkle: true,
                        motion: .homing(target: center, arcHeight: range(-55, 55) * scale)))
        }
        cue(.swoosh, at: 0.08, intensity: 0.65, x: width * 0.25)
        cue(.squeeze, at: meet, intensity: 0.8, x: center.x)
        cue(.shimmer, at: meet + 0.3, intensity: 0.55, x: center.x)
    }

    /// `slow_dance`: warm spotlight rays sweep gently across a starry night while twin golden orbs waltz in orbit.
    mutating func slowDance() {
        script.glyphs = ["💃", "🕺"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let warm = [Color(red: 1, green: 0.78, blue: 0.42), Color(red: 1, green: 0.52, blue: 0.72),
                    Color(red: 0.74, green: 0.66, blue: 1)]

        back(.init(kind: .ray, color: warm[0], origin: CGPoint(x: width * 0.25, y: 0), velocity: .zero,
                   delay: 0.05, life: 3.4, size: height * 0.85, trail: 5, spin: 0.14, phase: 0.5))
        back(.init(kind: .ray, color: warm[1], origin: CGPoint(x: width * 0.75, y: 0), velocity: .zero,
                   delay: 0.15, life: 3.3, size: height * 0.85, trail: 5, spin: -0.14, phase: 1.1))
        for index in 0..<2 {
            let phase = Double(index) * .pi
            back(.init(kind: .glow, color: warm[index], origin: center, velocity: .zero, delay: 0.1, life: 3.2,
                       size: 85 * scale, sway: 56 * scale, swayRate: 2.2, phase: phase, bob: 24 * scale))
            front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.1, life: 3.2,
                        size: 74 * scale, trail: Double(index), sway: 56 * scale, swayRate: 2.2, phase: phase, bob: 24 * scale))
        }
        for _ in 0..<count(48) {
            front(.init(kind: .star, color: pick(warm + [.white]),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.1, 0.85)),
                        velocity: CGVector(dx: 0, dy: -range(10, 28) * scale),
                        delay: range(0.1, 2.2), life: range(0.9, 1.5),
                        size: range(4, 8.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.lullaby, at: 0.1, intensity: 0.65, x: center.x)
        cue(.shimmer, at: 1.2, intensity: 0.5, x: center.x)
    }

    // MARK: - Fun (4)

    /// `mic_drop`: a microphone drops with gravity, bounces once with a heavy bass shockwave, sparks, and screen shake.
    mutating func micDrop() {
        script.glyphs = ["🎤"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.42
        script.backdropColor = Color(red: 0.04, green: 0.04, blue: 0.09)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let floorY = height * 0.72
        let impact = 0.52
        let stageColors = [Color(red: 0.36, green: 0.84, blue: 1), Color(red: 0.82, green: 0.44, blue: 1), .white]

        back(.init(kind: .ray, color: stageColors[0], origin: CGPoint(x: center.x, y: 0), velocity: .zero,
                   delay: 0, life: 2.6, size: height * 0.85, trail: 4, spin: 0.05, phase: 0.3))
        let dropDist = floorY - (height * 0.22)
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: height * 0.22),
                    velocity: CGVector(dx: 0, dy: 0), gravity: 2 * dropDist / (impact * impact),
                    delay: 0, life: impact + 0.02, size: 96 * scale, trail: 0, spin: 3.2))
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: center.x, y: floorY),
                    velocity: CGVector(dx: 28 * scale, dy: -220 * scale), gravity: 640 * scale, drag: 1.2,
                    delay: impact, life: 1.9, size: 96 * scale, trail: 0, spin: 4.5, phase: 1.4))
        front(.init(kind: .ring, color: stageColors[0], origin: CGPoint(x: center.x, y: floorY), velocity: .zero,
                    delay: impact, life: 0.7, size: 220 * scale, flip: 0.35))
        front(.init(kind: .ring, color: stageColors[1], origin: CGPoint(x: center.x, y: floorY), velocity: .zero,
                    delay: impact + 0.12, life: 0.7, size: 280 * scale, flip: 0.35))
        flash(at: impact, color: stageColors[0], strength: 0.26, life: 0.22)
        shake(at: impact, amplitude: 14, life: 0.42, frequency: 32)
        for _ in 0..<count(52) {
            let angle = range(-.pi, 0), speed = range(120, 380) * scale
            light(.init(kind: .spark, color: pick(stageColors), origin: CGPoint(x: center.x, y: floorY),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 340 * scale, drag: 1.5, delay: impact + range(0, 0.08), life: range(0.7, 1.3),
                        size: range(2, 4) * scale, trail: 0.05, twinkle: true))
        }
        cue(.boom, at: impact, intensity: 1.0, x: center.x)
        cue(.boing, at: impact + 0.14, intensity: 0.55, x: center.x)
        cue(.clap, at: impact + 0.55, intensity: 0.75, x: center.x)
    }

    /// `chefs_kiss`: the hand pulses at center and launches a graceful arc of golden stars, sparkles, and a rosy heart burst.
    mutating func chefsKiss() {
        script.glyphs = ["🤌"]  // l10n:exempt: emoji drawn as particles
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let kiss = 0.45
        let gold = [Color(red: 1, green: 0.86, blue: 0.32), Color(red: 1, green: 0.46, blue: 0.66), .white]

        back(.init(kind: .glow, color: gold[0], origin: center, velocity: .zero, delay: 0.1, life: 2.3, size: 135 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.4,
                    size: 110 * scale, trail: 0, beats: [kiss, kiss + 0.4]))
        front(.init(kind: .ring, color: gold[0], origin: center, velocity: .zero, delay: kiss, life: 0.65, size: 185 * scale))
        for _ in 0..<count(34) {
            let angle = range(-2.6, -0.5), speed = range(140, 360) * scale
            front(.init(kind: .star, color: pick(gold), origin: CGPoint(x: center.x, y: center.y - 20 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 160 * scale, drag: 1.6, delay: kiss + range(0, 0.25), life: range(0.9, 1.5),
                        size: range(5, 11) * scale, spin: range(-4, 4), phase: range(0, 6.28)))
        }
        for _ in 0..<count(18) {
            let angle = range(-2.4, -0.7), speed = range(110, 260) * scale
            front(.init(kind: .heart, color: gold[1], origin: CGPoint(x: center.x, y: center.y - 20 * scale),
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        gravity: 90 * scale, drag: 1.5, delay: kiss + range(0.05, 0.35), life: range(1.1, 1.7),
                        size: range(14, 24) * scale, sway: range(5, 12) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.pop, at: kiss, intensity: 0.85, x: center.x)
        cue(.clink, at: kiss + 0.12, intensity: 0.75, x: center.x)
        cue(.shimmer, at: kiss + 0.35, intensity: 0.55, x: center.x)
    }

    /// `ninja_vanish`: a sudden dense smoke bomb explodes across center with silver glint sparks, then fades clean away.
    mutating func ninjaVanish() {
        script.glyphs = ["🥷"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.35
        script.backdropColor = Color(red: 0.05, green: 0.06, blue: 0.10)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let poof = 0.42
        let silver = [Color(white: 0.88), Color(red: 0.65, green: 0.78, blue: 0.96), .white]

        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: poof + 0.06,
                    size: 108 * scale, trail: 0))
        flash(at: poof, color: .white, strength: 0.35, life: 0.18)
        shake(at: poof, amplitude: 9, life: 0.3, frequency: 34)
        for _ in 0..<count(34) {
            let angle = range(0, 2 * .pi), speed = range(70, 260) * scale
            back(.init(kind: .smoke, color: Color(white: range(0.55, 0.85)), origin: center,
                       velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35 * scale),
                       drag: 1.3, delay: poof + range(0, 0.14), life: range(1.4, 2.2), size: range(52, 96) * scale))
        }
        for _ in 0..<count(32) {
            let angle = range(0, 2 * .pi), speed = range(220, 520) * scale
            light(.init(kind: .spark, color: pick(silver), origin: center,
                        velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                        drag: 2.2, delay: poof + range(0, 0.1), life: range(0.45, 0.85),
                        size: range(2, 3.6) * scale, trail: 0.07, twinkle: true))
        }
        cue(.bang, at: poof, intensity: 0.9, x: center.x)
        cue(.swoosh, at: poof + 0.12, intensity: 0.75, x: width * 0.65)
        cue(.breeze, at: poof + 0.3, intensity: 0.5, x: center.x)
    }

    /// `red_alert`: alternating crimson and amber alarm flashes with sweeping beacon rays, shock rings, and siren.
    mutating func redAlert() {
        script.glyphs = ["🚨"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.52
        script.backdropColor = Color(red: 0.14, green: 0.02, blue: 0.03)
        let center = CGPoint(x: width / 2, y: height * 0.44)
        let crimson = Color(red: 1, green: 0.14, blue: 0.2)
        let amber = Color(red: 1, green: 0.62, blue: 0.12)

        back(.init(kind: .ray, color: crimson, origin: center, velocity: .zero, delay: 0, life: 2.8,
                   size: height * 0.75, trail: 6, spin: 2.6, phase: 0))
        back(.init(kind: .ray, color: amber, origin: center, velocity: .zero, delay: 0.1, life: 2.7,
                   size: height * 0.65, trail: 4, spin: -2.2, phase: 1.0))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0, life: 2.7,
                    size: 112 * scale, trail: 0, beats: [0.2, 0.85, 1.5, 2.15]))
        for beat in [0.15, 0.85, 1.55] {
            flash(at: beat, color: crimson, strength: 0.32, life: 0.28)
            front(.init(kind: .ring, color: crimson, origin: center, velocity: .zero, delay: beat, life: 0.65, size: 240 * scale))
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
        cue(.siren, at: 0.05, intensity: 0.85, x: center.x)
        cue(.zap, at: 0.15, intensity: 0.7, x: center.x)
        cue(.bang, at: 0.85, intensity: 0.65, x: center.x)
        cue(.siren, at: 1.3, intensity: 0.75, x: center.x)
    }

    // MARK: - Mood (4)

    /// `music_vibe`: neon musical notes float up in rhythmic waves with pulsing equalizer rings and glowing sparks.
    mutating func musicVibe() {
        script.glyphs = ["🎵", "🎶"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.05, green: 0.03, blue: 0.14)
        let center = CGPoint(x: width / 2, y: height * 0.5)
        let neon = [Color(red: 0.22, green: 0.86, blue: 1), Color(red: 0.98, green: 0.34, blue: 0.78),
                    Color(red: 0.64, green: 0.42, blue: 1), Color(red: 0.32, green: 0.96, blue: 0.68)]

        for beat in [0.15, 0.65, 1.15, 1.65] {
            front(.init(kind: .ring, color: pick(neon), origin: center, velocity: .zero, delay: beat, life: 0.75, size: 220 * scale))
        }
        for _ in 0..<max(10, count(18)) {
            front(.init(kind: .glyph, color: .white,
                        origin: CGPoint(x: width * range(0.1, 0.9), y: height + range(10, 80) * scale),
                        velocity: CGVector(dx: range(-20, 20) * scale, dy: -height * range(0.28, 0.42)),
                        delay: range(0, 1.3), life: range(2.0, 2.9), size: range(34, 58) * scale,
                        trail: chance(0.5) ? 0 : 1, sway: range(14, 30) * scale, swayRate: range(2.4, 4.2), phase: range(0, 6.28)))
        }
        for _ in 0..<count(48) {
            light(.init(kind: .spark, color: pick(neon),
                        origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.2, 0.9)),
                        velocity: CGVector(dx: range(-24, 24) * scale, dy: -range(45, 120) * scale),
                        drag: 1.0, delay: range(0.1, 2.0), life: range(0.7, 1.3),
                        size: range(2, 3.8) * scale, twinkle: true))
        }
        cue(.pop, at: 0.15, intensity: 0.65, x: width * 0.35)
        cue(.chime, at: 0.45, intensity: 0.65, x: width * 0.65)
        cue(.pop, at: 0.95, intensity: 0.6, x: width * 0.45)
        cue(.shimmer, at: 1.4, intensity: 0.5, x: center.x)
    }

    /// `zen_lotus`: a serene lotus blooms at center while concentric water ripples expand over a soft teal dusk veil.
    mutating func zenLotus() {
        script.glyphs = ["🪷"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.46
        script.backdropColor = Color(red: 0.03, green: 0.10, blue: 0.12)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let zen = [Color(red: 0.42, green: 0.88, blue: 0.84), Color(red: 1, green: 0.66, blue: 0.82),
                   Color(red: 0.78, green: 0.74, blue: 1)]

        back(.init(kind: .glow, color: zen[0], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 170 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.1, life: 3.2,
                    size: 108 * scale, trail: 0, swayRate: 1.6, bob: 8 * scale))
        for index in 0..<5 {
            front(.init(kind: .ring, color: zen[index % zen.count], origin: CGPoint(x: center.x, y: center.y + 30 * scale),
                        velocity: .zero, delay: 0.2 + Double(index) * 0.48, life: 1.5, size: 260 * scale, flip: 0.38))
        }
        for _ in 0..<count(38) {
            light(.init(kind: .spark, color: pick(zen + [.white]),
                        origin: CGPoint(x: width * range(0.12, 0.88), y: height * range(0.22, 0.8)),
                        velocity: CGVector(dx: range(-12, 12) * scale, dy: -range(18, 52) * scale),
                        drag: 0.6, delay: range(0.15, 2.2), life: range(1.0, 1.7),
                        size: range(1.8, 3.2) * scale, twinkle: true))
        }
        cue(.chime, at: 0.18, intensity: 0.55, x: center.x)
        cue(.breeze, at: 0.5, intensity: 0.4, x: center.x)
        cue(.shimmer, at: 1.4, intensity: 0.45, x: center.x)
    }

    /// `recharge`: electric green energy streams upward into a pulsing battery, finishing with a crisp full-charge ring flash.
    mutating func recharge() {
        script.glyphs = ["🔋"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.44
        script.backdropColor = Color(red: 0.02, green: 0.09, blue: 0.06)
        let center = CGPoint(x: width / 2, y: height * 0.46)
        let full = 1.45
        let volt = [Color(red: 0.18, green: 0.94, blue: 0.48), Color(red: 0.48, green: 1, blue: 0.72), .white]

        back(.init(kind: .glow, color: volt[0], origin: center, velocity: .zero, delay: 0.1, life: 2.8, size: 155 * scale))
        front(.init(kind: .glyph, color: .white, origin: center, velocity: .zero, delay: 0.05, life: 2.8,
                    size: 110 * scale, trail: 0, beats: [0.45, 0.95, full]))
        for _ in 0..<count(56) {
            let x = center.x + range(-80, 80) * scale
            let startY = height * range(0.65, 0.98)
            light(.init(kind: .spark, color: pick(volt), origin: CGPoint(x: x, y: startY),
                        velocity: CGVector(dx: (center.x - x) * 1.1, dy: -range(220, 420) * scale),
                        drag: 1.2, delay: range(0, full - 0.15), life: range(0.5, 0.9),
                        size: range(2, 3.8) * scale, trail: 0.07, twinkle: true))
        }
        light(.init(kind: .flash, color: volt[0], origin: center, velocity: .zero, delay: full, life: 0.35, size: 165 * scale))
        front(.init(kind: .ring, color: volt[0], origin: center, velocity: .zero, delay: full, life: 0.75, size: 230 * scale))
        front(.init(kind: .ring, color: volt[1], origin: center, velocity: .zero, delay: full + 0.14, life: 0.75, size: 280 * scale))
        cue(.zap, at: 0.25, intensity: 0.55, x: center.x)
        cue(.shimmer, at: 0.75, intensity: 0.55, x: center.x)
        cue(.clink, at: full, intensity: 0.9, x: center.x)
    }

    /// `sunset_glow`: warm coral-to-violet twilight washes in with slow golden sun rays and drifting amber embers.
    mutating func sunsetGlow() {
        script.glyphs = ["🌅"]  // l10n:exempt: emoji drawn as particles
        script.backdrop = 0.54
        script.backdropColor = Color(red: 0.18, green: 0.05, blue: 0.14)
        let horizon = CGPoint(x: width / 2, y: height * 0.62)
        let dusk = [Color(red: 1, green: 0.48, blue: 0.24), Color(red: 1, green: 0.32, blue: 0.52),
                    Color(red: 1, green: 0.80, blue: 0.34), Color(red: 0.62, green: 0.36, blue: 0.88)]

        back(.init(kind: .glow, color: dusk[0], origin: horizon, velocity: .zero, delay: 0.05, life: 3.4, size: 240 * scale))
        back(.init(kind: .ray, color: dusk[2], origin: horizon, velocity: .zero, delay: 0.1, life: 3.3,
                   size: height * 0.78, trail: 12, spin: 0.07, phase: range(0, 6.28)))
        for index in 0..<3 {
            back(.init(kind: .ribbon, color: dusk[index], origin: CGPoint(x: width / 2, y: height * (0.28 + Double(index) * 0.14)),
                       velocity: .zero, delay: Double(index) * 0.15, life: 3.1,
                       size: 75 * scale, sway: 20 * scale, swayRate: 1.4, phase: Double(index) * 1.6))
        }
        front(.init(kind: .glyph, color: .white, origin: CGPoint(x: horizon.x, y: height * 0.48), velocity: .zero,
                    delay: 0.15, life: 3.0, size: 96 * scale, trail: 0))
        for _ in 0..<count(44) {
            light(.init(kind: .spark, color: pick(dusk),
                        origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.25, 0.85)),
                        velocity: CGVector(dx: range(15, 45) * scale, dy: -range(15, 48) * scale),
                        drag: 0.6, delay: range(0.1, 2.2), life: range(1.0, 1.8),
                        size: range(1.8, 3.4) * scale, twinkle: true))
        }
        cue(.breeze, at: 0.08, intensity: 0.45, x: width * 0.5)
        cue(.shimmer, at: 0.6, intensity: 0.55, x: width * 0.5)
    }
}
