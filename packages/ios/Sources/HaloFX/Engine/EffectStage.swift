import Foundation

/// What a choreography composes a show on: a seeded random stream, the screen's size and scale, the intensity, and
/// primitives to add particles, flashes and cues. Everything a show does goes through here, so the same seed always gives the
/// same calls in the same order, on every device.
///
/// Rules for choreographies (`Library/`): draw every random number from the stage (never `random()` or the clock); keep
/// positions relative to `width`, `height` and `scale`, and cue times independent of the screen's size; keep the show under
/// `EffectLimits.maximumDuration`; scale counts with `count(_:)`.
struct EffectStage {
    var script = EffectScript()
    /// The visual stream: every particle draw. Sound, touch and interaction draw from their own streams (`stream(_:)`), so
    /// adding or changing them never moves a particle.
    var random: SplitMix
    /// The show's seed (fresh per sent effect, fixed in tests).
    let seed: UInt64
    let width: Double
    let height: Double
    /// Points per "design point": motion is designed for a 390-point-wide phone and scales with the screen.
    let scale: Double
    let intensity: EffectIntensity
    /// The quality tier being built for: modules size their output and budgets to it.
    let tier: EffectTier
    /// Curves registered by name (a ring's radius) for later blocks to `ref`.
    var namedCurves: [String: EffectCurve] = [:]

    init(seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, tier: EffectTier = .high) {
        self.tier = tier
        random = SplitMix(seed: seed)
        self.seed = seed
        width = max(size.width, 1)
        height = max(size.height, 1)
        scale = min(width, height) / 390
        self.intensity = intensity
    }

    // MARK: Randomness

    mutating func unit() -> Double { Double(random.next() >> 11) / Double(UInt64(1) << 53) }
    mutating func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }
    mutating func chance(_ probability: Double) -> Bool { unit() < probability }
    mutating func pick<T>(_ values: [T]) -> T { values[Int(random.next() % UInt64(values.count))] }

    /// Independent random streams per modality ([Procedural Variation](docs/effects/experience/HALO_PROCEDURAL_VARIATION_SPECIFICATION.md)).
    enum Stream: UInt64 { case audio = 0xA0D1, haptic = 0x4A71, interaction = 0x1A7E }

    func stream(_ stream: Stream, _ index: Int = 0) -> SplitMix {
        SplitMix(seed: EffectNoise.derive(seed, stream.rawValue &+ UInt64(index)))
    }

    // MARK: Intensity

    /// `base` particles at normal intensity; fewer when subtle, more when epic.
    func count(_ base: Double) -> Int { Int(base * intensity.particles) }

    // MARK: Adding

    func pan(_ x: Double) -> Double { min(max((x / width) * 2 - 1, -1), 1) }

    /// A sound (and, for the kinds `EffectHapticsEngine` plays, a buzz) at `time`, panned to `x`, optionally pitch-shifted.
    mutating func cue(_ kind: EffectScript.Cue.Kind, at time: Double, intensity: Double, x: Double, pitch: Double = 1.0) {
        let level = intensity * self.intensity.loudness
        script.cues.append(.init(time: time, kind: kind, intensity: min(max(level, 0), 1), pan: pan(x),
                                 variation: random.next(), pitch: max(0.25, min(4.0, pitch))))
    }

    /// Emits a custom melodic motif of pitched notes (each tuple: `(time, pitchMultiplier, intensity)`).
    mutating func motif(_ notes: [(Double, Double, Double)], kind: EffectScript.Cue.Kind = .notePluck, x: Double? = nil) {
        let count = max(1, notes.count - 1)
        for (idx, note) in notes.enumerated() {
            let pos = x ?? width * (0.25 + 0.5 * Double(idx) / Double(count))
            cue(kind, at: note.0, intensity: note.2, x: pos, pitch: note.1)
        }
    }

    /// An explicit physical haptic beat synchronized with visual motion.
    mutating func haptic(_ kind: EffectScript.Haptic.Kind, at time: Double, intensity: Double,
                         sharpness: Double = 0.5, duration: Double = 0.08) {
        let level = min(max(intensity * self.intensity.loudness, 0.04), 1)
        script.haptics.append(.init(time: time, kind: kind, intensity: level,
                                    sharpness: min(max(sharpness, 0), 1), duration: max(0.02, duration)))
    }

    /// A radial screen-edge vignette (frost, heat, rose blush, crimson alarm, warm embrace).
    mutating func vignette(at time: Double, color: EffectColor, strength: Double, life: Double) {
        script.vignettes.append(.init(time: time, color: color, strength: strength, life: life))
    }

    /// One piece of fluttery blossom petal (`trail: 3`).
    mutating func petal(at origin: CGPoint, velocity: EffectVector, time: Double, palette: [EffectColor], gravity: Double, drag: Double) {
        front(.init(kind: .confetti, color: pick(palette), origin: origin, velocity: velocity, gravity: gravity, drag: drag,
                    delay: time, life: range(2.3, 3.2), size: range(6, 10) * scale, trail: 3,
                    spin: range(-4.5, 4.5), flip: range(1.0, 2.6), sway: range(10, 26) * scale, swayRate: range(1.8, 3.8),
                    phase: range(0, 6.28)))
    }

    /// A glowing calligraphic trim-path drawn smoothly along `points`.
    mutating func stroke(points: [CGPoint], color: EffectColor, delay: Double, life: Double, width: Double,
                         segment: Double = 0, twinkle: Bool = true, additive: Bool = true) {
        let particle = EffectScript.Particle(kind: .stroke, color: color, origin: .zero, velocity: .zero,
                                             delay: delay, life: life, size: width, trail: segment,
                                             twinkle: twinkle, points: points)
        if additive { light(particle) } else { front(particle) }
    }

    mutating func light(_ particle: EffectScript.Particle) { script.light.append(particle) }
    mutating func front(_ particle: EffectScript.Particle) { script.front.append(particle) }
    mutating func back(_ particle: EffectScript.Particle) { script.back.append(particle) }
    mutating func flash(at time: Double, color: EffectColor, strength: Double, life: Double) {
        script.flashes.append(.init(time: time, color: color, strength: strength, life: life))
    }

    /// A damped screen shake at `time` (amplitude in design points, scaled by screen and intensity).
    mutating func shake(at time: Double, amplitude: Double, life: Double, frequency: Double = 28) {
        let factor: Double = switch intensity {
        case .subtle: 0.55
        case .normal: 1
        case .epic: 1.25
        }
        script.shakes.append(.init(time: time, amplitude: amplitude * scale * factor, life: life,
                                   frequency: frequency, phase: range(0, 6.28)))
    }

    /// One piece of paper (or a petal, `shape` 3) that tumbles and flutters as it falls.
    mutating func confetti(at origin: CGPoint, velocity: EffectVector, time: Double, palette: [EffectColor], gravity: Double, drag: Double) {
        let shape = Double(random.next() % 6 == 0 ? 2 : random.next() % 4 == 0 ? 1 : 0)
        front(.init(kind: .confetti, color: pick(palette), origin: origin, velocity: velocity, gravity: gravity, drag: drag,
                    delay: time, life: range(2.4, 3.1), size: range(5, 8) * scale, trail: shape,
                    spin: range(-7, 7), flip: range(1.2, 3.5), sway: range(6, 18) * scale, swayRate: range(2, 5),
                    phase: range(0, 6.28)))
    }
}

extension EffectIntensity {
    /// How many particles, relative to normal.
    var particles: Double {
        switch self {
        case .subtle: 0.55
        case .normal: 1
        case .epic: 1.3
        }
    }

    /// How loud and how firm, relative to normal (epic is bigger, not louder: the limiter is already near full scale).
    var loudness: Double {
        switch self {
        case .subtle: 0.7
        case .normal, .epic: 1
        }
    }
}
