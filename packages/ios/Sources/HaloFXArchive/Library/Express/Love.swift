import Foundation
import HaloFXCore

/// Express love effects: heartbeat, rose petals and love bubbles.
extension EffectStage {
    package static let loveReds = [EffectColor(red: 1, green: 0.23, blue: 0.4), EffectColor(red: 0.95, green: 0.15, blue: 0.3), EffectColor(red: 1, green: 0.42, blue: 0.6),
                           EffectColor(red: 1, green: 0.6, blue: 0.75)]

    /// `heartbeat`: unmistakable living ECG monitor pulse racing horizontally across deep crimson dark-velvet with
    /// three double lub-dub QRS spikes synchronized to tactile lub-dub beats and a subtle pulsing heart silhouette
    /// (completely distinct from `heart`'s floating heart burst).
    package mutating func heartbeat() {
        script.acousticSpace = .intimate
        script.backdrop = 0.44
        script.backdropColor = EffectColor(red: 0.12, green: 0.015, blue: 0.045)
        let center = CGPoint(x: width / 2, y: height * 0.48)
        let beats = [0.42, 0.64, 1.28, 1.50, 2.14, 2.36]
        let ecgRed = EffectColor(red: 1, green: 0.22, blue: 0.36)
        back(.init(kind: .glow, color: Self.loveReds[0], origin: center, velocity: .zero, delay: 0.06, life: 3.1, size: 225 * scale))
        // Subtle anatomical pulse heart sitting above the ECG trace, beating cleanly on every lub-dub.
        front(.init(kind: .heart, color: Self.loveReds[1].opacity(0.92), origin: CGPoint(x: center.x, y: height * 0.32),
                    velocity: .zero, delay: 0.08, life: 3.0, size: 78 * scale, twinkle: true, spin: 0, swayRate: 0,
                    beats: beats.map { $0 - 0.08 }))
        // Iconic horizontal ECG waveform with 3 crisp lub-dub QRS spike complexes racing left-to-right!
        let ecgY = height * 0.56
        let spikeOffsets: [(Double, Double)] = [
            (0.0, 0), (0.10, 0), (0.13, -12), (0.16, 0), (0.18, 18), (0.205, -76), (0.23, 30), (0.255, 0), (0.29, -18), (0.33, 0),
            (0.41, 0), (0.44, -12), (0.47, 0), (0.49, 18), (0.515, -82), (0.54, 32), (0.565, 0), (0.60, -18), (0.64, 0),
            (0.72, 0), (0.75, -12), (0.78, 0), (0.80, 18), (0.825, -74), (0.85, 28), (0.875, 0), (0.91, -18), (0.95, 0), (1.0, 0),
        ]
        let ecgPts = spikeOffsets.map { CGPoint(x: width * (-0.02 + 1.04 * $0.0), y: ecgY + $0.1 * scale) }
        stroke(points: ecgPts, color: ecgRed, delay: 0.06, life: 3.15, width: 3.6 * scale, segment: 0.42, twinkle: true, additive: true)
        stroke(points: ecgPts, color: EffectColor(red: 1, green: 0.45, blue: 0.58), delay: 0.06, life: 3.15, width: 2.2 * scale, segment: 0.42, twinkle: false, additive: false)

        for (index, time) in beats.enumerated() {
            let lub = index % 2 == 0
            cue(.heartbeat, at: time, intensity: lub ? 0.96 : 0.64, x: width / 2, pitch: lub ? 0.86 : 1.2)
            haptic(.tap, at: time, intensity: lub ? 0.92 : 0.62, sharpness: lub ? 0.11 : 0.28, duration: 0.05)
            if lub {
                vignette(at: time - 0.02, color: Self.loveReds[1], strength: 0.34, life: 0.54)
                back(.init(kind: .glow, color: ecgRed, origin: CGPoint(x: center.x, y: height * 0.32), velocity: .zero, delay: time, life: 0.46, size: 175 * scale))
                for _ in 0..<count(8) {
                    let angle = range(0, 2 * .pi), speed = range(55, 130) * scale
                    light(.init(kind: .spark, color: Self.loveReds[3], origin: CGPoint(x: center.x, y: height * 0.32),
                                velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), drag: 1.8,
                                delay: time, life: range(0.45, 0.72), size: range(1.8, 3.2) * scale, twinkle: true))
                }
            }
        }
        cue(.padSwell, at: 1.85, intensity: 0.32, x: width / 2, pitch: 0.92)
    }

    /// `rose_petals`: slow, candlelit crimson romance — deep wine-amber vignette, zero soap-bubble bokeh, large broad
    /// velvety crimson rose petals spiraling languidly downward (clearly distinct from cherry_blossom's diagonal sakura
    /// breeze), warm rising candlelight motes, intimate harp chords, and a whisper-soft tactile breath.
    package mutating func rosePetals() {
        script.acousticSpace = .intimate
        let petals = [EffectColor(red: 0.74, green: 0.03, blue: 0.14), EffectColor(red: 0.88, green: 0.10, blue: 0.22),
                      EffectColor(red: 0.52, green: 0.02, blue: 0.11), EffectColor(red: 0.95, green: 0.24, blue: 0.34)]
        let candleGold = EffectColor(red: 1, green: 0.78, blue: 0.44)
        vignette(at: 0.08, color: EffectColor(red: 0.62, green: 0.08, blue: 0.16), strength: 0.26, life: 3.7)
        back(.init(kind: .glow, color: EffectColor(red: 0.92, green: 0.34, blue: 0.26), origin: CGPoint(x: width / 2, y: height * 0.78),
                   velocity: .zero, delay: 0, life: 3.7, size: 240 * scale))
        // Slow dramatic spiraling crimson rose petals descending around the candlelit center.
        let center = CGPoint(x: width / 2, y: height * 0.44)
        for idx in 0..<count(22) {
            let startR = range(55, 185) * scale
            front(.init(kind: .confetti, color: pick(petals), origin: center, velocity: .zero,
                        delay: range(0.08, 1.15), life: range(2.5, 3.2), size: range(12.5, 18.0) * scale, trail: 14,
                        spin: range(-1.1, 1.1), flip: range(0.32, 0.72), phase: Double(idx) * 0.62,
                        motion: .orbital(center: center, startRadius: startR, radialVelocity: range(-14, 10) * scale,
                                         angularVelocity: range(0.45, 0.85))))
        }
        // Languid vertical descent with wide horizontal swaying (distinct from sakura's brisk diagonal wind).
        for _ in 0..<count(52) {
            front(.init(kind: .confetti, color: pick(petals), origin: CGPoint(x: width * range(0.04, 0.96), y: height * range(-0.14, 0.32)),
                        velocity: EffectVector(dx: range(-6, 6) * scale, dy: height * range(0.09, 0.16)), delay: range(0, 1.45),
                        life: range(2.8, 3.5), size: range(12.0, 18.5) * scale, trail: 14, spin: range(-0.9, 0.9), flip: range(0.28, 0.68),
                        sway: range(22, 44) * scale, swayRate: range(0.68, 1.25), phase: range(0, 6.28)))
        }
        // Delicate warm golden candle-motes rising gently from the base.
        for _ in 0..<count(16) {
            light(.init(kind: .spark, color: candleGold, origin: CGPoint(x: width * range(0.15, 0.85), y: height * range(0.62, 0.98)),
                        velocity: EffectVector(dx: range(-6, 6) * scale, dy: -range(18, 42) * scale), delay: range(0.15, 2.2),
                        life: range(1.1, 1.8), size: range(1.4, 2.3) * scale, twinkle: true))
        }
        cue(.padSwell, at: 0.12, intensity: 0.42, x: width / 2, pitch: 0.78)
        motif([(0.26, 1.0, 0.42), (0.68, 1.189, 0.44), (1.12, 1.498, 0.48), (1.64, 1.888, 0.46), (2.14, 2.0, 0.50)], kind: .harp)
        haptic(.pulse, at: 0.45, intensity: 0.12, sharpness: 0.08, duration: 0.42)
    }

    /// `love_bubbles`: iridescent soap bubbles rising with glowing drawn hearts inside, popping into tiny luminous
    /// heart bursts and micro rings with playful pitched bloop audio and crisp bubble-pop taps.
    package mutating func loveBubbles() {
        script.acousticSpace = .studio
        let tints = [EffectColor(red: 1, green: 0.55, blue: 0.75), EffectColor(red: 0.8, green: 0.6, blue: 1), EffectColor(red: 0.55, green: 0.82, blue: 1)]
        for _ in 0..<count(10) {
            back(.init(kind: .bokeh, color: pick(tints),
                       origin: CGPoint(x: width * range(0.08, 0.92), y: height * range(0.15, 0.9)),
                       velocity: EffectVector(dx: range(-6, 6) * scale, dy: -range(16, 32) * scale),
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
                                               velocity: EffectVector(dx: 0, dy: rise), delay: delay, life: life, size: size,
                                               sway: sway * 0.4, swayRate: rate, phase: phase, motion: waveMotion)
            front(bubble)
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: x, y: height + size), velocity: EffectVector(dx: 0, dy: rise),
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
                        velocity: EffectVector(dx: 0, dy: -height * range(0.3, 0.5)), delay: range(0, 2.4), life: range(1.2, 1.8), size: size,
                        sway: range(4, 10) * scale, swayRate: range(2, 4), phase: range(0, 6.28)))
        }
        cue(.shimmer, at: 0.08, intensity: 0.4, x: width / 2, pitch: 1.22)
        cue(.fizz, at: 0.3, intensity: 0.36, x: width / 2, pitch: 1.15)
    }

    /// Drawn `heart_rain` hearts helper kept for backwards compatibility if referenced.
    package mutating func drawnHeartRain() {
        for _ in 0..<count(26) {
            let size = range(12, 34) * scale
            front(.init(kind: .heart, color: pick(Self.loveReds), origin: CGPoint(x: width * range(0.03, 0.97), y: -size - height * range(0, 0.15)),
                        velocity: EffectVector(dx: range(-10, 10) * scale, dy: height * range(0.28, 0.42)), delay: range(0, 1.8),
                        life: range(2.6, 3.1), size: size, twinkle: chance(0.35), spin: 0.25, sway: range(8, 20) * scale,
                        swayRate: range(1.5, 3.2), phase: range(0, 6.28)))
        }
    }
}
