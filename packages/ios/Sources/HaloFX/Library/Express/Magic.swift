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

    /// `lightning`: a storm darkens the screen; bolts fork down with a crack and a flash, and the thunder rolls in after each.
    mutating func lightning() {
        script.backdrop = 0.58
        script.backdropColor = Color(red: 0.05, green: 0.05, blue: 0.14)
        let electric = Color(red: 0.65, green: 0.75, blue: 1)
        // Storm clouds rolling along the top.
        for _ in 0..<count(16) {
            back(.init(kind: .smoke, color: Color(red: 0.2, green: 0.22, blue: 0.3), origin: CGPoint(x: width * range(-0.1, 1.1), y: height * range(-0.04, 0.1)),
                       velocity: CGVector(dx: range(-12, 12) * scale, dy: 0), delay: range(0, 0.6), life: range(3.0, 3.6), size: range(70, 120) * scale))
        }
        var strikes = [0.35, 1.55]
        if intensity == .epic || chance(0.5) { strikes.append(2.45) }
        for (index, time) in strikes.enumerated() {
            let start = CGPoint(x: width * range(0.2, 0.8), y: -10 * scale)
            let end = CGPoint(x: start.x + width * range(-0.25, 0.25), y: height * range(0.55, 0.85))
            let path = boltPath(from: start, to: end, kinks: 9, jitter: 38 * scale)
            light(.init(kind: .bolt, color: electric, origin: start, velocity: .zero, delay: time, life: 0.5, size: 2.2 * scale,
                        phase: range(0, 6.28), points: path))
            // A fork or two off the main bolt.
            for _ in 0..<(index == 0 ? 2 : 1) {
                let from = path[Int(random.next() % UInt64(path.count - 3)) + 1]
                let to = CGPoint(x: from.x + range(-120, 120) * scale, y: from.y + range(80, 200) * scale)
                light(.init(kind: .bolt, color: electric, origin: from, velocity: .zero, delay: time + 0.03, life: 0.35, size: 1.3 * scale,
                            phase: range(0, 6.28), points: boltPath(from: from, to: to, kinks: 5, jitter: 22 * scale)))
            }
            script.flashes.append(.init(time: time, color: Color(red: 0.85, green: 0.9, blue: 1), strength: 0.55, life: 0.22))
            script.flashes.append(.init(time: time + 0.12, color: Color(red: 0.85, green: 0.9, blue: 1), strength: 0.3, life: 0.15))
            shake(at: time + 0.04, amplitude: index == 0 ? 7.5 : 5.5, life: 0.3, frequency: 28)
            cue(.zap, at: time, intensity: 0.9, x: start.x, pitch: index == 0 ? 1.0 : 1.12)
            cue(.thunder, at: time + 0.15, intensity: index == 0 ? 0.95 : 0.8, x: end.x)
            for _ in 0..<count(18) {
                let angle = range(-.pi, 0), speed = range(80, 220) * scale
                light(.init(kind: .spark, color: electric, origin: end, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 300 * scale, drag: 2, delay: time + 0.02, life: range(0.3, 0.6), size: range(1, 1.8) * scale, twinkle: true))
            }
        }
        // A light rain through the storm.
        for _ in 0..<count(45) {
            let speed = height * range(1.2, 1.5)
            front(.init(kind: .drop, color: electric.opacity(0.45), origin: CGPoint(x: width * range(-0.1, 1.1), y: -height * range(0.02, 0.2)),
                        velocity: CGVector(dx: -speed * 0.1, dy: speed), delay: range(0.3, 3.2), life: range(0.6, 0.9),
                        size: range(0.8, 1.3) * scale, trail: 0.04))
        }
    }

    /// `aurora`: the sky goes dark and curtains of green, teal and violet light ripple across it among the stars.
    mutating func aurora() {
        script.backdrop = 0.72
        script.backdropColor = Color(red: 0.01, green: 0.03, blue: 0.1)
        let curtains = [Color(red: 0.25, green: 1, blue: 0.6), Color(red: 0.2, green: 0.85, blue: 0.9), Color(red: 0.65, green: 0.4, blue: 1),
                        Color(red: 0.4, green: 1, blue: 0.75)]
        for index in 0..<4 {
            back(.init(kind: .ribbon, color: curtains[index], origin: CGPoint(x: 0, y: height * (0.1 + 0.08 * Double(index)) + range(-20, 20) * scale),
                       velocity: CGVector(dx: 0, dy: range(-6, 6) * scale), delay: 0.1 + Double(index) * 0.35, life: range(3.0, 3.6),
                       size: height * range(0.22, 0.32), sway: range(18, 34) * scale, swayRate: range(0.5, 1.1), phase: range(0, 6.28)))
        }
        // Shimmering vertical northern-light pillars drifting through the curtains.
        for index in 0..<4 {
            let x = width * (0.16 + 0.22 * Double(index))
            back(.init(kind: .beam, color: curtains[index], origin: CGPoint(x: x, y: height * 0.04),
                       velocity: CGVector(dx: 0, dy: 1), delay: 0.25 + Double(index) * 0.25, life: 3.3,
                       size: height * 0.55, trail: 0.16, sway: 0.08, swayRate: 0.8, phase: Double(index) * 1.4))
        }
        for _ in 0..<count(70) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.8)), velocity: .zero,
                        delay: range(0, 0.8), life: range(3.2, 3.9), size: range(0.6, 1.5) * scale, twinkle: true))
        }
        for _ in 0..<count(10) {
            front(.init(kind: .star, color: pick(curtains), origin: CGPoint(x: width * range(0.05, 0.95), y: height * range(0.1, 0.6)), velocity: .zero,
                        delay: range(0.6, 3.0), life: range(0.7, 1.1), size: range(4, 7) * scale, spin: range(-1, 1), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.45, x: width / 2)
        cue(.harp, at: 0.55, intensity: 0.45, x: width * 0.35, pitch: 0.78)
        cue(.shimmer, at: 1.85, intensity: 0.42, x: width * 0.68)
    }
}
