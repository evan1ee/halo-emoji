import SwiftUI

/// Everything one show does, worked out once before it starts: the particles to draw, the
/// screen flashes and veil, and the sound and haptic cues. The picture (`EffectRenderer`), the sound (`EffectAudioEngine`) and
/// the buzz (`EffectHapticsEngine`) all read this one script, so they stay in step, and the same effect, seed and intensity
/// give every device the same show (scaled to its screen). Pure and `Sendable`: it is built off the main thread.
///
/// Effects don't build scripts themselves: a choreography in `Library/` composes one on an `EffectStage`, and the engine
/// finishes it here (sorted cues, the time cap, Low Power thinning), so every effect gets the same guarantees.
struct EffectScript: Sendable {
    /// One drawn thing. Its motion is closed-form (gravity plus air drag), so a frame costs a few multiplications per particle.
    struct Particle: Sendable {
        enum Kind: Sendable {
            /// Light layer (added light): sparks, rocket comets, burst flashes.
            case spark, comet, flash
            /// Front layer: paper confetti and petals, emoji glyphs, balloons, snowflakes, four-point twinkle stars.
            case confetti, glyph, balloon, flake, star
            /// Back layer: drifting smoke, soft coloured glows.
            case smoke, glow
            /// Express shapes. Front: drawn hearts, soap bubbles, butterflies, rain streaks, expanding rings, comic
            /// bursts. Light: lightning bolts. Back: sun rays, aurora curtains.
            case heart, bubble, butterfly, drop, ring, burst
            case bolt
            case ray, ribbon
        }
        var kind: Kind
        var color: Color
        var origin: CGPoint
        var velocity: CGVector
        var gravity: Double = 0
        var drag: Double = 0
        var delay: Double
        var life: Double
        var size: Double
        /// Sparks and drops: seconds of path drawn behind the head. Confetti: 0 rectangle, 1 circle, 2 streamer, 3 petal, 4 leaf.
        /// Glyphs: which glyph. Rays: how many.
        var trail: Double = 0
        var twinkle = false
        var spin: Double = 0
        var flip: Double = 0
        var sway: Double = 0
        var swayRate: Double = 0
        var phase: Double = 0
        /// Glyphs: when their scale pulses (a heartbeat, a squeeze), seconds after `delay`; empty for none.
        var beats: [Double] = []
        /// An up-and-down drift like `sway`'s side to side (fireflies, butterflies), at 0.73 × `swayRate`.
        var bob: Double = 0
        /// Bolts: the jagged path, in screen points.
        var points: [CGPoint] = []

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
            if bob != 0 { y += bob * cos(swayRate * 0.73 * age + phase) }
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

    /// A damped screen-space shake offset for heavy impacts (mic drop, volcano, fist bump, boom).
    struct Shake: Sendable {
        var time: Double
        var amplitude: Double
        var life: Double
        var frequency: Double
        var phase: Double
    }

    /// A sound (and maybe a buzz) at `time`. `pan` is −1 (left) … 1 (right), from where it happens on screen.
    struct Cue: Sendable, Equatable {
        enum Kind: Sendable, Equatable, CaseIterable {
            case launch, whistle, boom, crackle, pop, bang, cannon, chime, heartbeat, shimmer
            /// Continuous motion cues: a meteor's rush, a soft wind, a hug's warm squeeze.
            case swoosh, breeze, squeeze
            /// Express audio cues: thunder, an electric crack, champagne fizz, a clap, a cartoon boing, a brass fanfare,
            /// rain, a music-box lullaby, a glass clink, an alert siren sweep, a snare drumroll, and a retro arcade arpeggio.
            case thunder, zap, fizz, clap, boing, fanfare, rain, lullaby, clink, siren, drumroll, arcade
        }
        var time: Double
        var kind: Kind
        var intensity: Double
        var pan: Double
        var variation: UInt64
    }

    /// One element particle forming an optional message on screen (`EffectTextFormation`, Style A).
    struct TextParticle: Sendable {
        var shape: EffectTextFormation.Shape
        var disperse: EffectTextFormation.Disperse
        var color: Color
        var origin: CGPoint
        var target: CGPoint
        var delay: Double
        var assembleDuration: Double
        var holdEnd: Double
        var life: Double
        var size: Double
        var arcHeight: Double
        var phase: Double
        var spin: Double
        var twinkleRate: Double
        var disperseVelocity: CGVector

        func state(at time: TimeInterval) -> (position: CGPoint, previous: CGPoint, alpha: Double, scale: Double)? {
            let age = time - delay
            guard age >= 0, age <= life else { return nil }

            let holdLocalEnd = holdEnd - delay
            if age < assembleDuration {
                let u = 1 - pow(1 - age / assembleDuration, 3)
                let prevAge = max(0, age - 0.04)
                let pu = 1 - pow(1 - prevAge / assembleDuration, 3)
                let arc = arcHeight > 0 ? -sin(u * .pi) * arcHeight : 0
                let prevArc = arcHeight > 0 ? -sin(pu * .pi) * arcHeight : 0
                let x = origin.x + (target.x - origin.x) * u
                let y = origin.y + (target.y - origin.y) * u + arc
                let px = origin.x + (target.x - origin.x) * pu
                let py = origin.y + (target.y - origin.y) * pu + prevArc
                return (CGPoint(x: x, y: y), CGPoint(x: px, y: py), min(1, age / 0.14), 0.65 + 0.35 * u)
            } else if age < holdLocalEnd {
                let bobAmp: Double = shape == .balloon ? 1.3 : (shape == .firefly ? 1.1 : 0.55)
                let x = target.x + cos(time * 3.1 + phase) * bobAmp * 0.7
                let y = target.y + sin(time * 3.6 + phase) * bobAmp
                var alpha = 1.0
                if shape == .spark || shape == .firefly {
                    alpha = 0.70 + 0.30 * sin(time * twinkleRate + phase)
                }
                let point = CGPoint(x: x, y: y)
                return (point, point, alpha, 1.0)
            } else {
                let dt = max(0, age - holdLocalEnd)
                let pdt = max(0, dt - 0.04)
                let disperseSpan = max(0.2, life - holdLocalEnd)
                let prog = min(1, dt / disperseSpan)
                let pos = dispersedPosition(dt: dt)
                let prev = dispersedPosition(dt: pdt)
                var alpha = max(0, 1 - pow(prog, 1.35))
                if shape == .spark {
                    alpha *= 0.45 + 0.55 * sin(time * 26 + phase)
                }
                return (pos, prev, alpha, max(0.3, 1 - prog * 0.35))
            }
        }

        private func dispersedPosition(dt: Double) -> CGPoint {
            switch disperse {
            case .gravity:
                return CGPoint(x: target.x + disperseVelocity.dx * dt * 0.65,
                               y: target.y + disperseVelocity.dy * dt * 0.75 + 210 * dt * dt)
            case .floatUp:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 4 + phase) * 16,
                               y: target.y + disperseVelocity.dy * dt)
            case .windRight:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + sin(dt * 5 + phase) * 18)
            case .flutterDown:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + sin(dt * 6 + phase) * 14,
                               y: target.y + disperseVelocity.dy * dt + 140 * dt * dt)
            case .crackle:
                return CGPoint(x: target.x + disperseVelocity.dx * dt,
                               y: target.y + disperseVelocity.dy * dt + 165 * dt * dt)
            case .wander:
                return CGPoint(x: target.x + disperseVelocity.dx * dt + cos(phase + dt * 2.5) * 24,
                               y: target.y + disperseVelocity.dy * dt + sin(phase + dt * 2.1) * 24)
            }
        }
    }

    var back: [Particle] = []
    var light: [Particle] = []
    var front: [Particle] = []
    var textParticles: [TextParticle] = []
    var textAdditive = false
    var flashes: [Flash] = []
    var shakes: [Shake] = []
    var cues: [Cue] = []
    var glyphs: [String] = []
    /// A dark veil behind the show (a night sky, so light shows up in Light Mode too): its strongest opacity, 0 for none.
    var backdrop: Double = 0
    var backdropColor = Color(red: 0.02, green: 0.03, blue: 0.1)
    var duration: Double = 0

    var particleCount: Int { back.count + light.count + front.count + textParticles.count }

    /// Empty, for the stage to fill.
    init() {}

    /// The show for `effect` (an `EffectRegistry` ID; an unknown one gives an empty, zero-length show). `density` below 1 thins
    /// the particles (Low Power Mode) without changing the show's timing or sound. When `message` is non-empty, element particles
    /// form the message on screen (Style A); when `message` is nil or empty, the original show is untouched.
    init(effect: String, seed: UInt64, size: CGSize, intensity: EffectPlayer.Intensity = .normal, density: Double = 1,
         message: String? = nil) {
        guard let definition = EffectRegistry.definition(effect) else { self.init(); return }
        var stage = EffectStage(seed: seed, size: size, intensity: intensity)
        definition.compose(&stage)
        self = stage.script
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
                    guard [.spark, .confetti, .smoke, .flake, .star, .drop, .bubble].contains(particle.kind) else { return false }
                    return Double((UInt64(index) &* 0x9E37_79B9_7F4A_7C15) >> 54) / 1024 >= density
                }
            }
            thin(&back); thin(&light); thin(&front)
        }
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedMessage, !trimmedMessage.isEmpty {
            let formation = EffectTextFormation.build(
                message: trimmedMessage,
                effect: effect,
                seed: seed,
                size: size,
                intensity: intensity,
                density: density
            )
            textParticles = formation.particles
            textAdditive = formation.additive
            if !textParticles.isEmpty {
                if backdrop == 0 { backdropColor = formation.backdropColor }
                backdrop = max(backdrop, formation.minBackdrop)
            }
        }
        let textEnds = textParticles.map { $0.delay + $0.life }
        let ends = (back + light + front).map { $0.delay + $0.life } + textEnds + flashes.map { $0.time + $0.life }
            + shakes.map { $0.time + $0.life } + cues.map { $0.time + 0.6 }
        duration = min(ends.max() ?? 0, EffectPlayer.maximumDuration)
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
