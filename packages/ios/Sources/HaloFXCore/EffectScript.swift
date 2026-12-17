import Foundation

/// Everything one show does, worked out once before it starts: the particles to draw, the
/// screen flashes and veil, and the sound and haptic cues. The picture (`EffectRenderer`), the sound (`EffectAudioEngine`) and
/// the buzz (`EffectHapticsEngine`) all read this one script, so they stay in step, and the same effect, seed and intensity
/// give every device the same show (scaled to its screen). Pure and `Sendable`: it is built off the main thread.
///
/// Effects don't build scripts themselves: a choreography in `Library/` composes one on an `EffectStage`, and the engine
/// finishes it here (sorted cues, the time cap, Low Power thinning), so every effect gets the same guarantees.
package struct EffectScript: Sendable {
    /// The small particles Low Power Mode thins (`density` below 1); the others always draw.
    package static let thinnedInLowPower: Set<Particle.Kind> = [.spark, .confetti, .smoke, .flake, .star, .drop, .bubble, .bokeh, .pixel]

    /// Whether the particle at `index` of its layer survives thinning to `density` (0…1): thinnable kinds keep a fixed,
    /// index-hashed share, everything else always stays. Low Power Mode applies it when the script is built; the quality
    /// governor (ADR-0020) applies the same hash at render time, so both thin the same particles.
    package static func keeps(_ kind: Particle.Kind, index: Int, density: Double) -> Bool {
        guard density < 1, thinnedInLowPower.contains(kind) else { return true }
        return Double((UInt64(index) &* 0x9E37_79B9_7F4A_7C15) >> 54) / 1024 < density
    }

    /// Declarative 2D dynamic point/spot light evaluated in Metal fragment shaders (Phase 3, max 8 active per frame).
    package struct PointLight: Sendable, Equatable {
        package var position: CGPoint
        /// Optional character ID to track dynamically at frame evaluation time.
        package var anchorCharacter: String?
        package var offsetX: Double
        package var offsetY: Double
        package var color: EffectColor
        package var intensity: EffectCurve
        package var radius: EffectCurve
        package var start: Double
        package var end: Double
        package var falloff: Double
        package var rim: Double

        package init(
            position: CGPoint,
            anchorCharacter: String? = nil,
            offsetX: Double = 0,
            offsetY: Double = 0,
            color: EffectColor,
            intensity: EffectCurve,
            radius: EffectCurve,
            start: Double,
            end: Double,
            falloff: Double = 1.6,
            rim: Double = 0.65
        ) {
            self.position = position
            self.anchorCharacter = anchorCharacter
            self.offsetX = offsetX
            self.offsetY = offsetY
            self.color = color
            self.intensity = intensity
            self.radius = radius
            self.start = start
            self.end = end
            self.falloff = falloff
            self.rim = rim
        }

        package func isActive(at time: Double) -> Bool {
            time >= start && time <= end
        }
    }

    /// A volumetric light cone dust can be lit by (`material: .dust`). Angles are radians, screen space; `spin` matches
    /// the beam particle's sweep so the lit region follows a moving beam.
    package struct LightCone: Sendable, Equatable {
        package var origin: CGPoint
        package var angle: Double
        package var spin: Double
        package var spread: Double
        package var reach: Double
        package var start: Double
        package var life: Double

        /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
        package init(
            origin: CGPoint,
            angle: Double,
            spin: Double,
            spread: Double,
            reach: Double,
            start: Double,
            life: Double
        ) {
            self.origin = origin
            self.angle = angle
            self.spin = spin
            self.spread = spread
            self.reach = reach
            self.start = start
            self.life = life
        }
    }

    /// A short full-screen wash of light, for big bursts and bangs.
    package struct Flash: Sendable {
        package var time: Double
        package var color: EffectColor
        package var strength: Double
        package var life: Double

        /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
        package init(
            time: Double,
            color: EffectColor,
            strength: Double,
            life: Double
        ) {
            self.time = time
            self.color = color
            self.strength = strength
            self.life = life
        }
    }

    /// A damped screen-space shake offset for heavy impacts (mic drop, volcano, fist bump, boom).
    package struct Shake: Sendable {
        package var time: Double
        package var amplitude: Double
        package var life: Double
        package var frequency: Double
        package var phase: Double
    }

    /// A radial edge glow / frost / heat / alarm vignette framing the screen borders.
    package struct Vignette: Sendable {
        package var time: Double
        package var color: EffectColor
        package var strength: Double
        package var life: Double
    }

    /// Room/acoustic reverb space for audio rendering so intimate shows feel close and cosmic shows feel vast.
    package enum AcousticSpace: Sendable, Equatable, CaseIterable {
        case intimate, studio, outdoor, cathedral
    }

    /// An explicit physical haptic choreography event, synchronized with picture and sound.
    package struct Haptic: Sendable, Equatable {
        package enum Kind: Sendable, Equatable, CaseIterable {
            case tap, thud, swell, flutter, pulse
        }
        package var time: Double
        package var kind: Kind
        package var intensity: Double
        package var sharpness: Double
        package var duration: Double
    }

    /// A sound (and maybe a buzz) at `time`. `pan` is −1 (left) … 1 (right), from where it happens on screen.
    package struct Cue: Sendable, Equatable {
        package enum Kind: Sendable, Equatable, CaseIterable {
            case launch, whistle, boom, crackle, pop, bang, cannon, chime, heartbeat, shimmer
            /// Continuous motion cues: a meteor's rush, a soft wind, a hug's warm squeeze.
            case swoosh, breeze, squeeze
            /// Express audio cues: thunder, an electric crack, champagne fizz, a clap, a cartoon boing, a brass fanfare,
            /// rain, a music-box lullaby, a glass clink, an alert siren sweep, a snare drumroll, and a retro arcade arpeggio.
            case thunder, zap, fizz, clap, boing, fanfare, rain, lullaby, clink, siren, drumroll, arcade
            /// Craftsmanship audio cues: resonant bell, harp glissando, water splash, hearth fire, crystalline ice,
            /// cosmic vortex, crowd applause, bubble pop, delicate sparkle ping, comic honk, digital glitch, temple gong,
            /// sub-bass drop, and pentatonic wind chimes.
            case bell, harp, splash, fire, ice, vortex, applause, bubblePop, sparklePing, honk, glitch, gong, bassDrop, windChime
            /// Bespoke musical & foley voices: pitched melodic pluck, warm harmonic pad swell, playful kiss pop,
            /// metallic scissor snip, mechanical padlock latch, pressurized steam hiss, hollow bottle cork pop,
            /// bubbly marimba giggle, mythic breath roar, papery wing/page flutter, punchy disco groove beat,
            /// stage spotlight/camera shutter snap, and ethereal glass-harmonica crystal choir.
            case notePluck, padSwell, kissPop, snip, lockClick, steamHiss, corkPop, laughChime, roar, flutter, discoBeat, cameraSnap, crystalChoir
        }
        package var time: Double
        package var kind: Kind
        package var intensity: Double
        package var pan: Double
        package var variation: UInt64
        package var pitch: Double = 1.0
        /// Optional shaping (schema 3): an envelope and a loop. nil plays the voice as synthesised.
        package var shape: Shape?

        package struct Shape: Sendable, Equatable {
            package var attack: Double = 0
            package var release: Double = 0
            /// Repeat the voice until this show time, crossfading each repeat over `crossfade` seconds.
            package var loopUntil: Double?
            package var crossfade: Double = 0.02
        }
    }

    package var back: [Particle] = []
    package var light: [Particle] = []
    package var front: [Particle] = []
    package var textParticles: [TextParticle] = []
    package var textAdditive = false
    /// Optional recipe-supplied text formation profile (`visual.text` in Schema 5).
    package var customTextProfile: EffectTextFormation.Profile?
    package var flashes: [Flash] = []
    package var shakes: [Shake] = []
    package var vignettes: [Vignette] = []
    package var cues: [Cue] = []
    package var haptics: [Haptic] = []
    package var lights: [LightCone] = []
    /// Declarative 2D dynamic point lights evaluated in the Metal compositor (Phase 3, max 8 active per frame).
    package var pointLights: [PointLight] = []
    package var glyphs: [String] = []
    /// Precomposed Halo Emoji character tracks (ADR-0030, Phase 2), sorted by `zIndex`.
    package var characters: [CharacterTrack] = []
    /// A dark veil behind the show (a night sky, so light shows up in Light Mode too): its strongest opacity, 0 for none.
    package var backdrop: Double = 0
    package var backdropColor = EffectColor(red: 0.02, green: 0.03, blue: 0.1)
    package var backdropDelay: Double = 0
    package var backdropFadeIn: Double = 0.35
    package var backdropHoldEnd: Double?
    package var acousticSpace: AcousticSpace = .outdoor
    package var duration: Double = 0
    /// Named acts, beats and an optional time remap (Choreography).
    package var timeline = EffectTimeline()
    /// Light & Surface passes, already fitted to `tier`.
    package var passes: [EffectPass] = []
    /// The quality tier the show was built for.
    package var tier: EffectTier = .high
    /// Experience layer (schema 3): what a gesture does, the Reduce Motion still, the recipe's own mix.
    package var interactions: [EffectInteraction] = []
    package var posterTime: Double?
    package var defaults = ExperienceDefaults()
    /// The show's seed (interaction responses derive theirs from it).
    package var seed: UInt64 = 0
    /// The instance's variation, applied at creation; the renderer reads its temporal part each frame.
    package var variation = EffectVariation.neutral

    package var particleCount: Int { back.count + light.count + front.count + textParticles.count }

    /// Empty, for the stage to fill.
    package init() {}

    /// The show for `effect` in `library` (an unknown id gives an empty, zero-length show). `density` below 1 thins
    /// the particles (Low Power Mode) without changing the show's timing or sound. When `message` is non-empty, element particles
    /// form the message on screen (Style A), drawn by `glyphs`; when `message` is nil or empty, or there is no `glyphs`, the
    /// original show is untouched.
    package init(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal, density: Double = 1,
         message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral, in library: EffectLibrary) {
        guard let definition = library.definition(effect) else { self.init(); return }
        var stage = EffectStage(seed: seed, size: size, intensity: intensity, tier: tier)
        definition.compose(&stage)
        self.init(composed: stage.script, effect: effect, seed: seed, size: size, intensity: intensity, density: density,
                  message: message, glyphs: glyphs, tier: tier, shadersAvailable: shadersAvailable, variation: variation,
                  library: library)
    }

    /// Finishes a composed script: sorts cues, fits lives into the show, thins for Low Power, forms the message, fits passes
    /// to the tier and measures the duration. Shared by registry effects and test-only recipe books.
    package init(composed: EffectScript, effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity = .normal,
         density: Double = 1, message: String? = nil, glyphs: (any GlyphRasterizer)? = nil, tier: EffectTier = .high,
         shadersAvailable: Bool = true, variation: EffectVariation = .neutral, library: EffectLibrary = .empty) {
        self = composed
        self.seed = seed
        // The instance's variation goes on before anything is fitted or thinned, so every later step sees the final show.
        apply(variation, scale: min(size.width, size.height) / EffectLimits.designWidth)
        fitPasses(to: tier, shadersAvailable: shadersAvailable)
        cues.sort { $0.time < $1.time }
        haptics.sort { $0.time < $1.time }
        // Nothing outlives the show: a late particle just fades a little sooner.
        let limit = EffectLimits.maximumDuration - 0.05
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
                    return !Self.keeps(particle.kind, index: index, density: density)
                }
            }
            thin(&back); thin(&light); thin(&front)
        }
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedMessage, !trimmedMessage.isEmpty, let glyphs {
            let formation = EffectTextFormation.build(
                message: trimmedMessage,
                effect: effect,
                seed: seed,
                size: size,
                intensity: intensity,
                density: density,
                glyphs: glyphs,
                library: library,
                overrideProfile: customTextProfile
            )
            textParticles = formation.particles
            textAdditive = formation.additive
            if !textParticles.isEmpty {
                if backdrop == 0 { backdropColor = formation.backdropColor }
                backdrop = max(backdrop, formation.minBackdrop)
            }
        }
        let textEnds = textParticles.map { $0.delay + $0.life }
        let characterEnds = characters.map(\.end)
        let ends = (back + light + front).map { $0.delay + $0.life } + textEnds + characterEnds + flashes.map { $0.time + $0.life }
            + shakes.map { $0.time + $0.life } + vignettes.map { $0.time + $0.life }
            + cues.map { $0.time + 0.6 } + haptics.map { $0.time + $0.duration }
        let passEnds = passes.map { min($0.end, EffectLimits.maximumDuration) }
        duration = min((ends + passEnds).max() ?? 0, EffectLimits.maximumDuration)
        // A remapped show runs for its remap's length in show time (slow motion lasts longer, within the cap).
        if let remapped = timeline.remappedDuration { duration = min(max(remapped, 0), EffectLimits.maximumDuration) }
    }
}

/// A small, fast, seedable generator, so a seed gives the same show on every device.
package struct SplitMix: RandomNumberGenerator, Sendable {
    private var state: UInt64
    package init(seed: UInt64) { state = seed }
    package mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
