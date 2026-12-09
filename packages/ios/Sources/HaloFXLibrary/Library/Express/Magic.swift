import Foundation
import HaloFXCore

/// Express magic effects: lightning and the aurora.
extension EffectStage {
    /// A jagged bolt from `start` down to `end`, in screen points (each kink placed by the stage, so it is the same everywhere).
    package mutating func boltPath(from start: CGPoint, to end: CGPoint, kinks: Int, jitter: Double) -> [CGPoint] {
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
    package mutating func lightning() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.62
        script.backdropColor = EffectColor(red: 0.04, green: 0.05, blue: 0.14)
        let electric = EffectColor(red: 0.65, green: 0.78, blue: 1)
        for _ in 0..<count(16) {
            back(.init(kind: .smoke, color: EffectColor(red: 0.18, green: 0.2, blue: 0.3), origin: CGPoint(x: width * range(-0.1, 1.1), y: height * range(-0.04, 0.1)),
                       velocity: EffectVector(dx: range(-12, 12) * scale, dy: 0), delay: range(0, 0.4), life: range(2.4, 2.8), size: range(72, 122) * scale))
        }
        var strikes = [0.28, 1.38]
        if intensity == .epic || chance(0.5) { strikes.append(2.15) }
        for (index, time) in strikes.enumerated() {
            let start = CGPoint(x: width * range(0.2, 0.8), y: -10 * scale)
            let end = CGPoint(x: start.x + width * range(-0.25, 0.25), y: height * range(0.55, 0.85))
            let path = boltPath(from: start, to: end, kinks: 9, jitter: 38 * scale)
            light(.init(kind: .bolt, color: electric, origin: start, velocity: .zero, delay: time, life: 0.50, size: 2.3 * scale,
                        phase: range(0, 6.28), points: path))
            for _ in 0..<(index == 0 ? 3 : 2) {
                let from = path[Int(random.next() % UInt64(path.count - 3)) + 1]
                let to = CGPoint(x: from.x + range(-125, 125) * scale, y: from.y + range(75, 195) * scale)
                light(.init(kind: .bolt, color: electric, origin: from, velocity: .zero, delay: time + 0.03, life: 0.34, size: 1.2 * scale,
                            phase: range(0, 6.28), points: boltPath(from: from, to: to, kinks: 5, jitter: 22 * scale)))
            }
            light(.init(kind: .ring, color: electric, origin: end, velocity: .zero, delay: time + 0.02, life: 0.42, size: 95 * scale, flip: 0.35))
            vignette(at: time, color: electric, strength: 0.34, life: 0.48)
            script.flashes.append(.init(time: time, color: EffectColor(red: 0.86, green: 0.92, blue: 1), strength: 0.56, life: 0.22))
            script.flashes.append(.init(time: time + 0.12, color: EffectColor(red: 0.86, green: 0.92, blue: 1), strength: 0.32, life: 0.15))
            shake(at: time + 0.03, amplitude: index == 0 ? 8.5 : 6.0, life: 0.32, frequency: 30)
            cue(.zap, at: time, intensity: 0.94, x: start.x, pitch: index == 0 ? 0.96 : 1.16)
            haptic(.tap, at: time, intensity: 0.95, sharpness: 0.98, duration: 0.04)
            cue(.thunder, at: time + 0.15, intensity: index == 0 ? 0.96 : 0.82, x: end.x, pitch: index == 0 ? 0.88 : 1.05)
            haptic(.thud, at: time + 0.16, intensity: index == 0 ? 0.86 : 0.68, sharpness: 0.16, duration: 0.42)
            for _ in 0..<count(20) {
                let angle = range(-.pi, 0), speed = range(80, 240) * scale
                light(.init(kind: .spark, color: electric, origin: end, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            gravity: 300 * scale, drag: 2, delay: time + 0.02, life: range(0.3, 0.62), size: range(1.1, 1.9) * scale, twinkle: true))
            }
        }
        // Subtle distant sheet-lightning glow near the storm's close so there is zero dead tail.
        script.flashes.append(.init(time: 2.35, color: EffectColor(red: 0.72, green: 0.84, blue: 1), strength: 0.22, life: 0.18))
        for _ in 0..<count(48) {
            let speed = height * range(1.2, 1.52)
            front(.init(kind: .drop, color: electric.opacity(0.45), origin: CGPoint(x: width * range(-0.1, 1.1), y: -height * range(0.02, 0.2)),
                        velocity: EffectVector(dx: -speed * 0.1, dy: speed), delay: range(0.2, 2.35), life: range(0.55, 0.82),
                        size: range(0.8, 1.3) * scale, trail: 0.04))
        }
    }

    /// `aurora`: silent Arctic wonder — six tall, silky overlapping emerald, polar-teal, and ultraviolet curtains
    /// undulating in complementary phases across a crisp starry polar night (zero geometric triangle beam cones),
    /// cathedral harmonic choir, and a barely-there cosmic breath haptic.
    package mutating func aurora() {
        script.acousticSpace = .cathedral
        script.backdrop = 0.78
        script.backdropColor = EffectColor(red: 0.01, green: 0.025, blue: 0.09)
        let curtains = [
            EffectColor(red: 0.14, green: 0.96, blue: 0.58),
            EffectColor(red: 0.16, green: 0.84, blue: 0.92),
            EffectColor(red: 0.62, green: 0.34, blue: 0.98),
            EffectColor(red: 0.32, green: 1.0, blue: 0.72),
            EffectColor(red: 0.22, green: 0.68, blue: 1.0),
            EffectColor(red: 0.74, green: 0.36, blue: 0.92),
        ]
        vignette(at: 0.2, color: curtains[0], strength: 0.18, life: 3.7)
        for index in 0..<6 {
            let dir = index % 2 == 0 ? 1.0 : -1.0
            let ribbon = EffectScript.Particle(
                kind: .ribbon, color: curtains[index],
                origin: CGPoint(x: 0, y: height * (0.06 + 0.055 * Double(index)) + range(-14, 14) * scale),
                velocity: EffectVector(dx: 0, dy: range(-5, 5) * scale),
                delay: 0.06 + Double(index) * 0.22, life: range(3.1, 3.65),
                size: height * range(0.24, 0.36), twinkle: true, sway: range(22, 42) * scale,
                swayRate: range(0.55, 1.1) * dir, phase: range(0, 6.28)
            )
            if index < 4 { back(ribbon) } else { light(ribbon) }
        }
        for _ in 0..<count(76) {
            light(.init(kind: .spark, color: .white, origin: CGPoint(x: width * unit(), y: height * range(0, 0.82)), velocity: .zero,
                        delay: range(0, 0.75), life: range(3.2, 3.9), size: range(0.6, 1.65) * scale, twinkle: true))
        }
        for _ in 0..<count(10) {
            light(.init(kind: .star, color: pick(curtains), origin: CGPoint(x: width * range(0.06, 0.94), y: height * range(0.1, 0.56)), velocity: .zero,
                        delay: range(0.45, 2.8), life: range(0.7, 1.1), size: range(3.6, 6.8) * scale, spin: range(-0.8, 0.8), phase: range(0, 6.28)))
        }
        cue(.breeze, at: 0, intensity: 0.28, x: width / 2, pitch: 0.84)
        cue(.padSwell, at: 0.16, intensity: 0.54, x: width * 0.38, pitch: 0.72)
        cue(.crystalChoir, at: 0.92, intensity: 0.48, x: width * 0.62, pitch: 0.96)
        cue(.padSwell, at: 1.75, intensity: 0.44, x: width / 2, pitch: 0.96)
        haptic(.swell, at: 0.35, intensity: 0.09, sharpness: 0.06, duration: 0.85)
    }
}
