import SwiftUI

/// `celebration`: confetti from two corner cannons, one centre burst, or a shower from the top, with twinkles and
/// a chime.
extension EffectStage {
    // MARK: Celebration

    static let confettiPalettes: [[Color]] = [
        [.red, .orange, .yellow, .green, .blue, .purple, .pink],
        [Color(red: 1, green: 0.84, blue: 0.3), Color(red: 1, green: 0.95, blue: 0.75), Color(red: 0.95, green: 0.6, blue: 0.2), .white],
        [Color(red: 1, green: 0.45, blue: 0.65), Color(red: 0.6, green: 0.85, blue: 1), Color(red: 0.75, green: 1, blue: 0.8),
         Color(red: 1, green: 0.95, blue: 0.6), Color(red: 0.85, green: 0.7, blue: 1)],
        [Color(red: 0.1, green: 0.8, blue: 0.9), Color(red: 1, green: 0.3, blue: 0.5), Color(red: 1, green: 0.85, blue: 0.2), .white],
    ]

    mutating func celebration() {
        let palette = pick(Self.confettiPalettes)
        let variant = random.next() % 3
        let pieces = count(150)
        switch variant {
        case 0:  // two cannons from the bottom corners
            let left = CGPoint(x: -4, y: height * 0.92), right = CGPoint(x: width + 4, y: height * 0.92)
            let second = range(0.05, 0.2)
            cannon(from: left, aim: -.pi * range(0.28, 0.36), time: 0, pieces: pieces / 2, palette: palette)
            cannon(from: right, aim: -.pi * range(0.64, 0.72), time: second, pieces: pieces - pieces / 2, palette: palette)
        case 1:  // one burst from the bottom centre
            cannon(from: CGPoint(x: width * range(0.4, 0.6), y: height + 4), aim: -.pi / 2, time: 0, pieces: pieces, palette: palette,
                   spread: 0.55)
        default:  // a shower from the top
            for _ in 0..<pieces {
                confetti(at: CGPoint(x: width * unit(), y: -20 - 160 * unit() * scale),
                         velocity: CGVector(dx: range(-40, 40) * scale, dy: range(60, 160) * scale), time: range(0, 0.7),
                         palette: palette, gravity: 120 * scale, drag: 1.3)
            }
            cue(.cannon, at: 0, intensity: 0.5, x: width / 2)
        }
        // Second-act mid-air sparkle burst and golden star glints for a festive crescendo.
        let apex = CGPoint(x: width / 2, y: height * 0.34)
        front(.init(kind: .ring, color: pick(palette), origin: apex, velocity: .zero, delay: 0.42, life: 0.7, size: 170 * scale))
        for _ in 0..<count(26) {
            front(.init(kind: .star, color: pick(palette), origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.12, 0.65)),
                        velocity: CGVector(dx: 0, dy: range(8, 28) * scale), delay: range(0.32, 1.9), life: range(0.55, 0.95),
                        size: range(4.5, 9) * scale, spin: range(-2.5, 2.5), phase: range(0, 6.28)))
        }
        cue(.fanfare, at: 0.22, intensity: 0.68, x: width / 2, pitch: 1.12)
        cue(.applause, at: 0.72, intensity: 0.55, x: width / 2)
        cue(.shimmer, at: 1.15, intensity: 0.48, x: width * range(0.3, 0.7))
    }

    mutating func cannon(from origin: CGPoint, aim: Double, time: Double, pieces: Int, palette: [Color], spread: Double = 0.32) {
        for _ in 0..<pieces {
            let angle = aim + range(-spread, spread)
            // Fast out of the cannon, then air drag takes over: the paper peaks high and flutters down slowly (terminal ≈ 80 pt/s).
            let speed = range(1_250, 2_050) * scale
            confetti(at: origin, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), time: time + range(0, 0.06),
                     palette: palette, gravity: 260 * scale, drag: 3.2)
        }
        cue(.cannon, at: time, intensity: 0.9, x: origin.x)
    }
}
