import SwiftUI

/// Express nature effects: autumn leaves, butterflies and fireflies.
extension EffectStage {
    /// `autumn_leaves`: leaves in amber, rust and gold blow across the screen in gusts, tumbling end over end, a few 🍁 among them.
    mutating func autumnLeaves() {
        script.glyphs = ["🍁", "🍂"]  // l10n:exempt: emoji drawn as particles
        let leaves = [Color(red: 0.9, green: 0.45, blue: 0.1), Color(red: 0.78, green: 0.25, blue: 0.08), Color(red: 0.95, green: 0.7, blue: 0.2),
                      Color(red: 0.6, green: 0.32, blue: 0.12), Color(red: 0.85, green: 0.55, blue: 0.15)]
        let wind = range(60, 120) * scale * (chance(0.5) ? 1 : -1)
        // Warm golden-hour October glow in upper corner.
        back(.init(kind: .glow, color: Color(red: 1, green: 0.62, blue: 0.2),
                   origin: CGPoint(x: wind > 0 ? width * 0.18 : width * 0.82, y: height * 0.18),
                   velocity: .zero, delay: 0.05, life: 3.7, size: 220 * scale))
        // Two gusts: the leaves of each set off together in curling eddies.
        for gust in [0.0, 1.3] {
            for _ in 0..<count(32) {
                front(.init(kind: .confetti, color: pick(leaves), origin: CGPoint(x: width * range(-0.2, 1.2) - wind, y: height * range(-0.15, 0.35)),
                            velocity: CGVector(dx: wind * range(0.8, 1.4), dy: height * range(0.16, 0.26)), delay: gust + range(0, 0.9),
                            life: range(2.8, 3.4), size: range(9, 15.5) * scale, trail: 4, spin: range(-3, 3), flip: range(0.5, 1.2),
                            sway: range(10, 22) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28),
                            motion: .wave(amplitude: range(14, 30) * scale, frequency: range(1.8, 3.2))))
            }
            cue(.breeze, at: gust, intensity: gust == 0 ? 0.65 : 0.5, x: wind > 0 ? width * 0.2 : width * 0.8)
        }
        for _ in 0..<count(6) {
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: width * range(0, 1) - wind, y: -40 * scale),
                        velocity: CGVector(dx: wind, dy: height * range(0.2, 0.26)), delay: range(0.2, 1.6), life: range(2.9, 3.3),
                        size: range(26, 40) * scale, trail: Double(random.next() % 2), spin: range(-1.5, 1.5), sway: range(10, 22) * scale,
                        swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.windChime, at: 0.8, intensity: 0.4, x: width * range(0.3, 0.7), pitch: 0.82)
    }

    /// `butterflies`: drawn butterflies flutter up from the bottom of the screen, wings beating, each on its own wandering path.
    mutating func butterflies() {
        let wings = [Color(red: 0.55, green: 0.75, blue: 1), Color(red: 1, green: 0.7, blue: 0.3), Color(red: 1, green: 0.55, blue: 0.75),
                     Color(red: 0.7, green: 0.55, blue: 1), Color(red: 1, green: 0.88, blue: 0.4)]
        for index in 0..<count(16) {
            let size = range(14, 24) * scale
            let startX = width * range(0.08, 0.92)
            let endX = width * range(0.08, 0.92)
            let c1 = CGPoint(x: width * range(0.05, 0.95), y: height * range(0.55, 0.85))
            let c2 = CGPoint(x: width * range(0.05, 0.95), y: height * range(0.15, 0.50))
            front(.init(kind: .butterfly, color: pick(wings),
                        origin: CGPoint(x: startX, y: height + size * 2),
                        velocity: .zero, delay: range(0, 1.35), life: range(3.0, 3.6),
                        size: size, spin: index % 2 == 0 ? 0.32 : -0.32, flip: range(5.5, 8.5),
                        sway: range(8, 18) * scale, swayRate: range(1.6, 2.8), phase: range(0, 6.28),
                        bob: range(6, 14) * scale,
                        motion: .bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: -size * 2))))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .star, color: pick(wings), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.2, 0.9)), velocity: .zero,
                        delay: range(0.3, 3.0), life: range(0.5, 0.8), size: range(3, 6) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.harp, at: 0.15, intensity: 0.45, x: width / 2, pitch: 1.25)
        cue(.breeze, at: 0.3, intensity: 0.28, x: width / 2)
        cue(.windChime, at: 1.55, intensity: 0.4, x: width * range(0.3, 0.7), pitch: 1.2)
    }

    /// `fireflies`: dusk falls and fireflies wake one by one, glowing and fading as they wander, to a quiet music box.
    mutating func fireflies() {
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.08)
        let glows = [Color(red: 0.85, green: 1, blue: 0.4), Color(red: 1, green: 0.95, blue: 0.5), Color(red: 0.7, green: 1, blue: 0.55)]
        for _ in 0..<count(42) {
            let color = pick(glows)
            let anchor = CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.92))
            let delay = range(0, 2.2), life = range(1.5, 2.3)
            let phase = range(0, 6.28)
            let rx = range(18, 42) * scale, ry = range(14, 34) * scale, rate = range(0.9, 1.9)
            let orbit = EffectScript.Particle.Motion.figureEight(center: anchor, radiusX: rx, radiusY: ry, rate: rate)
            back(.init(kind: .glow, color: color, origin: anchor, velocity: .zero, delay: delay, life: life,
                       size: range(15, 26) * scale, phase: phase, motion: orbit))
            light(.init(kind: .spark, color: color, origin: anchor, velocity: .zero, delay: delay, life: life,
                        size: range(1.5, 2.5) * scale, twinkle: true, phase: phase, motion: orbit))
        }
        cue(.lullaby, at: 0.2, intensity: 0.42, x: width / 2, pitch: 0.95)
        cue(.windChime, at: 1.45, intensity: 0.38, x: width * range(0.3, 0.7), pitch: 0.92)
        cue(.breeze, at: 0.1, intensity: 0.24, x: width / 2)
    }
}
