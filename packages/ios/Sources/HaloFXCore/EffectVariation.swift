import Foundation

// Randomize at creation, deterministic at playback ([Procedural Variation Specification](docs/effects/experience/HALO_PROCEDURAL_VARIATION_SPECIFICATION.md)).
//
// An experience instance has one seed (chosen when it is sent, carried in the event, the same on every device and replay).
// Everything variable derives from it through named, independent streams, so changing one never moves another:
//
//   seed ─┬─ visual      (EffectStage.random: every particle draw of the composition)
//         ├─ playback    (this file: the instance's energy, colour, wind, temporal character)
//         ├─ event       (this file: each moment's energy, keyed by its time slot)
//         ├─ temporal    (this file: the seed of the coherent noise the renderer evaluates at show time)
//         ├─ audio       (EffectStage.stream(.audio): sound draws in schema 3 tracks)
//         ├─ haptic      (EffectStage.stream(.haptic))
//         └─ interaction (EffectStage.stream(.interaction, index): one per gesture response)

/// Every derived stream, in one place: a salt is never reused, and a stream's value never depends on another's draws.
package enum EffectStreams {
    package static let playback: UInt64 = 0x9A7B
    package static let event: UInt64 = 0xE7E7
    package static let temporal: UInt64 = 0x7E39

    package static func rng(_ seed: UInt64, _ salt: UInt64) -> SplitMix { SplitMix(seed: EffectNoise.derive(seed, salt)) }

    package static func unit(_ rng: inout SplitMix) -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
}

/// What may vary for one effect, and how far: the artistic boundaries. Everything not listed is the effect's identity and
/// never varies (timing, choreography, counts, shapes, the message).
package struct EffectVariationProfile: Sendable, Equatable, Codable {
    package enum Invariant: String, Sendable, Codable, CaseIterable { case color, energy, wind, flicker }

    /// Instance energy range: the shared latent that every modality responds to (bigger burst, louder, stronger).
    package var energy: [Double] = [0.9, 1.1]
    /// How much one moment's energy strays from the instance's (± fraction).
    package var eventJitter = 0.08
    /// Hue rotation bound, degrees.
    package var hue = 6.0
    /// Warm/cool shift bound (0…0.15): positive warms, negative cools.
    package var warmth = 0.06
    /// Drift for airborne kinds (smoke, snow, bokeh, confetti…), design points per second.
    package var wind = 0.0
    /// Organic temporal change of soft kinds (flame, smoke, glow, bokeh): size breathing amplitude and rate.
    package var flicker = 0.0
    package var flickerRate = 1.6
    package var invariant: Set<Invariant> = []

    package static let neutral = Self(energy: [1, 1], eventJitter: 0, hue: 0, warmth: 0, wind: 0, flicker: 0, invariant: Set(Invariant.allCases))
    package static let standard = Self()
    package static let fire = Self(energy: [0.88, 1.12], eventJitter: 0.1, hue: 4, warmth: 0.1, wind: 14, flicker: 0.14, flickerRate: 2.4)
    package static let smoke = Self(energy: [0.9, 1.1], eventJitter: 0.06, hue: 3, warmth: 0.04, wind: 22, flicker: 0.1, flickerRate: 0.7)
    package static let cosmic = Self(energy: [0.88, 1.12], eventJitter: 0.08, hue: 10, warmth: 0.05, wind: 0, flicker: 0.06, flickerRate: 0.5)
    package static let weather = Self(energy: [0.85, 1.15], eventJitter: 0.1, hue: 3, warmth: 0.03, wind: 30, flicker: 0.04, flickerRate: 0.8)
    package static let celebration = Self(energy: [0.9, 1.12], eventJitter: 0.12, hue: 8, warmth: 0.05, wind: 8, flicker: 0.03, flickerRate: 1.2)
    /// Colours carry meaning (hearts, flags, rainbows): energy and wind vary, colour never does.
    package static let symbolic = Self(energy: [0.92, 1.08], eventJitter: 0.06, hue: 0, warmth: 0, wind: 6, flicker: 0,
                               invariant: [.color, .flicker])

    /// Hard ceilings a profile can't exceed, whatever a recipe says: beyond them an effect stops being itself.
    package static let ceilings = (energy: [0.75, 1.25], eventJitter: 0.2, hue: 15.0, warmth: 0.15, wind: 60.0, flicker: 0.3, flickerRate: 4.0)

    package func clamped() -> Self {
        var p = self
        let lo = min(max(energy.first ?? 1, Self.ceilings.energy[0]), 1), hi = max(min(energy.last ?? 1, Self.ceilings.energy[1]), 1)
        p.energy = [lo, hi]
        p.eventJitter = min(max(eventJitter, 0), Self.ceilings.eventJitter)
        p.hue = min(max(hue, 0), Self.ceilings.hue)
        p.warmth = min(max(warmth, 0), Self.ceilings.warmth)
        p.wind = min(max(wind, 0), Self.ceilings.wind)
        p.flicker = min(max(flicker, 0), Self.ceilings.flicker)
        p.flickerRate = min(max(flickerRate, 0.1), Self.ceilings.flickerRate)
        return p
    }

    /// The profile of `effect`: its recipe's `variation` block over its family.
    package static func profile(for effect: String, in library: EffectLibrary) -> Self {
        let family = family(of: effect)
        return library.recipe(effect)?.variation.map { $0.profile(default: family) } ?? family
    }

    /// The profile family of a registry effect, by what it depicts. A recipe's `variation` block overrides it.
    package static func family(of effect: String) -> Self {
        let id = effect.lowercased()
        func any(_ words: [String]) -> Bool { words.contains { id.contains($0) } }
        if any(["heart", "love", "kiss", "rose", "flag", "rainbow", "pride", "valentine", "ring_", "lock", "hug"]) { return .symbolic }
        if any(["fire", "flame", "campfire", "volcano", "dragon", "phoenix", "torch", "candle", "ember", "burn", "lava", "combust"]) {
            return .fire
        }
        if any(["smoke", "fog", "mist", "steam", "vanish", "haze", "genie"]) { return .smoke }
        if any(["black_hole", "galaxy", "nebula", "supernova", "meteor", "comet", "planet", "eclipse", "ufo", "cosmic", "space",
                "aurora", "star", "moon", "orbit", "portal", "wormhole"]) { return .cosmic }
        if any(["snow", "rain", "storm", "thunder", "lightning", "wind", "blizzard", "tornado", "leaf", "leaves", "autumn", "sakura",
                "ocean", "wave", "sea", "petal", "bubble", "cloud"]) { return .weather }
        if any(["firework", "confetti", "party", "celebrat", "balloon", "champagne", "cake", "birthday", "sparkler", "disco",
                "trophy", "victory", "cracker"]) { return .celebration }
        return .standard
    }
}

/// One instance's resolved variation: drawn once at creation from the seed and a profile, then fixed for the playback.
/// Codable and versioned, so an instance can be stored, restored and compared across platforms.
package struct EffectVariation: Sendable, Equatable, Codable {
    /// Bump when the derivation below changes: a stored variation of another version is re-derived, never mixed.
    package static let currentVersion = 1

    package var version = Self.currentVersion
    package var seed: UInt64 = 0
    /// The instance's latent energy (≈1): every modality's intensity, and visual speed, respond to it.
    package var energy = 1.0
    package var eventJitter = 0.0
    package var hue = 0.0
    package var warmth = 0.0
    /// Drift for airborne kinds, design points per second.
    package var windX = 0.0
    package var windY = 0.0
    package var flicker = 0.0
    package var flickerRate = 1.6
    package var temporalSeed: UInt64 = 0
    package var colorInvariant = true

    package static let neutral = Self()

    package var isNeutral: Bool {
        energy == 1 && eventJitter == 0 && hue == 0 && warmth == 0 && windX == 0 && windY == 0 && flicker == 0
    }

    /// Draws the instance's variation. Always six draws from the playback stream in this order, whatever the profile, so a
    /// profile change moves only what it changes.
    package static func make(seed: UInt64, profile: EffectVariationProfile) -> Self {
        let p = profile.clamped()
        var rng = EffectStreams.rng(seed, EffectStreams.playback)
        let uEnergy = triangular(&rng), uHue = EffectStreams.unit(&rng) * 2 - 1, uWarm = EffectStreams.unit(&rng) * 2 - 1
        let uWindAngle = EffectStreams.unit(&rng), uWindStrength = EffectStreams.unit(&rng), uFlicker = EffectStreams.unit(&rng)
        var v = Self()
        v.seed = seed
        v.temporalSeed = EffectNoise.derive(seed, EffectStreams.temporal)
        v.colorInvariant = p.invariant.contains(.color)
        if !p.invariant.contains(.energy) {
            v.energy = p.energy[0] + (p.energy[1] - p.energy[0]) * uEnergy
            v.eventJitter = p.eventJitter
        }
        if !v.colorInvariant {
            v.hue = p.hue * uHue
            v.warmth = p.warmth * uWarm
        }
        if !p.invariant.contains(.wind), p.wind > 0 {
            // Mostly sideways: wind from the left or right, a little up or down.
            let angle = (uWindAngle < 0.5 ? 0 : Double.pi) + (uWindAngle.truncatingRemainder(dividingBy: 0.5) - 0.25) * 0.8
            let strength = p.wind * (0.4 + 0.6 * uWindStrength)
            v.windX = cos(angle) * strength
            v.windY = sin(angle) * strength
        }
        if !p.invariant.contains(.flicker) {
            v.flicker = p.flicker * (0.75 + 0.25 * uFlicker)
            v.flickerRate = p.flickerRate
        }
        return v
    }

    /// Mean of two uniforms: most instances near the middle of the range, extremes rare.
    private static func triangular(_ rng: inout SplitMix) -> Double { (EffectStreams.unit(&rng) + EffectStreams.unit(&rng)) / 2 }

    /// The energy of the moment at `time`, shared by everything that happens then: a burst, its boom, its impact and its
    /// flash read the same value. The moment's stable identifier is its 30 ms time slot, so the value never depends on how
    /// many events came before it.
    package func eventEnergy(at time: Double) -> Double {
        guard eventJitter > 0 else { return energy }
        let slot = UInt64(bitPattern: Int64((time / 0.03).rounded()))
        var rng = EffectStreams.rng(EffectNoise.derive(seed, EffectStreams.event), slot)
        return energy * (1 + eventJitter * (EffectStreams.unit(&rng) * 2 - 1))
    }

    /// Organic change at show time `t` for particle `index`: coherent noise, continuous in `t`, the same at any frame rate.
    package func temporal(at t: Double, index: Int) -> Double {
        guard flicker > 0 else { return 0 }
        return flicker * EffectNoise.fbm(t * flickerRate, Double(index) * 1.618, 0.5, temporalSeed, octaves: 2)
    }

    // MARK: Response curves (each modality's artistic reading of the same energy)

    package static func visualSpeed(_ e: Double) -> Double { e.squareRoot() }
    package static func flashStrength(_ e: Double) -> Double { e }
    package static func audioLevel(_ e: Double) -> Double { pow(e, 0.8) }
    /// Bigger moments sound a touch deeper.
    package static func audioPitch(_ e: Double) -> Double { pow(e, -0.15) }
    package static func hapticLevel(_ e: Double) -> Double { pow(e, 1.2) }

    /// The colour with this instance's hue rotation and warmth.
    package func tint(_ color: EffectColor) -> EffectColor {
        guard !colorInvariant, hue != 0 || warmth != 0 else { return color }
        var (r, g, b) = (color.red, color.green, color.blue)
        if hue != 0 {
            // Rotation about the grey axis (exact for any colour, keeps luminance close).
            let a = hue * .pi / 180, cosA = cos(a), sinA = sin(a), k = (1 - cosA) / 3, s = sinA / 3.0.squareRoot()
            (r, g, b) = (r * (cosA + k) + g * (k - s) + b * (k + s),
                         r * (k + s) + g * (cosA + k) + b * (k - s),
                         r * (k - s) + g * (k + s) + b * (cosA + k))
        }
        r += warmth * 0.5
        b -= warmth * 0.5
        func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
        return EffectColor(red: clamp(r), green: clamp(g), blue: clamp(b), opacity: color.opacity)
    }
}

/// Seeded spatial distributions shared by the modules: natural, never a grid.
package enum EffectDistribution {
    /// `count` points filling a disc of `radius` evenly but irregularly: a sunflower (golden-angle) spiral with jitter, one
    /// draw per point for the angle and two for the offset, from `unit`.
    package static func disc(count: Int, center: CGPoint, radius: Double, jitter: Double = 0.3, unit: () -> Double) -> [CGPoint] {
        guard count > 0 else { return [] }
        let cell = (Double.pi * radius * radius / Double(count)).squareRoot()
        return (0..<count).map { k in
            let r = radius * ((Double(k) + 0.5) / Double(count)).squareRoot()
            let theta = Double(k) * 2.39996 + unit() * 0.4
            return CGPoint(x: center.x + cos(theta) * r + (unit() - 0.5) * cell * jitter,
                           y: center.y + sin(theta) * r + (unit() - 0.5) * cell * jitter)
        }
    }
}

extension EffectScript {
    /// The airborne kinds that wind carries.
    package static let drifting: Set<Particle.Kind> = [.smoke, .flake, .bokeh, .confetti, .bubble, .balloon, .glow, .star, .heart]
    /// The soft kinds whose size breathes with temporal variation.
    package static let breathing: Set<Particle.Kind> = [.flame, .smoke, .glow, .bokeh, .orb]

    /// Applies an instance's variation to the composed show, once, at creation. Timing, counts, shapes and the message
    /// never change; every intensity reads the energy of its own moment, so picture, sound and touch stay one experience.
    package mutating func apply(_ v: EffectVariation, scale: Double) {
        variation = v
        guard !v.isNeutral else { return }
        let wind = EffectVector(dx: v.windX * scale, dy: v.windY * scale)
        func vary(_ particles: inout [Particle]) {
            for index in particles.indices {
                var p = particles[index]
                let speed = EffectVariation.visualSpeed(v.eventEnergy(at: p.delay))
                p.velocity = EffectVector(dx: p.velocity.dx * speed, dy: p.velocity.dy * speed)
                if Self.drifting.contains(p.kind) {
                    p.velocity = EffectVector(dx: p.velocity.dx + wind.dx, dy: p.velocity.dy + wind.dy)
                }
                p.color = v.tint(p.color)
                particles[index] = p
            }
        }
        vary(&back)
        vary(&light)
        vary(&front)
        for index in flashes.indices {
            flashes[index].strength = min(1, flashes[index].strength * EffectVariation.flashStrength(v.eventEnergy(at: flashes[index].time)))
            flashes[index].color = v.tint(flashes[index].color)
        }
        for index in shakes.indices { shakes[index].amplitude *= v.eventEnergy(at: shakes[index].time) }
        for index in cues.indices {
            let e = v.eventEnergy(at: cues[index].time)
            cues[index].intensity = min(1, cues[index].intensity * EffectVariation.audioLevel(e))
            cues[index].pitch = max(0.25, min(4, cues[index].pitch * EffectVariation.audioPitch(e)))
        }
        for index in haptics.indices {
            let e = v.eventEnergy(at: haptics[index].time)
            haptics[index].intensity = min(1, max(0.04, haptics[index].intensity * EffectVariation.hapticLevel(e)))
        }
        for index in passes.indices {
            passes[index].strength = passes[index].strength.scaled(v.eventEnergy(at: passes[index].start))
        }
    }
}
