import SwiftUI

/// `firecrackers` (D157): one or two strings of pops wandering over the lower screen, red paper and smoke, then a bang.
extension EffectStage {
    // MARK: Firecrackers

    static let crackerRed = [Color(red: 0.86, green: 0.1, blue: 0.12), Color(red: 0.7, green: 0.05, blue: 0.08),
                             Color(red: 0.95, green: 0.25, blue: 0.15)]

    mutating func firecrackers() {
        let strings = chance(0.35) ? 2 : 1
        for string in 0..<strings {
            let pops = (strings == 1 ? 20 : 12) + Int(random.next() % 8)
            var point = CGPoint(x: width * range(0.15, 0.85), y: height * range(0.5, 0.82))
            var heading = range(0, 2 * .pi)
            var clock = Double(string) * range(0.08, 0.2)
            for index in 0..<pops {
                pop(at: point, time: clock, big: false)
                clock += range(0.06, 0.13)
                heading += range(-0.9, 0.9)
                point.x += cos(heading) * range(22, 44) * scale
                point.y += sin(heading) * range(16, 34) * scale
                if point.x < width * 0.08 || point.x > width * 0.92 { heading = .pi - heading; point.x = min(max(point.x, width * 0.08), width * 0.92) }
                if point.y < height * 0.38 || point.y > height * 0.9 { heading = -heading; point.y = min(max(point.y, height * 0.38), height * 0.9) }
                if index == pops - 1, string == strings - 1 {
                    let finale = clock + 0.12
                    for offset in 0..<3 {
                        let spot = CGPoint(x: point.x + range(-30, 30) * scale, y: point.y + range(-24, 24) * scale)
                        pop(at: spot, time: finale + Double(offset) * 0.05, big: true)
                    }
                    script.flashes.append(.init(time: finale, color: .white, strength: 0.14, life: 0.3))
                    cue(.bang, at: finale, intensity: 1, x: point.x)
                }
            }
        }
    }

    mutating func pop(at point: CGPoint, time: Double, big: Bool) {
        popParticles(at: point, time: time, big: big)
        if !big { cue(.pop, at: time, intensity: range(0.55, 0.95), x: point.x) }
    }

    mutating func popParticles(at point: CGPoint, time: Double, big: Bool) {
        let power = big ? 1.6 : range(0.85, 1.15)
        script.light.append(.init(kind: .flash, color: Color(red: 1, green: 0.92, blue: 0.6), origin: point, velocity: .zero,
                                  delay: time, life: big ? 0.2 : 0.13, size: 36 * scale * power))
        for _ in 0..<count(big ? 22 : 12) {
            let angle = range(0, 2 * .pi)
            let speed = range(120, 260) * scale * power
            script.light.append(.init(kind: .spark, color: chance(0.5) ? Color(red: 1, green: 0.75, blue: 0.25) : Color(red: 1, green: 0.5, blue: 0.15),
                                      origin: point, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                                      gravity: 200 * scale, drag: 4.5, delay: time, life: range(0.25, 0.45), size: 1.3 * scale, trail: 0.05))
        }
        for _ in 0..<count(big ? 8 : 4) {
            let angle = range(-.pi, 0)
            let speed = range(60, 160) * scale * power
            script.front.append(.init(kind: .confetti, color: pick(Self.crackerRed), origin: point,
                                      velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: 260 * scale, drag: 2.2,
                                      delay: time, life: range(1.1, 1.8), size: range(4, 7) * scale, trail: 0,
                                      spin: range(-9, 9), flip: range(2, 5), phase: range(0, 6)))
        }
        script.back.append(.init(kind: .smoke, color: Color(white: 0.75), origin: point,
                                 velocity: CGVector(dx: range(-12, 12) * scale, dy: -range(14, 30) * scale), drag: 0.6,
                                 delay: time + 0.02, life: range(1.2, 1.8), size: range(26, 40) * scale * power))
    }
}
