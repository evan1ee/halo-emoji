import SwiftUI

/// Express magic effects: lightning and the aurora.
extension EffectStage {
    /// A jagged bolt from `start` down to `end`, in screen points (each kink placed by the stage, so it is the same everywhere).
    mutating func boltPath(from start: CGPoint, to end: CGPoint, kinks: Int, jitter: Double) -> [CGPoint] {
        var points = [start]
        for step in 1..<kinks {
            let along = Double(step) / Double(kinks)
            points.append(CGPoint(x: start.x + (end.x - start.x) * along + range(-jitter, jitter),
                                  y: start.y + (end.y - start.y) * along + range(-jitter, jitter) * 0.3))
        }
        points.append(end)
        return points
    }

    /// `lightning`: visceral rolling thunderstorm — dark storm clouds, forked electric bolts, double strobe flashes,
    /// electric cyan vignette, razor-sharp crack haptics followed by deep rolling thunder rumble.
    mutating func lightning() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.62
        script.backdropColor = Color(red: 0.04, green: 0.05, blue: 0.14)
        let electric = Color(red: 0.65, green: 0.78, blue: 1)
        for _ in 0..<count(16) {
            back(.init(kind: .smoke, color: Color(red: 0.18, green: 0.2, blue: 0.3), origin: CGPoint(x: width * range(-0.1, 1.1), y: height * range(-0.04, 0.1)),
                       velocity: CGVector(dx: range(-12, 12) * scale, dy: 0), delay: range(0, 0.6), life: range(3.1, 3.7), size: range(72, 122) * scale))
        }
        var strikes = [0.32, 1.52]
        if intensity == .epic || chance(0.5) { strikes.append(2.42) }
        for (index, time) in strikes.enumerated() {
            let start = CGPoint(x: width * range(0.2, 0.8), y: -10 * scale)
            let end = CGPoint(x: start.x + width * range(-0.25, 0.25), y: height * range(0.55, 0.85))
            let path = boltPath(from: start, to: end, kinks: 9, jitter: 38 * scale)
            light(.init(kind: .bolt, color: electric, origin: start, velocity: .zero, delay: time, life: 0.52, size: 2.3 * scale,
                        phase: range(0, 6.28), points: path))
            for _ in 0..<(index == 0 ? 2 : 1) {
                let from = path[Int(random.next() % UInt64(path.count - 3)) + 1]
                let to = CGPoint(x: from.x + range(-120, 120) * scale, y: from.y + range(80, 200) * scale)
                light(.init(kind: .bolt, color: electric, origin: from, velocity: .zero, delay: time + 0.03, life: 0.36, size: 1.3 * scale,
                            phase: range(0, 6.28), points: boltPath(from: from, to: to, kinks: 5, jitter: 22 * scale)))
            }
            light(.init(kind: .ring, color: electric, origin: end, velocity: .zero, delay: time + 0.02, life: 0.45, size: 95 * scale, flip: 0.35))
            vignette(at: time, color: electric, strength: 0.34, life: 0.52)
            script.flashes.append(.init(time: time, color: Color(red: 0.86, green: 0.92, blue: 1), strength: 0.56, life: 0.22))
            script.flashes.append(.init(time: time + 0.12, color: Color(red: 0.86, green: 0.92, blue: 1), strength: 0.32, life: 0.15))
            shake(at: time + 0.03, amplitude: index == 0 ? 8.5 : 6.0, life: 0.32, frequency: 30)
            cue(.zap, at: time, intensity: 0.94, x: start.x, pitch: index == 0 ? 0.96 : 1.16)
            haptic(.tap, at: time, intensity: 0.95, sharpness: 0.98, duration: 0.04)
            cue(.thunder, at: time + 0.15, intensity: index == 0 ? 0.96 : 0.82, x: end.x, pitch: index == 0 ? 0.88 : 1.05)
            haptic(.thud, at: time + 0.16, intensity: index == 0 ? 0.86 : 0.68, sharpness: 0.16, duration: 0.42)
            for _ in 0..<count(20) {
                let angle = range(-.pi, 0), speed = range(80, 240) * scale
                light(.init(kind: .spark, color: electric, origin: end, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 300 * scale, drag: 2, delay: time + 0.02, life: range(0.3, 0.65), size: range(1.1, 1.9) * scale, twinkle: true))
            }
        }
        for _ in 0..<count(48) {
            let speed = height * range(1.2, 1.52)
            front(.init(kind: .drop, color: electric.opacity(0.45), origin: CGPoint(x: width * range(-0.1, 1.1), y: -height * range(0.02, 0.2)),
                        velocity: CGVector(dx: -speed * 0.1, dy: speed), delay: range(0.25, 3.2), life: range(0.6, 0.9),
                        size: range(0.8, 1.3) * scale, trail: 0.04))
        }
    }

    /// `aurora`: Arctic wonder — five rippling emerald/cyan/violet sky curtains, additive vertical light pillars,
    /// polar starfield, lush cathedral harmonic choir, and awe-inspiring slow cosmic wave haptics.
    mutating func aurora() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.75
        script.backdropColor = Color(red: 0.01, green: 0.03, blue: 0.1)
        let curtains = [Color(red: 0.22, green: 1, blue: 0.6), Color(red: 0.18, green: 0.86, blue: 0.94), Color(red: 0.68, green: 0.38, blue: 1),
                        Color(red: 0.38, green: 1, blue: 0.78), Color(red: 0.28, green: 0.62, blue: 1)]
        vignette(at: 0.2, color: curtains[0], strength: 0.2, life: 3.8)
        for index in 0..<5 {
            back(.init(kind: .ribbon, color: curtains[index], origin: CGPoint(x: 0, y: height * (0.08 + 0.075 * Double(index)) + range(-18, 18) * scale),
                       velocity: CGVector(dx: 0, dy: range(-6, 6) * scale), delay: 0.08 + Double(index) * 0.28, life: range(3.1, 3.7),
                       size: height * range(0.22, 0.34), sway: range(18, 36) * scale, swayRate: range(0.55, 1.15), phase: range(0, 6.28)))
        }
        for index in 0..<5 {
            let x = width * (0.12 + 0.19 * Double(index))
            light(.init(kind: .beam, color: curtains[index], origin: CGPoint(x: x, y: height * 0.03),
                        velocity: CGVector(dx: 0, dy: 1), delay: 0.2 + Double(index) * 0.22, life: 3.4,
                        size: height * 0.56, trail: 0.15, sway: 0.08, swayRate: 0.8, phase: Double(index) * 1.4))
        }
        for _ in 0..<count(72) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.8)), velocity: .zero,
                        delay: range(0, 0.8), life: range(3.2, 4.0), size: range(0.6, 1.6) * scale, twinkle: true))
        }
        for _ in 0..<count(12) {
            light(.init(kind: .star, color: pick(curtains), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.6)), velocity: .zero,
                        delay: range(0.5, 3.0), life: range(0.7, 1.1), size: range(4, 7.5) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.34, x: width / 2, pitch: 0.85)
        cue(.padSwell, at: 0.18, intensity: 0.56, x: width * 0.38, pitch: 0.72)
        cue(.crystalChoir, at: 0.95, intensity: 0.48, x: width * 0.62, pitch: 0.96)
        cue(.padSwell, at: 1.75, intensity: 0.46, x: width / 2, pitch: 0.96)
        haptic(.swell, at: 0.25, intensity: 0.26, sharpness: 0.08, duration: 0.9)
        haptic(.swell, at: 1.8, intensity: 0.22, sharpness: 0.1, duration: 0.85)
    }
}
