import SwiftUI

/// Everything one show does, worked out once before it starts (Halo Effects Engine, D157, D158): the particles to draw, the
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
            /// Added with Express (D159). Front: drawn hearts, soap bubbles, butterflies, rain streaks, expanding rings, comic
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

    /// A sound (and maybe a buzz) at `time`. `pan` is −1 (left) … 1 (right), from where it happens on screen.
    struct Cue: Sendable, Equatable {
        enum Kind: Sendable, Equatable, CaseIterable {
            case launch, whistle, boom, crackle, pop, bang, cannon, chime, heartbeat, shimmer
            /// Added with the engine (D158): a meteor's rush, a soft wind, a hug's warm squeeze.
            case swoosh, breeze, squeeze
            /// Added with Express (D159): thunder, an electric crack, champagne fizz, a clap, a cartoon boing, a brass fanfare,
            /// rain, a music-box lullaby.
            case thunder, zap, fizz, clap, boing, fanfare, rain, lullaby
        }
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
    /// A dark veil behind the show (a night sky, so light shows up in Light Mode too): its strongest opacity, 0 for none.
    var backdrop: Double = 0
    var backdropColor = Color(red: 0.02, green: 0.03, blue: 0.1)
    var duration: Double = 0

    var particleCount: Int { back.count + light.count + front.count }

    /// Empty, for the stage to fill.
    init() {}

    /// The show for `effect` (an `EffectRegistry` ID; an unknown one gives an empty, zero-length show). `density` below 1 thins
    /// the particles (Low Power Mode) without changing the show's timing or sound.
    init(effect: String, seed: UInt64, size: CGSize, intensity: EffectPlayer.Intensity = .normal, density: Double = 1) {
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
        let ends = (back + light + front).map { $0.delay + $0.life } + flashes.map { $0.time + $0.life } + cues.map { $0.time + 0.6 }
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
