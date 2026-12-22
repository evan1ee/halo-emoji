#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
//         ├─ interaction (EffectStage.stream(.interaction, index): one per gesture response)
//         └─ performance (this file, variation version 2: drift heading, spin, flutter tempo, fine-particle count and each
//                         character's rock and size; ADR-0031)

/// Every derived stream, in one place: a salt is never reused, and a stream's value never depends on another's draws.
package enum EffectStreams {
    package static let playback: UInt64 = 0x9A7B
    package static let event: UInt64 = 0xE7E7
    package static let temporal: UInt64 = 0x7E39
    /// Variation version 2 (ADR-0031): the per-send performance. Its own stream, so version 1 values never move.
    package static let performance: UInt64 = 0x9E2F
    /// Under `performance`: the per-particle keep test of fine-particle thinning (a hash, never a draw).
    package static let thinning: UInt64 = 0x7A1D

    package static func rng(_ seed: UInt64, _ salt: UInt64) -> SplitMix { SplitMix(seed: EffectNoise.derive(seed, salt)) }

    package static func unit(_ rng: inout SplitMix) -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
}

/// What may vary for one effect, and how far: the artistic boundaries. Everything not listed is the effect's identity and
/// never varies (choreography, timing of events, shapes, emoji, the message).
package struct EffectVariationProfile: Sendable, Equatable, Codable {
    package enum Invariant: String, Sendable, Codable, CaseIterable { case color, energy, wind, flicker, performance }

    /// Per-send performance bounds (variation version 2, ADR-0031): how one send's performance may differ from another's.
    /// Every bound is small on purpose: different sends read as different takes of the same effect, never as another effect.
    package struct Performance: Sendable, Equatable, Codable {
        /// Heading change of free-drifting particles (confetti, snow, smoke, bokeh…), ± degrees.
        package var turn = 4.0
        /// Whether the whole show's particle spin may run the other way.
        package var spin = true
        /// Spin rate change, ± fraction.
        package var spinJitter = 0.12
        /// Secondary-motion tempo (sway, flutter, flap), ± fraction.
        package var tempo = 0.08
        /// Up to this share of fine particles (sparks, confetti, snow, stars, bokeh, pixels) left out.
        package var thin = 0.06
        /// Each character's rocking amplitude (its keyed rotations), ± fraction. The rest pose stays upright.
        package var rock = 0.15
        /// Each character's size, ± fraction.
        package var scale = 0.03
        /// Whether a lone character's rocking may start the other way (never for one that flips or shares the stage).
        package var mirror = true

        package static let none = Self(turn: 0, spin: false, spinJitter: 0, tempo: 0, thin: 0, rock: 0, scale: 0, mirror: false)
        package static let standard = Self()
        /// Hard ceilings, whatever a recipe says.
        package static let ceilings = (turn: 8.0, spinJitter: 0.25, tempo: 0.15, thin: 0.12, rock: 0.3, scale: 0.05)

        package func clamped() -> Self {
            var p = self
            p.turn = min(max(turn, 0), Self.ceilings.turn)
            p.spinJitter = min(max(spinJitter, 0), Self.ceilings.spinJitter)
            p.tempo = min(max(tempo, 0), Self.ceilings.tempo)
            p.thin = min(max(thin, 0), Self.ceilings.thin)
            p.rock = min(max(rock, 0), Self.ceilings.rock)
            p.scale = min(max(scale, 0), Self.ceilings.scale)
            return p
        }
    }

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
    /// Variation version 2 only; version 1 instances ignore it.
    package var performance = Performance.standard

    package static let neutral = Self(energy: [1, 1], eventJitter: 0, hue: 0, warmth: 0, wind: 0, flicker: 0, invariant: Set(Invariant.allCases),
                                      performance: .none)
    package static let standard = Self()
    /// Flames rise: their heading barely turns.
    package static let fire = Self(energy: [0.88, 1.12], eventJitter: 0.1, hue: 4, warmth: 0.1, wind: 14, flicker: 0.14, flickerRate: 2.4,
                                   performance: .init(turn: 2.5))
    package static let smoke = Self(energy: [0.9, 1.1], eventJitter: 0.06, hue: 3, warmth: 0.04, wind: 22, flicker: 0.1, flickerRate: 0.7)
    package static let cosmic = Self(energy: [0.88, 1.12], eventJitter: 0.08, hue: 10, warmth: 0.05, wind: 0, flicker: 0.06, flickerRate: 0.5)
    package static let weather = Self(energy: [0.85, 1.15], eventJitter: 0.1, hue: 3, warmth: 0.03, wind: 30, flicker: 0.04, flickerRate: 0.8)
    package static let celebration = Self(energy: [0.9, 1.12], eventJitter: 0.12, hue: 8, warmth: 0.05, wind: 8, flicker: 0.03, flickerRate: 1.2)
    /// Colours carry meaning (hearts, flags, rainbows): energy and wind vary, colour never does.
    /// The performance varies a little less too: a symbol's pose and composition carry its meaning.
    package static let symbolic = Self(energy: [0.92, 1.08], eventJitter: 0.06, hue: 0, warmth: 0, wind: 6, flicker: 0,
                               invariant: [.color, .flicker],
                               performance: .init(turn: 2, spinJitter: 0.08, tempo: 0.05, thin: 0.04, rock: 0.1, scale: 0.02))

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
        p.performance = performance.clamped()
        return p
    }

    /// The named profile families. A recipe names one in `variation.profile`; a shipped effect's definition carries one
    /// (D6: declared, never guessed from the id).
    package enum Family: String, CaseIterable, Sendable {
        case standard, fire, smoke, cosmic, weather, celebration, symbolic, neutral

        package var profile: EffectVariationProfile {
            switch self {
            case .standard: .standard
            case .fire: .fire
            case .smoke: .smoke
            case .cosmic: .cosmic
            case .weather: .weather
            case .celebration: .celebration
            case .symbolic: .symbolic
            case .neutral: .neutral
            }
        }

        /// A lookup from groups of ids (the shipped effects' frozen tables); ids not listed are `standard`.
        package static func table(_ groups: [Family: [String]]) -> [String: Family] {
            var out: [String: Family] = [:]
            for (family, ids) in groups { for id in ids { out[id] = family } }
            return out
        }
    }

    /// The profile of `effect`: its recipe's `variation` block over its definition's family (`standard` for an effect the
    /// library doesn't have, and for a recipe registered at run time that names none).
    package static func profile(for effect: String, in library: EffectLibrary) -> Self {
        let definition = library.definition(effect)
        let family = (definition?.family ?? .standard).profile
        let spec = definition?.recipe?.variation ?? definition?.recipeV5?.variation
        return spec.map { $0.profile(default: family) } ?? family
    }
}

/// One instance's resolved variation: drawn once at creation from the seed and a profile, then fixed for the playback.
/// Codable and versioned, so an instance can be stored, restored and compared across platforms.
package struct EffectVariation: Sendable, Equatable, Codable {
    /// Version 1: energy, colour, wind and temporal character (ADR-0006). Version 2 adds the per-send performance
    /// (ADR-0031). A message names the version it was sent with and replays with exactly that derivation; a stored
    /// variation of another version is re-derived, never mixed.
    package static let currentVersion = 2
    /// Every version this runtime can reproduce exactly.
    package static let supportedVersions = 1...currentVersion

    /// Defaults to 1: a variation built without `make` (the neutral one) has no performance, so it is version 1's.
    package var version = 1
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
    /// Version 2's per-send performance; nil in version 1 and when the profile holds it invariant. Optional, so a plan
    /// without it hashes and encodes exactly as before version 2 existed.
    package var performance: EffectPerformance?

    package static let neutral = Self()

    package init() {}

    package var isNeutral: Bool {
        energy == 1 && eventJitter == 0 && hue == 0 && warmth == 0 && windX == 0 && windY == 0 && flicker == 0 && performance == nil
    }

    /// Draws the instance's variation with the derivation of `version` (clamped to the supported range: a newer sender's
    /// version plays with this runtime's newest, so identity holds even where the performance can't be matched).
    /// Version 1 is always six draws from the playback stream in this order, whatever the profile, so a profile change
    /// moves only what it changes; version 2 adds six draws from the performance stream, so version 1 values never move.
    package static func make(seed: UInt64, profile: EffectVariationProfile, version: Int = currentVersion) -> Self {
        let p = profile.clamped()
        var rng = EffectStreams.rng(seed, EffectStreams.playback)
        let uEnergy = triangular(&rng), uHue = EffectStreams.unit(&rng) * 2 - 1, uWarm = EffectStreams.unit(&rng) * 2 - 1
        let uWindAngle = EffectStreams.unit(&rng), uWindStrength = EffectStreams.unit(&rng), uFlicker = EffectStreams.unit(&rng)
        var v = Self()
        v.version = min(max(version, supportedVersions.lowerBound), supportedVersions.upperBound)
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
        if v.version >= 2, !p.invariant.contains(.performance) {
            v.performance = EffectPerformance.make(seed: seed, bounds: p.performance)
        }
        return v
    }

    /// The variation a show of `effect` plays with: a stored one when it matches the seed and the version, otherwise
    /// derived from the seed and `effect`'s profile. The one function the player, the render CLI and the tests use, so a
    /// replay, a rebuild and the first play always agree.
    package static func resolve(effect: String, seed: UInt64, version: Int = currentVersion, stored: Self? = nil,
                                library: EffectLibrary) -> Self {
        let derived = make(seed: seed, profile: .profile(for: effect, in: library), version: version)
        guard let stored, stored.seed == seed, stored.version == derived.version else { return derived }
        return stored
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

/// One send's performance (variation version 2, ADR-0031): drawn once from the seed, fixed for every playback of the
/// message. Bounded by `EffectVariationProfile.Performance`, so each send is another take of the same effect.
package struct EffectPerformance: Sendable, Equatable, Codable {
    /// Heading change of free-drifting particles, degrees.
    package var turn = 0.0
    /// −1 runs every particle spin the other way.
    package var spinSign = 1.0
    package var spinScale = 1.0
    /// Secondary-motion tempo multiplier (sway, flutter, flap).
    package var tempo = 1.0
    /// Share of fine particles left out.
    package var thin = 0.0
    /// A lone character's keyed rotations run the other way.
    package var mirror = false
    /// Bounds of each character's rock and size (± fraction); `character(_:)` draws the values.
    package var rock = 0.0
    package var characterScale = 0.0
    /// The seed of the per-character and per-particle draws.
    package var seed: UInt64 = 0

    /// Always six draws from the performance stream in this order (turn, spin, spin rate, tempo, thin, mirror), whatever
    /// the bounds, so changing one bound moves only what it bounds.
    package static func make(seed: UInt64, bounds: EffectVariationProfile.Performance) -> Self {
        let q = bounds.clamped()
        var rng = EffectStreams.rng(seed, EffectStreams.performance)
        let uTurn = EffectStreams.unit(&rng), uSpin = EffectStreams.unit(&rng), uSpinScale = EffectStreams.unit(&rng)
        let uTempo = EffectStreams.unit(&rng), uThin = EffectStreams.unit(&rng), uMirror = EffectStreams.unit(&rng)
        var p = Self()
        p.turn = q.turn * (uTurn * 2 - 1)
        p.spinSign = q.spin && uSpin < 0.5 ? -1 : 1
        p.spinScale = 1 + q.spinJitter * (uSpinScale * 2 - 1)
        p.tempo = 1 + q.tempo * (uTempo * 2 - 1)
        p.thin = q.thin * uThin
        p.mirror = q.mirror && uMirror < 0.5
        p.rock = q.rock
        p.characterScale = q.scale
        p.seed = EffectNoise.derive(seed, EffectStreams.performance)
        return p
    }

    /// Character `index`'s rock (rotation multiplier, ≈1) and size (≈1): two draws from its own derived stream, so adding a
    /// character never moves another's.
    package func character(_ index: Int) -> (rock: Double, scale: Double) {
        guard rock > 0 || characterScale > 0 else { return (1, 1) }
        var rng = SplitMix(seed: EffectNoise.derive(seed, UInt64(index) &+ 1))
        let uRock = EffectStreams.unit(&rng), uScale = EffectStreams.unit(&rng)
        return (1 + rock * (uRock * 2 - 1), 1 + characterScale * (uScale * 2 - 1))
    }

    /// Whether fine-particle thinning keeps particle `index` of `layer` (1 back, 2 light, 3 front): a hash of the
    /// performance seed, never a draw, so it doesn't depend on any other particle.
    package func keepsParticle(layer: UInt64, index: Int) -> Bool {
        guard thin > 0 else { return true }
        let h = EffectNoise.derive(EffectNoise.derive(seed, EffectStreams.thinning), (layer << 32) | UInt64(index))
        return Double(h >> 11) / Double(UInt64(1) << 53) >= thin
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
    /// The fine kinds the performance may thin: many small, interchangeable pieces (never glows, glyphs, drawn symbols or
    /// anything a sub-emitter hangs on).
    package static let thinnable: Set<Particle.Kind> = [.spark, .confetti, .flake, .star, .bokeh, .pixel]
    /// A kind is thinned in a layer only when the layer has at least this many of it, so a small group never loses a member.
    package static let thinningMinimum = 16

    /// Motions whose heading the performance may turn: free drift. Targeted, bounced, simulated and orbiting paths keep
    /// their own (a bounce or a sub-emitter depends on where they land).
    package static func turnable(_ motion: Particle.Motion) -> Bool {
        switch motion {
        case .ballistic, .glide, .gust, .wave: true
        default: false
        }
    }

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
                if let tip = p.blade?.tip { p.blade?.tip = v.tint(tip) }
                if let tip = p.chain?.tip { p.chain?.tip = v.tint(tip) }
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
        for index in liquids.indices { liquids[index].colors = liquids[index].colors.map(v.tint) }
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
        applyPerformance(v)
    }

    /// The per-send performance (variation version 2, ADR-0031): bounded changes in how the show moves, never in what it is.
    /// Event timing, positions of anchored and bounced paths, emoji, colours of meaning and the message are untouched.
    /// Specified for every platform by the `plans` vectors in spec/conformance/send_seed_v1.json (`applyPerformance` in
    /// `@halo-fx/core`).
    package mutating func applyPerformance(_ variation: EffectVariation) {
        guard let v = variation.performance else { return }
        let turn = v.turn * .pi / 180, cosT = cos(turn), sinT = sin(turn)
        let spin = v.spinSign * v.spinScale
        func perform(_ particles: inout [Particle], layer: UInt64) {
            for index in particles.indices {
                var p = particles[index]
                if turn != 0, Self.drifting.contains(p.kind), Self.turnable(p.motion) {
                    p.velocity = EffectVector(dx: p.velocity.dx * cosT - p.velocity.dy * sinT,
                                              dy: p.velocity.dx * sinT + p.velocity.dy * cosT)
                }
                p.spin *= spin
                p.swayRate *= v.tempo
                p.flip *= v.tempo
                particles[index] = p
            }
            guard v.thin > 0 else { return }
            var counts: [Particle.Kind: Int] = [:]
            for p in particles where Self.thinnable.contains(p.kind) { counts[p.kind, default: 0] += 1 }
            var index = 0
            particles.removeAll { p in
                defer { index += 1 }
                guard Self.thinnable.contains(p.kind), counts[p.kind, default: 0] >= Self.thinningMinimum else { return false }
                if case .bounce = p.motion { return false }
                return !v.keepsParticle(layer: layer, index: index)
            }
        }
        perform(&back, layer: 1)
        perform(&light, layer: 2)
        perform(&front, layer: 3)
        let lone = characters.count == 1
        for index in characters.indices {
            let (rock, scale) = v.character(index)
            let mirror = v.mirror && lone && !characters[index].keyframes.contains(where: \.flipX)
            let turnBy = mirror ? -rock : rock
            for k in characters[index].keyframes.indices {
                characters[index].keyframes[k].rotation *= turnBy
                characters[index].keyframes[k].scaleX *= scale
                characters[index].keyframes[k].scaleY *= scale
            }
        }
    }
}
