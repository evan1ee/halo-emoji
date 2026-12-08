import SwiftUI

/// Express nature effects: autumn leaves, butterflies and fireflies.
extension EffectStage {
    /// `autumn_leaves`: crisp October wind cinema — golden amber sun glow, curling calligraphic wind-eddy strokes,
    /// two gusts of purely drawn veined leaves, papery rustle + acoustic autumn motif, and gentle wind-swell haptics.
    mutating func autumnLeaves() {
        script.acousticSpace = .outdoor
        let leaves = [Color(red: 0.92, green: 0.44, blue: 0.08), Color(red: 0.78, green: 0.22, blue: 0.06), Color(red: 0.96, green: 0.72, blue: 0.18),
                      Color(red: 0.62, green: 0.3, blue: 0.1), Color(red: 0.86, green: 0.54, blue: 0.14)]
        let dir = chance(0.5) ? 1.0 : -1.0
        let wind = range(64, 122) * scale * dir
        vignette(at: 0.1, color: leaves[0], strength: 0.22, life: 3.6)
        back(.init(kind: .glow, color: Color(red: 1, green: 0.62, blue: 0.2),
                   origin: CGPoint(x: dir > 0 ? width * 0.18 : width * 0.82, y: height * 0.18),
                   velocity: .zero, delay: 0.05, life: 3.8, size: 235 * scale))
        // Calligraphic wind-eddy ribbons curving across the screen with each gust.
        for (idx, gust) in [0.05, 1.32].enumerated() {
            var pts: [CGPoint] = []
            for step in 0...14 {
                let u = Double(step) / 14.0
                let x = dir > 0 ? (-20 + (width + 40) * u) : (width + 20 - (width + 40) * u)
                let y = height * (0.28 + Double(idx) * 0.26) + sin(u * 9.5 + Double(idx)) * 42 * scale
                pts.append(CGPoint(x: x, y: y))
            }
            stroke(points: pts, color: Color(red: 1, green: 0.84, blue: 0.52), delay: gust, life: 1.5,
                   width: 2.8 * scale, segment: 0.36, twinkle: false, additive: true)
            for _ in 0..<count(38) {
                front(.init(kind: .confetti, color: pick(leaves), origin: CGPoint(x: width * range(-0.2, 1.2) - wind, y: height * range(-0.15, 0.35)),
                            velocity: CGVector(dx: wind * range(0.85, 1.45), dy: height * range(0.16, 0.26)), delay: gust + range(0, 0.85),
                            life: range(2.8, 3.4), size: range(9.5, 16.5) * scale, trail: 4, spin: range(-3.2, 3.2), flip: range(0.55, 1.3),
                            sway: range(10, 24) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28),
                            motion: .wave(amplitude: range(14, 30) * scale, frequency: range(1.8, 3.2))))
            }
            cue(.breeze, at: gust, intensity: gust < 0.5 ? 0.65 : 0.52, x: dir > 0 ? width * 0.2 : width * 0.8, pitch: gust < 0.5 ? 0.92 : 1.08)
            haptic(.swell, at: gust, intensity: 0.26, sharpness: 0.22, duration: 0.52)
        }
        cue(.flutter, at: 0.28, intensity: 0.42, x: width / 2, pitch: 0.84)
        // Warm nostalgic Dorian autumn motif (D5-C5-A4-G4-A4-D5).
        motif([(0.36, 1.335, 0.40), (0.72, 1.189, 0.42), (1.08, 1.0, 0.44), (1.52, 0.891, 0.40), (1.94, 1.0, 0.46)])
    }

    /// `butterflies`: sunlit enchanted meadow — flapping butterflies curving along graceful Bezier paths with synchronized
    /// golden stardust wakes, papery wing flutters, bright pastoral motif, and whisper-light wingbeat haptics.
    mutating func butterflies() {
        script.acousticSpace = .outdoor
        let wings = [Color(red: 0.52, green: 0.76, blue: 1), Color(red: 1, green: 0.7, blue: 0.28), Color(red: 1, green: 0.54, blue: 0.76),
                     Color(red: 0.72, green: 0.54, blue: 1), Color(red: 1, green: 0.88, blue: 0.38)]
        for _ in 0..<count(12) {
            back(.init(kind: .bokeh, color: pick(wings),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.9)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(10, 22) * scale),
                       delay: range(0, 0.9), life: range(2.4, 3.3), size: range(16, 32) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for index in 0..<count(16) {
            let size = range(15, 25) * scale
            let startX = width * range(0.08, 0.92)
            let endX = width * range(0.08, 0.92)
            let c1 = CGPoint(x: width * range(0.05, 0.95), y: height * range(0.55, 0.85))
            let c2 = CGPoint(x: width * range(0.05, 0.95), y: height * range(0.15, 0.50))
            let color = pick(wings)
            let delay = range(0, 1.35)
            let life = range(2.9, 3.5)
            let pathMotion = EffectScript.Particle.Motion.bezier(control1: c1, control2: c2, target: CGPoint(x: endX, y: -size * 2))
            let bfly = EffectScript.Particle(kind: .butterfly, color: color,
                                             origin: CGPoint(x: startX, y: height + size * 2),
                                             velocity: .zero, delay: delay, life: life,
                                             size: size, spin: index % 2 == 0 ? 0.32 : -0.32, flip: range(5.8, 8.8),
                                             sway: range(8, 16) * scale, swayRate: range(1.6, 2.8), phase: range(0, 6.28),
                                             bob: range(6, 12) * scale, motion: pathMotion)
            front(bfly)
            // Sparkling pollen stardust trailing behind each butterfly's actual Bezier position!
            for sIdx in 1...2 {
                let sampleAge = life * (0.28 + Double(sIdx) * 0.24)
                let pt = bfly.position(at: sampleAge)
                light(.init(kind: .star, color: color, origin: pt, velocity: CGVector(dx: range(-8, 8) * scale, dy: range(4, 16) * scale),
                            delay: delay + sampleAge, life: range(0.55, 0.85), size: range(3.5, 6.5) * scale,
                            spin: range(-2, 2), phase: range(0, 6.28)))
            }
        }
        cue(.flutter, at: 0.14, intensity: 0.45, x: width * 0.35, pitch: 1.3)
        cue(.flutter, at: 1.15, intensity: 0.38, x: width * 0.65, pitch: 1.45)
        // Bright dancing pastoral motif (G5-A5-B5-D6-E6-D6).
        motif([(0.16, 1.782, 0.42), (0.38, 2.0, 0.46), (0.60, 2.245, 0.48),
               (0.86, 2.670, 0.52), (1.14, 2.996, 0.50), (1.46, 2.670, 0.46)])
        haptic(.flutter, at: 0.18, intensity: 0.18, sharpness: 0.72, duration: 0.3)
        haptic(.flutter, at: 1.18, intensity: 0.16, sharpness: 0.76, duration: 0.28)
    }

    /// `fireflies`: magical summer dusk — deep emerald-twilight sky, close-up foreground firefly bokeh, 42 figure-8
    /// bioluminescent orbs pulsing organically, nocturnal pentatonic celesta motif, and soft blink pulses.
    mutating func fireflies() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.02, green: 0.07, blue: 0.08)
        let glows = [Color(red: 0.86, green: 1, blue: 0.4), Color(red: 1, green: 0.96, blue: 0.52), Color(red: 0.68, green: 1, blue: 0.56)]
        back(.init(kind: .glow, color: Color(red: 0.16, green: 0.42, blue: 0.26),
                   origin: CGPoint(x: width / 2, y: height * 0.92), velocity: .zero, delay: 0.05, life: 4.0, size: 280 * scale))
        // Close-up soft foreground firefly bokeh lenses.
        for _ in 0..<count(8) {
            back(.init(kind: .bokeh, color: pick(glows),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.2, 0.9)),
                       velocity: CGVector(dx: range(-8, 8) * scale, dy: -range(6, 16) * scale),
                       delay: range(0.1, 1.4), life: range(2.2, 3.0), size: range(20, 38) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for _ in 0..<count(44) {
            let color = pick(glows)
            let anchor = CGPoint(x: width * range(0.08, 0.92), y: height * range(0.18, 0.92))
            let delay = range(0, 2.2), life = range(1.5, 2.4)
            let phase = range(0, 6.28)
            let rx = range(18, 44) * scale, ry = range(14, 36) * scale, rate = range(0.9, 1.9)
            let orbit = EffectScript.Particle.Motion.figureEight(center: anchor, radiusX: rx, radiusY: ry, rate: rate)
            back(.init(kind: .glow, color: color, origin: anchor, velocity: .zero, delay: delay, life: life,
                       size: range(16, 28) * scale, phase: phase, motion: orbit))
            light(.init(kind: .spark, color: color, origin: anchor, velocity: .zero, delay: delay, life: life,
                        size: range(1.6, 2.6) * scale, twinkle: true, phase: phase, motion: orbit))
        }
        cue(.breeze, at: 0.06, intensity: 0.24, x: width / 2, pitch: 0.86)
        // Nocturnal meadow pentatonic motif (E5-B5-A5-F#5-E5-G#5).
        motif([(0.24, 1.498, 0.36), (0.68, 2.245, 0.40), (1.12, 2.0, 0.38),
               (1.62, 1.682, 0.36), (2.14, 1.498, 0.38), (2.68, 1.888, 0.42)])
        cue(.padSwell, at: 0.4, intensity: 0.28, x: width / 2, pitch: 0.84)
        haptic(.tap, at: 0.68, intensity: 0.14, sharpness: 0.65, duration: 0.03)
        haptic(.tap, at: 1.62, intensity: 0.15, sharpness: 0.68, duration: 0.03)
        haptic(.tap, at: 2.68, intensity: 0.14, sharpness: 0.65, duration: 0.03)
    }
}
