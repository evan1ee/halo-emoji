import Foundation
import HaloFXCore

/// `firecrackers`: burning golden fuses racing across the lower screen, rapid pitched red-paper pops and smoke,
/// then a crisp suspense beat into a fiery three-way festive bang.
extension EffectStage {
    // MARK: Firecrackers

    package static let crackerRed = [EffectColor(red: 0.88, green: 0.1, blue: 0.12), EffectColor(red: 0.72, green: 0.05, blue: 0.08),
                             EffectColor(red: 0.98, green: 0.28, blue: 0.15), EffectColor(red: 1, green: 0.82, blue: 0.25)]

    package mutating func firecrackers() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.20
        script.backdropColor = EffectColor(red: 0.08, green: 0.03, blue: 0.02)
        let strings = chance(0.35) ? 2 : 1
        for string in 0..<strings {
            let pops = (strings == 1 ? 20 : 12) + Int(random.next() % 7)
            var point = CGPoint(x: width * range(0.15, 0.85), y: height * range(0.5, 0.82))
            var heading = range(0, 2 * .pi)
            let startClock = Double(string) * range(0.08, 0.18)
            var clock = startClock
            var fusePoints: [CGPoint] = [point]
            for index in 0..<pops {
                pop(at: point, time: clock, big: false)
                clock += range(0.058, 0.118)
                heading += range(-0.9, 0.9)
                point.x += cos(heading) * range(22, 44) * scale
                point.y += sin(heading) * range(16, 34) * scale
                if point.x < width * 0.08 || point.x > width * 0.92 { heading = .pi - heading; point.x = min(max(point.x, width * 0.08), width * 0.92) }
                if point.y < height * 0.38 || point.y > height * 0.9 { heading = -heading; point.y = min(max(point.y, height * 0.38), height * 0.9) }
                fusePoints.append(point)
                if index == pops - 1, string == strings - 1 {
                    let finale = clock + 0.15
                    for offset in 0..<3 {
                        let spot = CGPoint(x: point.x + range(-32, 32) * scale, y: point.y + range(-24, 24) * scale)
                        pop(at: spot, time: finale + Double(offset) * 0.045, big: true)
                    }
                    vignette(at: finale, color: EffectColor(red: 1, green: 0.35, blue: 0.12), strength: 0.24, life: 0.7)
                    script.flashes.append(.init(time: finale, color: EffectColor(red: 1, green: 0.92, blue: 0.76), strength: 0.2, life: 0.32))
                    shake(at: finale, amplitude: 7.5, life: 0.36, frequency: 34)
                    haptic(.thud, at: finale, intensity: 1.0, sharpness: 0.55, duration: 0.26)
                    cue(.bang, at: finale, intensity: 1, x: point.x, pitch: 0.92)
                    cue(.bassDrop, at: finale + 0.02, intensity: 0.72, x: point.x, pitch: 0.95)
                    cue(.crackle, at: finale + 0.2, intensity: 0.7, x: point.x, pitch: 1.12)
                }
            }
            // Glowing sizzling fuse burning along the cracker braid ahead of the pops.
            stroke(points: fusePoints, color: EffectColor(red: 1, green: 0.72, blue: 0.2),
                   delay: max(0, startClock - 0.04), life: max(0.3, clock - startClock + 0.15),
                   width: 2.6 * scale, segment: 0.22, twinkle: true, additive: true)
        }
    }

    package mutating func pop(at point: CGPoint, time: Double, big: Bool) {
        popParticles(at: point, time: time, big: big)
        if !big {
            cue(.pop, at: time, intensity: range(0.58, 0.95), x: point.x, pitch: range(0.78, 1.42))
        }
    }

    package mutating func popParticles(at point: CGPoint, time: Double, big: Bool) {
        let power = big ? 1.65 : range(0.85, 1.15)
        script.light.append(.init(kind: .flash, color: EffectColor(red: 1, green: 0.92, blue: 0.6), origin: point, velocity: .zero,
                                  delay: time, life: big ? 0.24 : 0.13, size: 40 * scale * power))
        if big {
            light(.init(kind: .flame, color: EffectColor(red: 1, green: 0.44, blue: 0.14), origin: point,
                        velocity: EffectVector(dx: 0, dy: -35 * scale), delay: time, life: 0.42, size: 24 * scale, phase: range(0, 6.28)))
        }
        for _ in 0..<count(big ? 22 : 12) {
            let angle = range(0, 2 * .pi)
            let speed = range(120, 260) * scale * power
            script.light.append(.init(kind: .spark, color: chance(0.5) ? EffectColor(red: 1, green: 0.78, blue: 0.25) : EffectColor(red: 1, green: 0.48, blue: 0.14),
                                      origin: point, velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                                      gravity: 200 * scale, drag: 4.5, delay: time, life: range(0.25, 0.45), size: 1.3 * scale, trail: 0.05))
        }
        for _ in 0..<count(big ? 8 : 4) {
            let angle = range(-.pi, 0)
            let speed = range(60, 160) * scale * power
            script.front.append(.init(kind: .confetti, color: pick(Self.crackerRed), origin: point,
                                      velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 260 * scale, drag: 2.2,
                                      delay: time, life: range(1.1, 1.8), size: range(4, 7) * scale, trail: 0,
                                      spin: range(-9, 9), flip: range(2, 5), phase: range(0, 6)))
        }
        script.back.append(.init(kind: .smoke, color: EffectColor(white: 0.78), origin: point,
                                 velocity: EffectVector(dx: range(-12, 12) * scale, dy: -range(14, 30) * scale), drag: 0.6,
                                 delay: time + 0.02, life: range(1.2, 1.8), size: range(26, 40) * scale * power))
    }
}
