import SwiftUI

/// Express love effects: heartbeat, rose petals and love bubbles.
extension EffectStage {
    static let loveReds = [Color(red: 1, green: 0.23, blue: 0.4), Color(red: 0.95, green: 0.15, blue: 0.3), Color(red: 1, green: 0.42, blue: 0.6),
                           Color(red: 1, green: 0.6, blue: 0.75)]

    /// `heartbeat`: deeply intimate crimson heart pulsing three living lub-dub beats with breathing vignette,
    /// authentic tactile lub-dub double-taps, shockwave rings, and a tender upward bloom of hearts.
    mutating func heartbeat() {
        script.acousticSpace = .intimate
        script.backdrop = 0.28
        script.backdropColor = Color(red: 0.16, green: 0.02, blue: 0.06)
        let center = CGPoint(x: width / 2, y: height * 0.42)
        let beats = [0.42, 0.64, 1.28, 1.50, 2.14, 2.36]
        back(.init(kind: .glow, color: Self.loveReds[0], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 225 * scale))
        light(.init(kind: .heart, color: Self.loveReds[2].opacity(0.55), origin: center, velocity: .zero, delay: 0.1, life: 3.25,
                    size: 184 * scale, twinkle: true, spin: 0.02, swayRate: 1.8, beats: beats.map { $0 - 0.1 }))
        front(.init(kind: .heart, color: Self.loveReds[1], origin: center, velocity: .zero, delay: 0.1, life: 3.3, size: 158 * scale,
                    twinkle: true, spin: 0.03, swayRate: 1.8, beats: beats.map { $0 - 0.1 }))
        for (index, time) in beats.enumerated() {
            let lub = index % 2 == 0
            cue(.heartbeat, at: time, intensity: lub ? 0.96 : 0.64, x: width / 2, pitch: lub ? 0.86 : 1.2)
            haptic(.tap, at: time, intensity: lub ? 0.92 : 0.62, sharpness: lub ? 0.11 : 0.28, duration: 0.05)
            if lub {
                vignette(at: time - 0.02, color: Self.loveReds[1], strength: 0.28, life: 0.56)
            }
            light(.init(kind: .ring, color: lub ? Self.loveReds[2] : Self.loveReds[3], origin: center, velocity: .zero,
                        delay: time, life: lub ? 0.98 : 0.68, size: (lub ? 215 : 145) * scale))
            guard lub else { continue }
            for _ in 0..<count(10) {
                let angle = range(0, 2 * .pi), speed = range(65, 155) * scale
                light(.init(kind: .star, color: Self.loveReds[3], origin: center, velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                            drag: 1.5, delay: time, life: range(0.5, 0.85), size: range(3.5, 6.5) * scale, spin: range(-2, 2), phase: range(0, 6.28)))
            }
        }
        for _ in 0..<count(18) {
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: center.x + range(-50, 50) * scale, y: center.y + range(-20, 30) * scale),
                        velocity: CGVector(dx: range(-60, 60) * scale, dy: -range(90, 175) * scale), drag: 0.6, delay: 2.3 + range(0, 0.45),
                        life: range(1.2, 1.75), size: range(14, 28) * scale, twinkle: chance(0.35), spin: 0.25, sway: range(6, 14) * scale,
                        swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.padSwell, at: 1.85, intensity: 0.36, x: width / 2, pitch: 0.95)
        cue(.shimmer, at: 2.52, intensity: 0.38, x: width / 2, pitch: 1.1)
    }

    /// `rose_petals`: sensual crimson velvet romance — deep wine vignette, candlelight bokeh, spiraling velvety petals
    /// (zero emoji clutter), passionate bolero-inspired motif, and tender slow pulse haptics.
    mutating func rosePetals() {
        script.acousticSpace = .intimate
        let petals = [Color(red: 0.78, green: 0.04, blue: 0.16), Color(red: 0.92, green: 0.12, blue: 0.24),
                      Color(red: 0.56, green: 0.02, blue: 0.12), Color(red: 0.98, green: 0.32, blue: 0.42)]
        vignette(at: 0.1, color: petals[0], strength: 0.28, life: 3.7)
        back(.init(kind: .glow, color: Color(red: 0.95, green: 0.22, blue: 0.36), origin: CGPoint(x: width / 2, y: height * 0.38),
                   velocity: .zero, delay: 0, life: 3.8, size: 270 * scale))
        // Candlelight wine & gold bokeh glowing softly in the background.
        for _ in 0..<count(14) {
            back(.init(kind: .bokeh, color: pick([petals[1], petals[3], Color(red: 1, green: 0.78, blue: 0.5)]),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.88)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(6, 16) * scale),
                       delay: range(0, 0.8), life: range(2.6, 3.5), size: range(16, 34) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        // Slow dramatic swirling crimson petals + cascading foreground velvet petals.
        let center = CGPoint(x: width / 2, y: height * 0.45)
        for idx in 0..<count(20) {
            let startR = range(65, 195) * scale
            front(.init(kind: .confetti, color: pick(petals), origin: center, velocity: .zero,
                        delay: range(0.1, 1.2), life: range(2.4, 3.2), size: range(11, 16) * scale, trail: 3,
                        spin: range(-1.6, 1.6), flip: range(0.45, 0.9), phase: Double(idx) * 0.62,
                        motion: .orbital(center: center, startRadius: startR, radialVelocity: range(-18, 12) * scale,
                                         angularVelocity: range(0.55, 1.05))))
        }
        let drift = range(-20, 20) * scale
        for _ in 0..<count(58) {
            front(.init(kind: .confetti, color: pick(petals), origin: CGPoint(x: width * range(-0.05, 1.05), y: height * range(-0.12, 0.4)),
                        velocity: CGVector(dx: drift + range(-12, 12) * scale, dy: height * range(0.12, 0.20)), delay: range(0, 1.5),
                        life: range(3.0, 3.6), size: range(10, 16.5) * scale, trail: 3, spin: range(-1.4, 1.4), flip: range(0.4, 0.95),
                        sway: range(14, 28) * scale, swayRate: range(0.85, 1.6), phase: range(0, 6.28),
                        motion: .wave(amplitude: range(12, 24) * scale, frequency: range(1.1, 2.0))))
        }
        cue(.breeze, at: 0, intensity: 0.4, x: width / 2, pitch: 0.82)
        cue(.padSwell, at: 0.2, intensity: 0.42, x: width / 2, pitch: 0.78)
        // Romantic minor-to-major velvet guitar/harp motif (A4-C5-E5-G#5-A5).
        motif([(0.28, 1.0, 0.44), (0.64, 1.189, 0.46), (1.0, 1.498, 0.50), (1.42, 1.888, 0.48), (1.88, 2.0, 0.54)])
        haptic(.pulse, at: 0.35, intensity: 0.24, sharpness: 0.14, duration: 0.34)
        haptic(.pulse, at: 1.45, intensity: 0.26, sharpness: 0.18, duration: 0.38)
    }

    /// `love_bubbles`: iridescent soap bubbles rising with glowing drawn hearts inside, popping into tiny luminous
    /// heart bursts and micro rings with playful pitched bloop audio and crisp bubble-pop taps.
    mutating func loveBubbles() {
        script.acousticSpace = .studio
        let tints = [Color(red: 1, green: 0.55, blue: 0.75), Color(red: 0.8, green: 0.6, blue: 1), Color(red: 0.55, green: 0.82, blue: 1)]
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(tints),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.9)),
                       velocity: CGVector(dx: range(-6, 6) * scale, dy: -range(16, 32) * scale),
                       delay: range(0, 0.9), life: range(2.2, 3.0), size: range(16, 30) * scale,
                       twinkle: true, phase: range(0, 6.28)))
        }
        let bubbles = count(22)
        for index in 0..<bubbles {
            let size = range(17, 34) * scale
            let x = width * range(0.08, 0.92)
            let delay = Double(index) / Double(max(bubbles, 1)) * 1.9 + range(0, 0.18)
            let life = range(1.55, 2.15)
            let rise = -height * range(0.3, 0.42)
            let sway = range(8, 18) * scale, rate = range(1.5, 3), phase = range(0, 6.28)
            let waveMotion = EffectScript.Particle.Motion.wave(amplitude: range(8, 18) * scale, frequency: range(1.4, 2.6))
            let tint = pick(tints)
            let bubble = EffectScript.Particle(kind: .bubble, color: tint, origin: CGPoint(x: x, y: height + size),
                                               velocity: CGVector(dx: 0, dy: rise), delay: delay, life: life, size: size,
                                               sway: sway * 0.4, swayRate: rate, phase: phase, motion: waveMotion)
            front(bubble)
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: x, y: height + size), velocity: CGVector(dx: 0, dy: rise),
                        delay: delay, life: life * 0.92, size: size * 0.9, twinkle: index % 4 == 0, spin: 0.2,
                        sway: sway * 0.4, swayRate: rate, phase: phase, motion: waveMotion))
            if index % 3 == 0 {
                let popTime = delay + life * 0.92
                let popPos = bubble.position(at: life * 0.92)
                light(.init(kind: .ring, color: tint, origin: popPos, velocity: .zero, delay: popTime, life: 0.34, size: size * 1.65))
                cue(.bubblePop, at: popTime, intensity: 0.62, x: popPos.x, pitch: range(0.85, 1.45))
                haptic(.tap, at: popTime, intensity: 0.3, sharpness: 0.88, duration: 0.03)
            }
        }
        for _ in 0..<count(28) {
            let size = range(3, 7) * scale
            front(.init(kind: .bubble, color: pick(tints), origin: CGPoint(x: width * range(0, 1), y: height + size),
                        velocity: CGVector(dx: 0, dy: -height * range(0.3, 0.5)), delay: range(0, 2.4), life: range(1.2, 1.8), size: size,
                        sway: range(4, 10) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.08, intensity: 0.4, x: width / 2, pitch: 1.22)
        cue(.fizz, at: 0.3, intensity: 0.36, x: width / 2, pitch: 1.15)
    }

    /// Drawn `heart_rain` hearts helper kept for backwards compatibility if referenced.
    mutating func drawnHeartRain() {
        for _ in 0..<count(26) {
            let size = range(12, 34) * scale
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: width * range(0.03, 0.97), y: -size - height * range(0, 0.15)),
                        velocity: CGVector(dx: range(-10, 10) * scale, dy: height * range(0.28, 0.42)), delay: range(0, 1.8),
                        life: range(2.6, 3.1), size: size, twinkle: chance(0.35), spin: 0.25, sway: range(8, 20) * scale,
                        swayRate: range(1.5, 3.2), phase: range(0, 6.28)))
        }
    }
}
