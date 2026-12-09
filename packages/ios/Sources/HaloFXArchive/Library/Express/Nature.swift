import Foundation
import HaloFXCore

/// Express nature effects: autumn leaves, butterflies and fireflies.
extension EffectStage {
    /// `autumn_leaves`: crisp October wind cinema — golden amber sun glow, curling calligraphic wind-eddy strokes,
    /// two gusts of purely drawn veined leaves, papery rustle + acoustic autumn motif, and gentle wind-swell haptics.
    package mutating func autumnLeaves() {
        script.acousticSpace = .outdoor
        let leaves = [EffectColor(red: 0.92, green: 0.44, blue: 0.08), EffectColor(red: 0.78, green: 0.22, blue: 0.06), EffectColor(red: 0.96, green: 0.72, blue: 0.18),
                      EffectColor(red: 0.62, green: 0.3, blue: 0.1), EffectColor(red: 0.86, green: 0.54, blue: 0.14)]
        let dir = chance(0.5) ? 1.0 : -1.0
        let wind = range(64, 122) * scale * dir
        vignette(at: 0.1, color: leaves[0], strength: 0.22, life: 3.6)
        back(.init(kind: .glow, color: EffectColor(red: 1, green: 0.62, blue: 0.2),
                   origin: CGPoint(x: dir > 0 ? width * 0.18 : width * 0.82, y: height * 0.18),
                   velocity: .zero, delay: 0.05, life: 3.8, size: 235 * scale))
        // Two swirling gusts of purely drawn veined autumn leaves (zero neon wire strokes).
        for gust in [0.05, 1.32] {
            for index in 0..<count(42) {
                let leaf = EffectScript.Particle(
                    kind: .confetti, color: pick(leaves), origin: CGPoint(x: width * range(-0.2, 1.2) - wind, y: height * range(-0.15, 0.35)),
                    velocity: EffectVector(dx: wind * range(0.85, 1.45), dy: height * range(0.16, 0.26)), delay: gust + range(0, 0.85),
                    life: range(2.8, 3.4), size: range(9.5, 16.5) * scale, trail: 4, spin: range(-3.2, 3.2), flip: range(0.55, 1.3),
                    sway: range(10, 24) * scale, swayRate: range(1.2, 2.4), phase: range(0, 6.28),
                    motion: .wave(amplitude: range(14, 30) * scale, frequency: range(1.8, 3.2)))
                // Half the leaves flutter-and-glide (falling plates), half tumble on the gust.
                front(leaf.fallingPlate(flutter: index % 2 == 0))
            }
            cue(.breeze, at: gust, intensity: gust < 0.5 ? 0.65 : 0.52, x: dir > 0 ? width * 0.2 : width * 0.8, pitch: gust < 0.5 ? 0.92 : 1.08)
            haptic(.swell, at: gust, intensity: 0.24, sharpness: 0.22, duration: 0.52)
        }
        cue(.flutter, at: 0.28, intensity: 0.42, x: width / 2, pitch: 0.84)
        motif([(0.36, 1.335, 0.38), (0.76, 1.189, 0.40), (1.16, 1.0, 0.42), (1.64, 0.891, 0.38)], kind: .harp)
    }

    /// `butterflies`: sunlit enchanted meadow — sculpted Bezier-wing monarch/morpho/swallowtail butterflies weaving
    /// along crossing lateral & figure-8 garden flight paths (zero soap-bubble bokeh, zero vertical balloon rise),
    /// warm golden pollen dust, papery wing flutters + wind chimes, and whisper-light wingbeat haptics.
    package mutating func butterflies() {
        script.acousticSpace = .outdoor
        let wings = [
            EffectColor(red: 0.98, green: 0.54, blue: 0.14),
            EffectColor(red: 0.22, green: 0.62, blue: 0.98),
            EffectColor(red: 0.94, green: 0.36, blue: 0.62),
            EffectColor(red: 0.62, green: 0.40, blue: 0.96),
            EffectColor(red: 0.96, green: 0.78, blue: 0.18),
        ]
        for index in 0..<count(18) {
            let size = range(15, 25) * scale
            let color = pick(wings)
            let delay = range(0, 1.25)
            let life = range(2.7, 3.35)
            let fromLeft = index % 2 == 0
            let isHoverer = index % 4 == 0
            let origin: CGPoint
            let motion: EffectScript.Particle.Motion
            if isHoverer {
                let anchor = CGPoint(x: width * range(0.22, 0.78), y: height * range(0.24, 0.72))
                origin = anchor
                motion = .figureEight(center: anchor, radiusX: range(58, 115) * scale, radiusY: range(36, 72) * scale, rate: range(1.1, 1.8))
            } else {
                let startY = height * range(0.22, 0.82)
                let endY = height * range(0.10, 0.66)
                origin = CGPoint(x: fromLeft ? -size * 2 : width + size * 2, y: startY)
                let c1 = CGPoint(x: width * (fromLeft ? range(0.25, 0.55) : range(0.45, 0.75)), y: height * range(0.15, 0.78))
                let c2 = CGPoint(x: width * (fromLeft ? range(0.55, 0.85) : range(0.15, 0.45)), y: height * range(0.12, 0.72))
                motion = .bezier(control1: c1, control2: c2, target: CGPoint(x: fromLeft ? width + size * 2 : -size * 2, y: endY))
            }
            let bfly = EffectScript.Particle(kind: .butterfly, color: color, origin: origin, velocity: .zero,
                                             delay: delay, life: life, size: size,
                                             spin: fromLeft ? 0.28 : -0.28, flip: range(3.4, 5.4),
                                             sway: range(6, 14) * scale, swayRate: range(1.8, 3.2), phase: range(0, 6.28),
                                             bob: range(6, 14) * scale, motion: motion)
            front(bfly)
            // Warm sunlit pollen motes drifting off each butterfly's meandering flight path.
            for sIdx in 1...2 {
                let sampleAge = life * (0.26 + Double(sIdx) * 0.24)
                let pt = bfly.position(at: sampleAge)
                front(.init(kind: .star, color: EffectColor(red: 1, green: 0.82, blue: 0.34), origin: pt,
                            velocity: EffectVector(dx: range(-10, 10) * scale, dy: range(6, 18) * scale),
                            delay: delay + sampleAge, life: range(0.55, 0.85), size: range(3.2, 5.8) * scale,
                            spin: range(-1.8, 1.8), phase: range(0, 6.28)))
            }
        }
        cue(.flutter, at: 0.14, intensity: 0.46, x: width * 0.35, pitch: 1.28)
        cue(.flutter, at: 1.12, intensity: 0.40, x: width * 0.65, pitch: 1.42)
        motif([(0.20, 1.498, 0.34), (0.64, 1.782, 0.36), (1.16, 2.0, 0.38), (1.72, 2.670, 0.36)], kind: .windChime)
        haptic(.flutter, at: 0.22, intensity: 0.14, sharpness: 0.38, duration: 0.28)
        haptic(.flutter, at: 1.22, intensity: 0.14, sharpness: 0.40, duration: 0.26)
    }

    /// `fireflies`: magical summer dusk — deep emerald-twilight sky, close-up foreground firefly bokeh, 42 figure-8
    /// bioluminescent orbs pulsing organically, nocturnal pentatonic celesta motif, and soft blink pulses.
    package mutating func fireflies() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.02, green: 0.07, blue: 0.08)
        let glows = [EffectColor(red: 0.86, green: 1, blue: 0.4), EffectColor(red: 1, green: 0.96, blue: 0.52), EffectColor(red: 0.68, green: 1, blue: 0.56)]
        back(.init(kind: .glow, color: EffectColor(red: 0.16, green: 0.42, blue: 0.26),
                   origin: CGPoint(x: width / 2, y: height * 0.92), velocity: .zero, delay: 0.05, life: 4.0, size: 280 * scale))
        // 48 figure-8 bioluminescent fireflies pulsing organically across summer dusk (zero bokeh bubbles).
        for _ in 0..<count(48) {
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
        motif([(0.24, 1.498, 0.32), (0.88, 2.0, 0.34), (1.56, 1.682, 0.34), (2.28, 1.498, 0.34)], kind: .windChime)
        cue(.padSwell, at: 0.4, intensity: 0.28, x: width / 2, pitch: 0.84)
        haptic(.swell, at: 0.55, intensity: 0.10, sharpness: 0.08, duration: 0.55)
    }
}
