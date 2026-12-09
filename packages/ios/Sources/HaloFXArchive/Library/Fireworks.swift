import Foundation
import HaloFXCore

/// `fireworks`: rockets with trails and drips, then 4–6 shells of seven kinds (peony, chrysanthemum, willow, ring,
/// palm, heart, glitter), tinted smoke plumes, a breath of anticipation, and a grand golden willow finale.
extension EffectStage {
    // MARK: Fireworks

    package static let shellColors: [[EffectColor]] = [
        [EffectColor(red: 1, green: 0.25, blue: 0.3), EffectColor(red: 1, green: 0.6, blue: 0.2)],
        [EffectColor(red: 0.3, green: 0.6, blue: 1), EffectColor(red: 0.6, green: 0.95, blue: 1)],
        [EffectColor(red: 0.3, green: 1, blue: 0.5), EffectColor(red: 0.9, green: 1, blue: 0.4)],
        [EffectColor(red: 0.85, green: 0.4, blue: 1), EffectColor(red: 1, green: 0.55, blue: 0.85)],
        [EffectColor(red: 1, green: 0.85, blue: 0.35), EffectColor(red: 1, green: 0.97, blue: 0.8)],
        [EffectColor(red: 0.2, green: 0.95, blue: 0.95), EffectColor(red: 0.4, green: 0.5, blue: 1)],
        [EffectColor(red: 1, green: 0.4, blue: 0.7), EffectColor(red: 1, green: 0.85, blue: 0.9)],
    ]
    package static let gold = EffectColor(red: 1, green: 0.78, blue: 0.4)

    package enum Shell: CaseIterable { case peony, chrysanthemum, willow, ring, palm, heart, glitter }

    package mutating func fireworks() {
        script.acousticSpace = .outdoor
        script.backdrop = 0.48
        script.backdropColor = EffectColor(red: 0.02, green: 0.03, blue: 0.11)
        let base = 4 + Int(random.next() % 3)
        let shells = switch intensity { case .subtle: max(2, base - 2); case .normal: base; case .epic: base + 1 }
        let spacing = intensity == .epic ? 0.84 : 1.0
        var times: [Double] = []
        var clock = 0.0
        for _ in 0..<shells {
            times.append(clock)
            clock += range(0.28, 0.44) * spacing
        }
        // Brief dramatic breath before the grand finale salvo.
        let finale = clock + 0.26
        haptic(.swell, at: max(0, finale - 0.18), intensity: 0.45, sharpness: 0.28, duration: 0.55)
        let finaleShells = switch intensity { case .subtle: 2; case .normal: 3; case .epic: 4 }
        for index in 0..<finaleShells { times.append(finale + Double(index) * 0.075) }
        var lastShell: Shell?
        for (index, launch) in times.enumerated() {
            var shell = pick(Shell.allCases)
            if shell == lastShell { shell = pick(Shell.allCases) }
            lastShell = shell
            let isFinale = index >= shells
            launchShell(isFinale && index == times.count - 1 ? .willow : shell, at: launch, big: isFinale || chance(0.28), finale: isFinale)
        }
        vignette(at: finale + 0.52, color: Self.gold, strength: 0.22, life: 1.55)
    }

    package mutating func launchShell(_ shell: Shell, at launch: Double, big: Bool, finale: Bool) {
        let startX = width * range(0.15, 0.85)
        let burst = CGPoint(x: min(max(startX + width * range(-0.12, 0.12), width * 0.12), width * 0.88),
                            y: height * range(finale ? 0.14 : 0.16, finale ? 0.3 : 0.42))
        let flight = finale ? range(0.48, 0.62) : range(0.6, 0.88)
        let start = CGPoint(x: startX, y: height + 12)
        let rocketGravity = 160 * scale
        let rocketVelocity = EffectVector(dx: (burst.x - start.x) / flight,
                                      dy: (burst.y - start.y - 0.5 * rocketGravity * flight * flight) / flight)
        let rocket = EffectScript.Particle(kind: .comet, color: Self.gold, origin: start, velocity: rocketVelocity,
                                           gravity: rocketGravity, delay: launch, life: flight, size: 2.3 * scale, trail: 0.18)
        script.light.append(rocket)
        drips(of: rocket, launch: launch, flight: flight)
        if !finale {
            cue(chance(0.4) ? .whistle : .launch, at: launch, intensity: range(0.5, 0.8), x: startX, pitch: range(0.88, 1.24))
        } else {
            cue(.whistle, at: launch, intensity: 0.58, x: startX, pitch: range(1.05, 1.35))
        }

        let time = launch + flight
        let colors = pick(Self.shellColors)
        let power = (big ? 1.32 : 1.0) * range(0.9, 1.1)
        burstShell(shell, at: burst, time: time, colors: colors, power: power)
        script.light.append(.init(kind: .flash, color: colors[1], origin: burst, velocity: .zero, delay: time, life: 0.36,
                                  size: 82 * scale * power))
        back(.init(kind: .glow, color: colors[0], origin: burst, velocity: .zero, delay: time, life: 0.95, size: 122 * scale * power))
        back(.init(kind: .smoke, color: colors[0].opacity(0.42), origin: burst,
                   velocity: EffectVector(dx: range(-8, 8) * scale, dy: -range(6, 16) * scale),
                   delay: time + 0.06, life: 1.55, size: 54 * scale * power, phase: range(0, 6.28)))
        script.flashes.append(.init(time: time, color: colors[0], strength: big ? 0.14 : 0.055, life: 0.42))
        if finale {
            shake(at: time + 0.02, amplitude: 4.5, life: 0.32, frequency: 24)
            haptic(.thud, at: time + 0.02, intensity: 0.95, sharpness: 0.25, duration: 0.24)
        }
        cue(.boom, at: time + 0.03, intensity: big ? 1 : range(0.62, 0.85), x: burst.x,
            pitch: finale ? 0.74 : (big ? 0.86 : range(0.98, 1.22)))
        if shell == .glitter || shell == .chrysanthemum || shell == .willow {
            cue(.crackle, at: time + range(0.4, 0.62), intensity: 0.75, x: burst.x, pitch: range(0.92, 1.18))
            if finale { haptic(.flutter, at: time + 0.45, intensity: 0.32, sharpness: 0.88, duration: 0.3) }
        }
    }

    package mutating func drips(of rocket: EffectScript.Particle, launch: Double, flight: Double) {
        for drip in 0..<count(6) {
            let at = range(0.05, 0.9) * flight
            let point = rocket.position(at: at)
            script.light.append(.init(kind: .spark, color: Self.gold.opacity(0.8), origin: point,
                                      velocity: EffectVector(dx: range(-14, 14) * scale, dy: range(10, 40) * scale), gravity: 120 * scale,
                                      delay: launch + at, life: range(0.25, 0.45), size: 1 * scale, twinkle: drip % 2 == 0))
        }
    }

    package mutating func burstShell(_ shell: Shell, at center: CGPoint, time: Double, colors: [EffectColor], power: Double) {
        let speed = 178 * scale * power
        switch shell {
        case .peony, .glitter:
            sphere(center, time: time, count: count(64), speed: speed, color: colors[0], life: 1.35, trail: 0.1, drag: 1.7,
                   gravity: 70 * scale, twinkle: shell == .glitter)
            if chance(0.55) {
                sphere(center, time: time, count: count(28), speed: speed * 0.5, color: colors[1], life: 1.1, trail: 0.06, drag: 1.7,
                       gravity: 70 * scale, twinkle: false)
            }
        case .chrysanthemum:
            sphere(center, time: time, count: count(80), speed: speed * 1.05, color: colors[0], life: 1.6, trail: 0.34, drag: 1.9,
                   gravity: 60 * scale, twinkle: true)
        case .willow:
            sphere(center, time: time, count: count(72), speed: speed * 0.95, color: Self.gold, life: 2.4, trail: 0.52, drag: 2.6,
                   gravity: 95 * scale, twinkle: true)
        case .ring:
            let tilt = range(0.35, 1)
            let turn = range(0, .pi)
            let sparks = count(52)
            for index in 0..<sparks {
                let angle = Double(index) / Double(sparks) * 2 * .pi
                let x = cos(angle), y = sin(angle) * tilt
                let dx = x * cos(turn) - y * sin(turn), dy = x * sin(turn) + y * cos(turn)
                script.light.append(.init(kind: .spark, color: colors[0], origin: center,
                                          velocity: EffectVector(dx: dx * speed, dy: dy * speed), gravity: 60 * scale, drag: 1.7,
                                          delay: time, life: 1.3, size: 1.6 * scale, trail: 0.12))
            }
            sphere(center, time: time, count: count(18), speed: speed * 0.35, color: colors[1], life: 1, trail: 0.05, drag: 1.7,
                   gravity: 60 * scale, twinkle: true)
        case .palm:
            let arms = 7 + Int(random.next() % 3)
            for index in 0..<arms {
                let angle = Double(index) / Double(arms) * 2 * .pi + range(-0.15, 0.15)
                script.light.append(.init(kind: .comet, color: Self.gold, origin: center,
                                          velocity: EffectVector(dx: cos(angle) * speed * 0.9, dy: sin(angle) * speed * 0.9 - 30 * scale),
                                          gravity: 120 * scale, drag: 1.4, delay: time, life: 1.7, size: 2.4 * scale, trail: 0.45))
            }
            sphere(center, time: time, count: count(30), speed: speed * 0.6, color: colors[0], life: 1.2, trail: 0.08, drag: 1.7,
                   gravity: 70 * scale, twinkle: true)
        case .heart:
            let sparks = count(56)
            let tilt = range(-0.3, 0.3)
            for index in 0..<sparks {
                let t = Double(index) / Double(sparks) * 2 * .pi
                let x = 16 * pow(sin(t), 3) / 17
                let y = -(13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)) / 17
                let dx = x * cos(tilt) - y * sin(tilt), dy = x * sin(tilt) + y * cos(tilt)
                script.light.append(.init(kind: .spark, color: colors[0], origin: center,
                                          velocity: EffectVector(dx: dx * speed, dy: dy * speed), gravity: 45 * scale, drag: 1.7,
                                          delay: time, life: 1.5, size: 1.7 * scale, trail: 0.1, twinkle: true))
            }
        }
    }

    /// A shell's stars, spread like a sphere seen from the front (more near the edge than the middle).
    package mutating func sphere(_ center: CGPoint, time: Double, count: Int, speed: Double, color: EffectColor, life: Double, trail: Double,
                         drag: Double, gravity: Double, twinkle: Bool) {
        for index in 0..<count {
            let angle = Double(index) / Double(count) * 2 * .pi + range(-0.08, 0.08)
            let reach = speed * (0.55 + 0.45 * sqrt(unit()))
            script.light.append(.init(kind: .spark, color: color, origin: center,
                                      velocity: EffectVector(dx: cos(angle) * reach, dy: sin(angle) * reach), gravity: gravity, drag: drag,
                                      delay: time + range(0, 0.03), life: life * range(0.85, 1.1), size: range(1.3, 2) * scale,
                                      trail: trail, twinkle: twinkle && chance(0.7)))
        }
    }
}
