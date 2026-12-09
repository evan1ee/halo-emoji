import Foundation
import HaloFXCore

/// `hug`: warm golden-rose arms of calligraphic light wrap in from opposite edges to embrace a glowing breathing heart,
/// with two tender physical squeeze swells, intimate harmonic warmth, and tiny hearts blooming outward.
extension EffectStage {
    package static let hugGlyphs = ["🤗", "💗", "💞"]  // l10n:exempt: emoji drawn as particles
    package static let hugWarmth: [[EffectColor]] = [
        [EffectColor(red: 0.94, green: 0.36, blue: 0.34), EffectColor(red: 0.94, green: 0.58, blue: 0.24)],
        [EffectColor(red: 0.92, green: 0.32, blue: 0.56), EffectColor(red: 0.94, green: 0.52, blue: 0.36)],
        [EffectColor(red: 0.82, green: 0.36, blue: 0.88), EffectColor(red: 0.94, green: 0.44, blue: 0.58)],
    ]

    package mutating func hug() {
        script.acousticSpace = .intimate
        let warmth = pick(Self.hugWarmth)
        let center = CGPoint(x: width / 2, y: height * 0.45)
        let squeezes = [0.55, 1.32]

        // Enveloping honey-peach embrace vignette closing gently around the viewer (distinct from `heart`: zero center heart, zero bokeh, zero rings).
        vignette(at: 0.10, color: warmth[0], strength: 0.34, life: 2.9)

        // Two warm curved embracing ribbon-arms sweeping inward from opposite edges and crossing into a protective cocoon.
        for (index, side) in [-1.0, 1.0].enumerated() {
            let startPoint = CGPoint(x: center.x + side * width * 0.68, y: center.y + range(-14, 14) * scale)
            let meetPoint = CGPoint(x: center.x + side * 18 * scale, y: center.y)
            back(.init(kind: .glow, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0, life: 2.8, size: 245 * scale,
                       motion: .spring(target: meetPoint, stiffness: 4.8, damping: 3.3)))
            back(.init(kind: .arc, color: warmth[index], origin: startPoint, velocity: .zero,
                       delay: 0.05, life: 2.5, size: 118 * scale, trail: .pi * 0.85,
                       sway: 14 * scale, phase: side < 0 ? 0 : .pi,
                       motion: .spring(target: center, stiffness: 5.0, damping: 3.4)))
            // Layered calligraphic wrap-around arms crossing smoothly past center like a real embrace.
            for strand in 0..<2 {
                var armPts: [CGPoint] = []
                let verticalSign = (side < 0 ? -1.0 : 1.0) * (strand == 0 ? 1.0 : -0.75)
                for step in 0...20 {
                    let u = Double(step) / 20.0
                    let x = (side < 0 ? -16 : width + 16) - side * (width * 0.78) * u
                    let y = center.y + sin(u * .pi * 1.12) * 62 * scale * verticalSign + (Double(strand) - 0.5) * 18 * scale
                    armPts.append(CGPoint(x: x, y: y))
                }
                stroke(points: armPts, color: warmth[index], delay: 0.02 + Double(strand) * 0.08, life: 2.45,
                       width: (strand == 0 ? 7.5 : 4.2) * scale, segment: 0, twinkle: true, additive: false)
            }
        }
        // Two gentle physical squeeze pulses radiating warm golden-peach comfort & tender rising warmth sparks.
        for (index, time) in squeezes.enumerated() {
            cue(.squeeze, at: time, intensity: index == 0 ? 0.90 : 0.76, x: center.x, pitch: index == 0 ? 0.96 : 1.08)
            haptic(.swell, at: time, intensity: index == 0 ? 0.68 : 0.56, sharpness: 0.08, duration: index == 0 ? 0.64 : 0.72)
            back(.init(kind: .glow, color: warmth[index], origin: center, velocity: .zero, delay: time, life: 1.05, size: 265 * scale))
            // Affectionate tiny coral-peach hearts floating up from the center of the embrace on each squeeze (distinct from `heart`).
            for _ in 0..<count(7) {
                let spreadX = range(-44, 44) * scale
                front(.init(kind: .heart, color: pick(warmth),
                            origin: CGPoint(x: center.x + spreadX, y: center.y + range(-18, 22) * scale),
                            velocity: EffectVector(dx: spreadX * 0.65, dy: -range(65, 130) * scale),
                            drag: 1.15, delay: time + range(0.02, 0.22), life: range(1.1, 1.55),
                            size: range(10, 16) * scale, phase: range(0, 6.28),
                            motion: .wave(amplitude: range(6, 14) * scale, frequency: range(2.2, 3.6))))
            }
            for _ in 0..<count(12) {
                let angle = range(0, 2 * .pi)
                let speed = range(70, 155) * scale
                front(.init(kind: .star, color: pick(warmth), origin: center,
                            velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 24 * scale),
                            drag: 1.8, delay: time + 0.04, life: range(1.0, 1.55),
                            size: range(4.5, 8.5) * scale, spin: range(-1.4, 1.4), phase: range(0, 6.28)))
            }
        }
        // Warm golden comfort dust drifting softly upward around the embrace.
        for _ in 0..<count(24) {
            let angle = range(0, 2 * .pi), reach = range(55, 165) * scale
            light(.init(kind: .spark, color: pick(warmth),
                        origin: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                        velocity: EffectVector(dx: cos(angle) * 10 * scale, dy: -range(10, 28) * scale),
                        delay: range(0.35, 2.0), life: range(0.85, 1.35), size: range(1.6, 3.0) * scale, twinkle: true))
        }
        cue(.padSwell, at: 0.42, intensity: 0.54, x: center.x, pitch: 0.88)
        motif([(1.78, 1.0, 0.38), (2.04, 1.189, 0.42), (2.32, 1.498, 0.46)], kind: .harp, x: center.x)
    }
}
