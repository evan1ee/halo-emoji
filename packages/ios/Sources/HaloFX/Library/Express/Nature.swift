import SwiftUI

/// Express nature effects (D159): autumn leaves, butterflies and fireflies.
extension EffectStage {
    /// `autumn_leaves`: leaves in amber, rust and gold blow across the screen in gusts, tumbling end over end, a few 🍁 among them.
    mutating func autumnLeaves() {
        script.glyphs = ["🍁", "🍂"]  // l10n:exempt: emoji drawn as particles
        let leaves = [Color(red: 0.9, green: 0.45, blue: 0.1), Color(red: 0.78, green: 0.25, blue: 0.08), Color(red: 0.95, green: 0.7, blue: 0.2),
                      Color(red: 0.6, green: 0.32, blue: 0.12), Color(red: 0.85, green: 0.55, blue: 0.15)]
        let wind = range(60, 120) * scale * (chance(0.5) ? 1 : -1)
        // Two gusts: the leaves of each set off together.
        for gust in [0.0, 1.3] {
            for _ in 0..<count(30) {
                front(.init(kind: .confetti, color: pick(leaves), origin: CGPoint(x: width * range(-0.2, 1.2) - wind, y: height * range(-0.15, 0.35)),
                            velocity: CGVector(dx: wind * range(0.8, 1.4), dy: height * range(0.16, 0.26)), delay: gust + range(0, 0.9),
                            life: range(2.8, 3.4), size: range(9, 15) * scale, trail: 4, spin: range(-3, 3), flip: range(0.5, 1.2),
                            sway: range(14, 30) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28)))
            }
            cue(.breeze, at: gust, intensity: gust == 0 ? 0.65 : 0.5, x: wind > 0 ? width * 0.2 : width * 0.8)
        }
        for _ in 0..<count(6) {
            front(.init(kind: .glyph, color: .orange, origin: CGPoint(x: width * range(0, 1) - wind, y: -40 * scale),
                        velocity: CGVector(dx: wind, dy: height * range(0.2, 0.26)), delay: range(0.2, 1.6), life: range(2.9, 3.3),
                        size: range(26, 40) * scale, trail: Double(random.next() % 2), spin: range(-1.5, 1.5), sway: range(10, 22) * scale,
                        swayRate: range(1, 2), phase: range(0, 6.28)))
        }
        cue(.chime, at: 0.8, intensity: 0.3, x: width * range(0.3, 0.7))
    }

    /// `butterflies`: drawn butterflies flutter up from the bottom of the screen, wings beating, each on its own wandering path.
    mutating func butterflies() {
        let wings = [Color(red: 0.55, green: 0.75, blue: 1), Color(red: 1, green: 0.7, blue: 0.3), Color(red: 1, green: 0.55, blue: 0.75),
                     Color(red: 0.7, green: 0.55, blue: 1), Color(red: 1, green: 0.88, blue: 0.4)]
        for _ in 0..<count(14) {
            let size = range(14, 24) * scale
            let drift = range(-40, 40) * scale
            front(.init(kind: .butterfly, color: pick(wings), origin: CGPoint(x: width * range(0.1, 0.9), y: height + size * 2),
                        velocity: CGVector(dx: drift, dy: -height * range(0.24, 0.34)), delay: range(0, 1.4), life: range(3.0, 3.5),
                        size: size, spin: drift > 0 ? 0.35 : -0.35, flip: range(5, 8), sway: range(20, 45) * scale, swayRate: range(1.2, 2.2),
                        phase: range(0, 6.28), bob: range(10, 24) * scale))
        }
        for _ in 0..<count(30) {
            front(.init(kind: .star, color: pick(wings), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.2, 0.9)), velocity: .zero,
                        delay: range(0.3, 3.0), life: range(0.5, 0.8), size: range(3, 6) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.2, intensity: 0.45, x: width / 2)
        cue(.breeze, at: 0.3, intensity: 0.3, x: width / 2)
        cue(.chime, at: 1.6, intensity: 0.4, x: width * range(0.3, 0.7))
    }

    /// `fireflies`: dusk falls and fireflies wake one by one, glowing and fading as they wander, to a quiet music box.
    mutating func fireflies() {
        script.backdrop = 0.55
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.08)
        let glows = [Color(red: 0.85, green: 1, blue: 0.4), Color(red: 1, green: 0.95, blue: 0.5), Color(red: 0.7, green: 1, blue: 0.55)]
        for _ in 0..<count(40) {
            let color = pick(glows)
            let origin = CGPoint(x: width * range(0.05, 0.95), y: height * range(0.2, 0.95))
            let velocity = CGVector(dx: range(-18, 18) * scale, dy: -range(5, 25) * scale)
            let delay = range(0, 2.4), life = range(1.2, 2.0)
            let sway = range(10, 30) * scale, rate = range(0.8, 1.8), phase = range(0, 6.28), bob = range(8, 20) * scale
            back(.init(kind: .glow, color: color, origin: origin, velocity: velocity, delay: delay, life: life, size: range(14, 24) * scale,
                       sway: sway, swayRate: rate, phase: phase, bob: bob))
            light(.init(kind: .spark, color: color, origin: origin, velocity: velocity, delay: delay, life: life, size: range(1.4, 2.4) * scale,
                        sway: sway, swayRate: rate, phase: phase, bob: bob))
        }
        cue(.lullaby, at: 0.2, intensity: 0.45, x: width / 2)
        cue(.shimmer, at: 1.5, intensity: 0.35, x: width * range(0.3, 0.7))
        cue(.breeze, at: 0.1, intensity: 0.25, x: width / 2)
    }
}
