import SwiftUI

/// Everything one celebration does, worked out once from its style and seed before it starts (Interactive Messages, D157):
/// the particles to draw, the screen flashes, and the sound and haptic cues. The picture, the sound and the buzz all come from
/// this one script, so they stay in step, and the same seed gives every device the same show (scaled to its screen).
/// Pure and `Sendable`: it is built off the main thread.
struct EffectScript: Sendable {
    /// One drawn thing. Its motion is closed-form (gravity plus air drag), so a frame costs a few multiplications per particle.
    struct Particle: Sendable {
        enum Kind: Sendable { case spark, comet, flash, confetti, smoke, glyph }
        var kind: Kind
        var color: Color
        var origin: CGPoint
        var velocity: CGVector
        var gravity: Double = 0
        var drag: Double = 0
        var delay: Double
        var life: Double
        var size: Double
        /// Sparks: seconds of path drawn behind the head. Confetti: 0 rectangle, 1 circle, 2 streamer. Glyphs: which glyph.
        var trail: Double = 0
        var twinkle = false
        var spin: Double = 0
        var flip: Double = 0
        var sway: Double = 0
        var swayRate: Double = 0
        var phase: Double = 0
        /// Glyphs: when their scale pulses (a heartbeat), seconds after `delay`; empty for none.
        var beats: [Double] = []

        func position(at age: Double) -> CGPoint {
            var x: Double, y: Double
            if drag < 0.001 {
                x = origin.x + velocity.dx * age
                y = origin.y + velocity.dy * age + 0.5 * gravity * age * age
            } else {
                let reach = (1 - exp(-drag * age)) / drag
                x = origin.x + velocity.dx * reach
                y = origin.y + (velocity.dy - gravity / drag) * reach + gravity / drag * age
            }
            if sway != 0 { x += sway * sin(swayRate * age + phase) }
            return CGPoint(x: x, y: y)
        }
    }

    /// A short full-screen wash of light, for big bursts and bangs.
    struct Flash: Sendable {
        var time: Double
        var color: Color
        var strength: Double
        var life: Double
    }

    /// A sound (and maybe a buzz) at `time`. `pan` is −1 (left) … 1 (right), from where it happens on screen.
    struct Cue: Sendable, Equatable {
        enum Kind: Sendable, Equatable { case launch, whistle, boom, crackle, pop, bang, cannon, chime, heartbeat, shimmer }
        var time: Double
        var kind: Kind
        var intensity: Double
        var pan: Double
        var variation: UInt64
    }

    var back: [Particle] = []
    var light: [Particle] = []
    var front: [Particle] = []
    var flashes: [Flash] = []
    var cues: [Cue] = []
    var glyphs: [String] = []
    var duration: Double = 0

    var particleCount: Int { back.count + light.count + front.count }

    /// Empty, for the builder to fill.
    fileprivate init() {}

    /// `density` below 1 thins the particles (Low Power Mode) without changing the show's timing or sound.
    init(style: EffectPlayer.Style, seed: UInt64, size: CGSize, density: Double = 1) {
        var builder = Builder(seed: seed, size: size)
        switch style {
        case .fireworks: builder.fireworks()
        case .firecrackers: builder.firecrackers()
        case .celebration: builder.celebration()
        case .heart: builder.hearts()
        }
        self = builder.script
        cues.sort { $0.time < $1.time }
        // Nothing outlives the show: a late particle just fades a little sooner.
        let limit = EffectPlayer.maximumDuration - 0.05
        func fit(_ particles: inout [Particle]) {
            for index in particles.indices { particles[index].life = min(particles[index].life, max(limit - particles[index].delay, 0.05)) }
        }
        fit(&back); fit(&light); fit(&front)
        // Low Power Mode drops a fixed share of the small particles after the whole show is built, so the random stream,
        // and with it the timing, positions and sound, stay the same as at full density.
        if density < 1 {
            func thin(_ particles: inout [Particle]) {
                var index = 0
                particles.removeAll { particle in
                    defer { index += 1 }
                    guard particle.kind == .spark || particle.kind == .confetti || particle.kind == .smoke else { return false }
                    return Double((UInt64(index) &* 0x9E37_79B9_7F4A_7C15) >> 54) / 1024 >= density
                }
            }
            thin(&back); thin(&light); thin(&front)
        }
        let ends = (back + light + front).map { $0.delay + $0.life } + flashes.map { $0.time + $0.life } + cues.map { $0.time + 0.6 }
        duration = min(ends.max() ?? 0, EffectPlayer.maximumDuration)
    }
}

// MARK: - Building

private struct Builder {
    var script = EffectScript()
    var random: SplitMix
    let width: Double
    let height: Double
    /// Points per "design point": motion is designed for a 390-point-wide phone and scales with the screen.
    let scale: Double

    init(seed: UInt64, size: CGSize) {
        random = SplitMix(seed: seed)
        width = max(size.width, 1)
        height = max(size.height, 1)
        scale = min(width, height) / 390
    }

    mutating func unit() -> Double { Double(random.next() >> 11) / Double(UInt64(1) << 53) }
    mutating func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }
    mutating func chance(_ probability: Double) -> Bool { unit() < probability }
    mutating func pick<T>(_ values: [T]) -> T { values[Int(random.next() % UInt64(values.count))] }
    func count(_ base: Double) -> Int { Int(base) }
    func pan(_ x: Double) -> Double { min(max((x / width) * 2 - 1, -1), 1) }
    mutating func cue(_ kind: EffectScript.Cue.Kind, at time: Double, intensity: Double, x: Double) {
        script.cues.append(.init(time: time, kind: kind, intensity: min(max(intensity, 0), 1), pan: pan(x), variation: random.next()))
    }

    // MARK: Fireworks

    static let shellColors: [[Color]] = [
        [Color(red: 1, green: 0.25, blue: 0.3), Color(red: 1, green: 0.6, blue: 0.2)],
        [Color(red: 0.3, green: 0.6, blue: 1), Color(red: 0.6, green: 0.95, blue: 1)],
        [Color(red: 0.3, green: 1, blue: 0.5), Color(red: 0.9, green: 1, blue: 0.4)],
        [Color(red: 0.85, green: 0.4, blue: 1), Color(red: 1, green: 0.55, blue: 0.85)],
        [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.97, blue: 0.8)],
        [Color(red: 0.2, green: 0.95, blue: 0.95), Color(red: 0.4, green: 0.5, blue: 1)],
        [Color(red: 1, green: 0.4, blue: 0.7), Color(red: 1, green: 0.85, blue: 0.9)],
    ]
    static let gold = Color(red: 1, green: 0.78, blue: 0.4)

    enum Shell: CaseIterable { case peony, chrysanthemum, willow, ring, palm, heart, glitter }

    mutating func fireworks() {
        let shells = 4 + Int(random.next() % 3)
        var times: [Double] = []
        var clock = 0.0
        for _ in 0..<shells {
            times.append(clock)
            clock += range(0.3, 0.5)
        }
        let finale = clock + 0.15
        for index in 0..<3 { times.append(finale + Double(index) * 0.07) }
        var lastShell: Shell?
        for (index, launch) in times.enumerated() {
            var shell = pick(Shell.allCases)
            if shell == lastShell { shell = pick(Shell.allCases) }
            lastShell = shell
            let isFinale = index >= shells
            launchShell(shell, at: launch, big: isFinale || chance(0.25), finale: isFinale)
        }
    }

    mutating func launchShell(_ shell: Shell, at launch: Double, big: Bool, finale: Bool) {
        let startX = width * range(0.15, 0.85)
        let burst = CGPoint(x: min(max(startX + width * range(-0.12, 0.12), width * 0.12), width * 0.88),
                            y: height * range(finale ? 0.14 : 0.16, finale ? 0.3 : 0.42))
        let flight = finale ? range(0.5, 0.65) : range(0.62, 0.9)
        let start = CGPoint(x: startX, y: height + 12)
        let rocketGravity = 160 * scale
        let rocketVelocity = CGVector(dx: (burst.x - start.x) / flight,
                                      dy: (burst.y - start.y - 0.5 * rocketGravity * flight * flight) / flight)
        let rocket = EffectScript.Particle(kind: .comet, color: Self.gold, origin: start, velocity: rocketVelocity,
                                           gravity: rocketGravity, delay: launch, life: flight, size: 2.2 * scale, trail: 0.16)
        script.light.append(rocket)
        drips(of: rocket, launch: launch, flight: flight)
        if !finale
 { cue(chance(0.35) ? .whistle : .launch, at: launch, intensity: range(0.5, 0.8), x: startX) }

        let time = launch + flight
        let colors = pick(Self.shellColors)
        let power = (big ? 1.3 : 1) * range(0.9, 1.1)
        burstShell(shell, at: burst, time: time, colors: colors, power: power)
        script.light.append(.init(kind: .flash, color: colors[1], origin: burst, velocity: .zero, delay: time, life: 0.32,
                                  size: 70 * scale * power))
        script.flashes.append(.init(time: time, color: colors[0], strength: big ? 0.11 : 0.05, life: 0.4))
        cue(.boom, at: time + 0.04, intensity: big ? 1 : range(0.6, 0.85), x: burst.x)
        if shell == .glitter || shell == .chrysanthemum || shell == .willow { cue(.crackle, at: time + range(0.45, 0.7), intensity: 0.7, x: burst.x) }
    }

    mutating func drips(of rocket: EffectScript.Particle, launch: Double, flight: Double) {
        for drip in 0..<count(6) {
            let at = range(0.05, 0.9) * flight
            let point = rocket.position(at: at)
            script.light.append(.init(kind: .spark, color: Self.gold.opacity(0.8), origin: point,
                                      velocity: CGVector(dx: range(-14, 14) * scale, dy: range(10, 40) * scale), gravity: 120 * scale,
                                      delay: launch + at, life: range(0.25, 0.45), size: 1 * scale, twinkle: drip % 2 == 0))
        }
    }

    mutating func burstShell(_ shell: Shell, at center: CGPoint, time: Double, colors: [Color], power: Double) {
        let speed = 175 * scale * power
        switch shell {
        case .peony, .glitter:
            sphere(center, time: time, count: count(64), speed: speed, color: colors[0], life: 1.35, trail: 0.1, drag: 1.7,
                   gravity: 70 * scale, twinkle: shell == .glitter)
            if chance(0.5) {
                sphere(center, time: time, count: count(28), speed: speed * 0.5, color: colors[1], life: 1.1, trail: 0.06, drag: 1.7,
                       gravity: 70 * scale, twinkle: false)
            }
        case .chrysanthemum:
            sphere(center, time: time, count: count(80), speed: speed * 1.05, color: colors[0], life: 1.6, trail: 0.32, drag: 1.9,
                   gravity: 60 * scale, twinkle: true)
        case .willow:
            sphere(center, time: time, count: count(70), speed: speed * 0.95, color: Self.gold, life: 2.4, trail: 0.5, drag: 2.6,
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
                                          velocity: CGVector(dx: dx * speed, dy: dy * speed), gravity: 60 * scale, drag: 1.7,
                                          delay: time, life: 1.3, size: 1.6 * scale, trail: 0.12))
            }
            sphere(center, time: time, count: count(18), speed: speed * 0.35, color: colors[1], life: 1, trail: 0.05, drag: 1.7,
                   gravity: 60 * scale, twinkle: true)
        case .palm:
            let arms = 7 + Int(random.next() % 3)
            for index in 0..<arms {
                let angle = Double(index) / Double(arms) * 2 * .pi + range(-0.15, 0.15)
                script.light.append(.init(kind: .comet, color: Self.gold, origin: center,
                                          velocity: CGVector(dx: cos(angle) * speed * 0.9, dy: sin(angle) * speed * 0.9 - 30 * scale),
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
                                          velocity: CGVector(dx: dx * speed, dy: dy * speed), gravity: 45 * scale, drag: 1.7,
                                          delay: time, life: 1.5, size: 1.7 * scale, trail: 0.1, twinkle: true))
            }
        }
    }

    /// A shell's stars, spread like a sphere seen from the front (more near the edge than the middle).
    mutating func sphere(_ center: CGPoint, time: Double, count: Int, speed: Double, color: Color, life: Double, trail: Double,
                         drag: Double, gravity: Double, twinkle: Bool) {
        for index in 0..<count {
            let angle = Double(index) / Double(count) * 2 * .pi + range(-0.08, 0.08)
            let reach = speed * (0.55 + 0.45 * sqrt(unit()))
            script.light.append(.init(kind: .spark, color: color, origin: center,
                                      velocity: CGVector(dx: cos(angle) * reach, dy: sin(angle) * reach), gravity: gravity, drag: drag,
                                      delay: time + range(0, 0.03), life: life * range(0.85, 1.1), size: range(1.3, 2) * scale,
                                      trail: trail, twinkle: twinkle && chance(0.7)))
        }
    }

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
        for _ in 0..<count(22) {
            script.light.append(.init(kind: .spark, color: .white, origin: CGPoint(x: width * range(0.1, 0.9), y: height * range(0.15, 0.6)),
                                      velocity: CGVector(dx: 0, dy: range(8, 24) * scale), delay: range(0.3, 1.8), life: range(0.5, 0.9),
                                      size: range(1.4, 2.4) * scale, twinkle: true))
        }
        cue(.chime, at: 0.18, intensity: 0.7, x: width / 2)
        cue(.shimmer, at: 0.7, intensity: 0.5, x: width * range(0.3, 0.7))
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

    mutating func confetti(at origin: CGPoint, velocity: CGVector, time: Double, palette: [Color], gravity: Double, drag: Double) {
        let shape = Double(random.next() % 6 == 0 ? 2 : random.next() % 4 == 0 ? 1 : 0)
        script.front.append(.init(kind: .confetti, color: pick(palette), origin: origin, velocity: velocity, gravity: gravity, drag: drag,
                                  delay: time, life: range(2.4, 3.1), size: range(5, 8) * scale, trail: shape,
                                  spin: range(-7, 7), flip: range(1.2, 3.5), sway: range(6, 18) * scale, swayRate: range(2, 5),
                                  phase: range(0, 6.28)))
    }

    // MARK: Hearts

    static let heartSets: [[String]] = [["❤️"], ["💖", "💗", "💕"], ["❤️", "🩷", "🤍"], ["💘", "💝", "❤️"]]  // l10n:exempt: emoji drawn as particles

    mutating func hearts() {
        script.glyphs = pick(Self.heartSets)
        let glyphCount = Double(script.glyphs.count)
        let beats = [0.22, 0.42, 0.95, 1.15]
        script.front.append(.init(kind: .glyph, color: .red, origin: CGPoint(x: width / 2, y: height * 0.42), velocity: .zero,
                                  delay: 0, life: 1.6, size: 120 * scale, trail: 0, beats: beats))
        for (index, beat) in beats.enumerated() {
            cue(.heartbeat, at: beat, intensity: index % 2 == 0 ? 0.9 : 0.6, x: width / 2)
            guard index % 2 == 0 else { continue }
            let sparks = count(18)
            for spark in 0..<sparks {
                let angle = Double(spark) / Double(sparks) * 2 * .pi
                let speed = range(130, 190) * scale
                script.light.append(.init(kind: .spark, color: Color(red: 1, green: 0.45, blue: 0.6),
                                          origin: CGPoint(x: width / 2, y: height * 0.42),
                                          velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 2.4,
                                          delay: beat, life: 0.7, size: 1.6 * scale, trail: 0.08, twinkle: true))
            }
        }
        for _ in 0..<count(30) {
            script.front.append(.init(kind: .glyph, color: .red, origin: CGPoint(x: width * range(0.06, 0.94), y: height + 30),
                                      velocity: CGVector(dx: range(-15, 15) * scale, dy: -(height * range(0.42, 0.62))), gravity: 0,
                                      drag: 0.35, delay: range(0.5, 1.6), life: range(1.5, 2.1), size: range(22, 44) * scale,
                                      trail: Double(random.next() % UInt64(glyphCount)), sway: range(10, 26) * scale,
                                      swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 1.0, intensity: 0.45, x: width / 2)
    }
}

/// A small, fast, seedable generator, so a seed gives the same show on every device.
struct SplitMix: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
