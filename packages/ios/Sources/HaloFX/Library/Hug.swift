import SwiftUI

/// `hug`: warm golden-rose arms of calligraphic light wrap in from opposite edges to embrace a glowing breathing heart,
/// with two tender physical squeeze swells, intimate harmonic warmth, and tiny hearts blooming outward.
extension EffectStage {
    static let hugGlyphs = ["🤗", "💗", "💞"]  // l10n:exempt: emoji drawn as particles
    static let hugWarmth: [[Color]] = [
        [Color(red: 1, green: 0.54, blue: 0.42), Color(red: 1, green: 0.78, blue: 0.48)],
        [Color(red: 1, green: 0.48, blue: 0.68), Color(red: 1, green: 0.74, blue: 0.58)],
        [Color(red: 0.95, green: 0.58, blue: 0.98), Color(red: 1, green: 0.68, blue: 0.74)],
    ]

    mutating func hug() {
        script.acousticSpace = .intimate
        script.glyphs = Self.hugGlyphs
        let warmth = pick(Self.hugWarmth)
        let center = CGPoint(x: width / 2, y: height * 0.43)
        let squeezes = [0.55, 1.32]

        // Enveloping warm embrace vignette closing softly around the viewer.
        vignette(at: 0.12, color: warmth[0], strength: 0.32, life: 2.8)

        // Two luminous embracing arms (calligraphic wrap strokes + glowing arcs + soft warm aura).
        for (index, side) in [-1.0, 1.0].enumerated() {
            let startPoint = CGPoint(x: center.x + side * width * 0.68, y: center.y + range(-18, 18) * scale)
            let meetPoint = CGPoint(x: center.x + side * 22 * scale, y: center.y)
            back(.init(kind: .glow, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0, life: 2.7, size: 235 * scale,
                       motion: .spring(target: meetPoint, stiffness: 5.0, damping: 3.4)))
            back(.init(kind: .arc, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0.05, life: 2.35, size: 108 * scale, trail: .pi * 0.8,
                       sway: 10 * scale, phase: side < 0 ? 0 : .pi,
                       motion: .spring(target: center, stiffness: 5.2, damping: 3.5)))
            var armPts: [CGPoint] = []
            for step in 0...14 {
                let u = Double(step) / 14.0
                let x = (side < 0 ? -12 : width + 12) - side * (width * 0.52) * u
                let y = center.y + sin(u * .pi) * (side < 0 ? -48 : 48) * scale
                armPts.append(CGPoint(x: x, y: y))
            }
            stroke(points: armPts, color: warmth[index], delay: 0.02, life: 2.15,
                   width: 5.5 * scale, segment: 0, twinkle: true, additive: true)
        }

        // Lush glowing drawn heart breathing in the embrace, gently framing the warm hug.
        front(.init(kind: .heart, color: warmth[0], origin: center, velocity: .zero, delay: squeezes[0] - 0.12, life: 2.15,
                    size: 184 * scale, twinkle: true, spin: 0.04, swayRate: 1.8,
                    beats: squeezes.map { $0 - (squeezes[0] - 0.12) }))
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick(warmth),
                       origin: CGPoint(x: center.x + range(-140, 140) * scale, y: center.y + range(-120, 120) * scale),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 18) * scale),
                       delay: range(0.35, 1.3), life: range(1.6, 2.4), size: range(14, 28) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        for (index, time) in squeezes.enumerated() {
            cue(.squeeze, at: time, intensity: index == 0 ? 0.92 : 0.78, x: center.x, pitch: index == 0 ? 0.96 : 1.08)
            haptic(.swell, at: time, intensity: index == 0 ? 0.72 : 0.6, sharpness: 0.08, duration: index == 0 ? 0.62 : 0.72)
            light(.init(kind: .ring, color: warmth[index], origin: center, velocity: .zero, delay: time, life: 0.9, size: 235 * scale))
            let hearts = count(9)
            for heart in 0..<hearts {
                let angle = -.pi / 2 + (Double(heart) / Double(max(hearts - 1, 1)) - 0.5) * 2.4 + range(-0.1, 0.1)
                let speed = range(125, 210) * scale
                front(.init(kind: .heart, color: pick(warmth), origin: center,
                            velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 36 * scale, drag: 1.7, delay: time + 0.06, life: range(1.25, 1.75),
                            size: range(14, 24) * scale, twinkle: chance(0.4), spin: 0.15, swayRate: 2.4, phase: range(0, 6.28)))
            }
        }
        for _ in 0..<count(22) {
            let angle = range(0, 2 * .pi), reach = range(70, 160) * scale
            light(.init(kind: .star, color: pick(warmth),
                        origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: CGVector(dx: cos(angle) * 12 * scale, dy: sin(angle) * 12 * scale),
                        delay: range(0.45, 2.0), life: range(0.65, 1.1), size: range(5, 9.5) * scale,
                        spin: range(-1.5, 1.5), phase: range(0, 6.28)))
        }
        // Intimate warm pad & soothing 3-note sigh resolution (no temple gong).
        cue(.padSwell, at: 0.45, intensity: 0.55, x: center.x, pitch: 0.88)
        motif([(1.78, 1.0, 0.38), (2.02, 1.189, 0.42), (2.28, 1.498, 0.48)], x: center.x)
    }
}
