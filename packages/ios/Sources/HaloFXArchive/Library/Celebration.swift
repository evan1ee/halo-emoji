import Foundation
import HaloFXCore

/// `celebration`: luminous confetti cannons with twirling ribbon streamers, diamond glints, a bespoke joyous major-9th
/// chime motif, crowd cheers, and punchy cannon haptics.
extension EffectStage {
    // MARK: Celebration

    package static let confettiPalettes: [[EffectColor]] = [
        [.red, .orange, .yellow, .green, .blue, .purple, .pink],
        [EffectColor(red: 1, green: 0.84, blue: 0.3), EffectColor(red: 1, green: 0.95, blue: 0.75), EffectColor(red: 0.95, green: 0.6, blue: 0.2), .white],
        [EffectColor(red: 1, green: 0.45, blue: 0.65), EffectColor(red: 0.6, green: 0.85, blue: 1), EffectColor(red: 0.75, green: 1, blue: 0.8),
         EffectColor(red: 1, green: 0.95, blue: 0.6), EffectColor(red: 0.85, green: 0.7, blue: 1)],
        [EffectColor(red: 0.1, green: 0.8, blue: 0.9), EffectColor(red: 1, green: 0.3, blue: 0.5), EffectColor(red: 1, green: 0.85, blue: 0.2), .white],
    ]

    package mutating func celebration() {
        script.acousticSpace = .studio
        let palette = pick(Self.confettiPalettes)
        let variant = random.next() % 3
        let pieces = count(145)
        switch variant {
        case 0:  // two cannons from the bottom corners
            let left = CGPoint(x: -4, y: height * 0.92), right = CGPoint(x: width + 4, y: height * 0.92)
            let second = range(0.06, 0.18)
            cannon(from: left, aim: -.pi * range(0.28, 0.36), time: 0, pieces: pieces / 2, palette: palette)
            cannon(from: right, aim: -.pi * range(0.64, 0.72), time: second, pieces: pieces - pieces / 2, palette: palette)
        case 1:  // one burst from the bottom centre
            cannon(from: CGPoint(x: width * range(0.4, 0.6), y: height + 4), aim: -.pi / 2, time: 0, pieces: pieces, palette: palette,
                   spread: 0.55)
        default:  // a shower from the top
            for _ in 0..<pieces {
                confetti(at: CGPoint(x: width * unit(), y: -20 - 160 * unit() * scale),
                         velocity: EffectVector(dx: range(-40, 40) * scale, dy: range(60, 160) * scale), time: range(0, 0.7),
                         palette: palette, gravity: 120 * scale, drag: 1.3)
            }
            cue(.cannon, at: 0, intensity: 0.65, x: width / 2, pitch: 1.08)
            haptic(.thud, at: 0, intensity: 0.72, sharpness: 0.65, duration: 0.1)
        }
        // Crisp curling foil ribbon streamers (confetti trail: 2) launched from both corners — zero laser wire or neon ring.
        for side in [-1.0, 1.0] {
            let origin = CGPoint(x: side < 0 ? width * 0.08 : width * 0.92, y: height * 0.92)
            for _ in 0..<count(10) {
                let angle = (side < 0 ? -.pi * 0.32 : -.pi * 0.68) + range(-0.24, 0.24)
                let speed = range(920, 1_480) * scale
                front(.init(kind: .confetti, color: pick(palette), origin: origin,
                            velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 220 * scale, drag: 2.6, delay: (side < 0 ? 0.02 : 0.12) + range(0, 0.08),
                            life: range(2.3, 3.0), size: range(6.5, 9.5) * scale, trail: 2,
                            spin: range(-6, 6), flip: range(1.4, 3.2), sway: range(10, 22) * scale, swayRate: range(2.2, 4.4),
                            phase: range(0, 6.28)))
            }
        }
        // Warm apex glow + glittering front-layer stars (zero shockwave ring).
        let apex = CGPoint(x: width / 2, y: height * 0.34)
        back(.init(kind: .glow, color: pick(palette), origin: apex, velocity: .zero, delay: 0.25, life: 1.9, size: 175 * scale))
        for _ in 0..<count(28) {
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.12, 0.65)),
                        velocity: EffectVector(dx: 0, dy: range(8, 28) * scale), delay: range(0.3, 1.9), life: range(0.55, 0.95),
                        size: range(4.5, 9.5) * scale, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }
        cue(.fanfare, at: 0.22, intensity: 0.72, x: width / 2, pitch: 1.06)
        cue(.applause, at: 0.56, intensity: 0.62, x: width / 2, pitch: 1.05)
        cue(.shimmer, at: 1.05, intensity: 0.46, x: width * range(0.3, 0.7), pitch: 1.18)
        haptic(.flutter, at: 0.55, intensity: 0.36, sharpness: 0.82, duration: 0.32)
        // Advanced materials: gold/silver sheets flash like foil as they flip; coloured sheets shade like paper.
        script.assignSheetMaterials()
    }

    package mutating func cannon(from origin: CGPoint, aim: Double, time: Double, pieces: Int, palette: [EffectColor], spread: Double = 0.32) {
        light(.init(kind: .flash, color: pick(palette), origin: origin, velocity: .zero, delay: time, life: 0.22, size: 62 * scale))
        for idx in 0..<pieces {
            let angle = aim + range(-spread, spread)
            let speed = range(1_250, 2_050) * scale
            if idx % 9 == 0 {
                front(.init(kind: .confetti, color: pick(palette), origin: origin,
                            velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 260 * scale, drag: 3.2,
                            delay: time + range(0, 0.06), life: range(2.4, 3.1), size: range(6, 9) * scale, trail: 10,
                            spin: range(-7, 7), flip: range(1.2, 3.5), sway: range(6, 18) * scale, swayRate: range(2, 5),
                            phase: range(0, 6.28)))
            } else {
                confetti(at: origin, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: time + range(0, 0.06),
                         palette: palette, gravity: 260 * scale, drag: 3.2)
            }
        }
        cue(.cannon, at: time, intensity: 0.92, x: origin.x, pitch: range(0.94, 1.12))
        haptic(.thud, at: time, intensity: 0.82, sharpness: 0.62, duration: 0.11)
    }
}
