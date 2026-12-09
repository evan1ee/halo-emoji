import Foundation

// Schema 3: the experience layer of a recipe ([Experience Recipe Specification](docs/effects/experience/HALO_EXPERIENCE_RECIPE_SPECIFICATION.md)).
// Identity, audio and haptic tracks on the shared timeline, interaction, variation bounds, quality and requirements. Every
// key is optional and platform-independent: names of sounds and feelings, never AVAudioEngine or Core Haptics types.
extension EffectRecipe {
    struct AudioSpec: Decodable, Sendable {
        /// The recipe's own mix, 0…1 (applied after the reader's volume).
        var gain: Double?
        let tracks: [AudioTrack]
    }

    struct AudioTrack: Decodable, Sendable {
        var id: String?
        /// `impact`, `buildup`, `ambient`, `detail`: a mixing hint (ambient sits under impacts).
        var role: String?
        let events: [AudioEvent]
    }

    struct AudioEvent: Decodable, Sendable {
        let t: EffectTimeRef
        /// A voice (`EffectScript.Cue.Kind` name); or `variants` to pick one by weight.
        var sound: String?
        var variants: [Variant]?
        var gain: Double?
        var gainJitter: Double?
        /// A pitch multiplier, or `[low, high]` drawn per event from the audio stream.
        var pitch: Span?
        var timingJitter: Double?
        /// Pan as a screen fraction.
        var x: Double?
        var envelope: Envelope?
        var loop: Loop?
    }

    struct Variant: Decodable, Sendable {
        let sound: String
        var weight: Double?
    }

    struct Envelope: Decodable, Sendable {
        var attack: Double?
        var release: Double?
    }

    struct Loop: Decodable, Sendable {
        let until: EffectTimeRef
        var crossfade: Double?
    }

    struct HapticSpec: Decodable, Sendable {
        var gain: Double?
        let tracks: [HapticTrack]
    }

    struct HapticTrack: Decodable, Sendable {
        let events: [HapticEvent]
    }

    struct HapticEvent: Decodable, Sendable {
        let t: EffectTimeRef
        /// `tap`, `thud`, `swell`, `flutter`, `pulse`, or `impact`, `rumble`, `ramp`, `pattern`.
        let kind: String
        /// `impact` presets: `light`, `medium`, `heavy`, `rigid`, `soft`.
        var style: String?
        var intensity: Span?
        var sharpness: Double?
        var duration: Double?
        /// `pattern`: a tap `every` seconds, `count` times, tapering.
        var every: Double?
        var count: Int?
        var timingJitter: Double?
        /// Dropped first when the comfort budget is exceeded.
        var optional: Bool?
    }

    struct InteractionSpec: Decodable, Sendable {
        /// `tap`, `longPress` or `drag`.
        let on: String
        /// Particles spawned where the finger is (a recipe layer; its `at` is replaced by the touch).
        var layer: Layer?
        var sound: String?
        var soundIntensity: Double?
        var haptic: Double?
        var sharpness: Double?
        /// Most responses per show (default 12).
        var limit: Int?
    }

    struct VariationSpec: Decodable, Sendable {
        /// Default jitter bounds for this recipe's audio and haptic events.
        var pitch: Double?
        var timing: Double?
        var gain: Double?
        /// The instance profile: a named family (`standard`, `fire`, `smoke`, `cosmic`, `weather`, `celebration`, `symbolic`,
        /// `neutral`) and overrides. Clamped to the hard ceilings in `EffectVariationProfile`.
        var profile: String?
        var energy: [Double]?
        var eventJitter: Double?
        var hue: Double?
        var warmth: Double?
        var wind: Double?
        var flicker: Double?
        var flickerRate: Double?
        var invariant: [String]?

        static let families: [String: EffectVariationProfile] = [
            "standard": .standard, "fire": .fire, "smoke": .smoke, "cosmic": .cosmic, "weather": .weather,
            "celebration": .celebration, "symbolic": .symbolic, "neutral": .neutral,
        ]

        func profile(default fallback: EffectVariationProfile) -> EffectVariationProfile {
            var p = profile.flatMap { Self.families[$0] } ?? fallback
            if let energy, energy.count == 2 { p.energy = energy }
            if let eventJitter { p.eventJitter = eventJitter }
            if let hue { p.hue = hue }
            if let warmth { p.warmth = warmth }
            if let wind { p.wind = wind }
            if let flicker { p.flicker = flicker }
            if let flickerRate { p.flickerRate = flickerRate }
            if let invariant { p.invariant.formUnion(invariant.compactMap(EffectVariationProfile.Invariant.init(rawValue:))) }
            return p.clamped()
        }
    }

    struct QualitySpec: Decodable, Sendable {
        /// The Reduce Motion still: the experience's identity moment.
        var poster: EffectTimeRef?
    }

    struct Requires: Decodable, Sendable {
        /// `optional` or `preferred`; never `required` (sound and touch are always the reader's choice).
        var audio: String?
        var haptics: String?
    }

    /// Identity of an experience. `loop` is `once` (the only behaviour today; shows are ≤ 5 s one-shots).
    static let loops: Set<String> = ["once"]
    static let gestures: Set<String> = ["tap", "longPress", "drag"]
    static let requirementLevels: Set<String> = ["optional", "preferred"]
    typealias ImpactStyle = (kind: EffectScript.Haptic.Kind, intensity: Double, sharpness: Double, duration: Double)
    static let mediumImpact: ImpactStyle = (.tap, 0.7, 0.5, 0.02)
    static let impactStyles: [String: ImpactStyle] = [
        "light": (.tap, 0.45, 0.6, 0.02), "medium": mediumImpact, "heavy": (.thud, 0.95, 0.3, 0.12),
        "rigid": (.tap, 0.8, 0.9, 0.02), "soft": (.thud, 0.55, 0.15, 0.1),
    ]
    static let experienceHapticKinds: Set<String> = ["impact", "rumble", "ramp", "pattern"]
    /// Bounds that keep variation recognisable: a beat never drifts off its frame, a voice never changes character.
    static let maxPitchJitter = 0.12, maxTimingJitter = 0.03, maxGainJitter = 0.25
    /// Continuous haptic energy budget per show (∑ intensity × seconds): beyond it touch becomes noise.
    static let hapticComfortBudget = 1.2

    var hasExperienceKeys: Bool {
        name != nil || version != nil || category != nil || summary != nil || loop != nil || audio != nil || haptic != nil
            || interaction != nil || variation != nil || quality != nil || requires != nil
    }

    func experienceProblems(_ line: EffectTimeline) -> [String] {
        var found: [String] = []
        if hasExperienceKeys, (schema ?? 1) < 3 { found.append("experience keys need schema 3") }  // l10n:exempt: recipe diagnostic for tests
        if let loop, !Self.loops.contains(loop) { found.append("loop \(loop)") }
        // Sound and touch are scheduled in show time; a time remap would move the picture off their beats.
        if !line.remap.isEmpty, audio != nil || haptic != nil {
            found.append("audio and haptic tracks cannot be combined with a time remap")  // l10n:exempt: recipe diagnostic for tests
        }
        func check(_ ref: EffectTimeRef, _ what: String) {
            for label in line.unknownLabels(in: ref) { found.append("\(what) names unknown \(label)") }  // l10n:exempt: recipe diagnostic for tests
        }
        let pitchBound = min(variation?.pitch ?? Self.maxPitchJitter, Self.maxPitchJitter)
        for (trackIndex, track) in (audio?.tracks ?? []).enumerated() {
            for (index, event) in track.events.enumerated() {
                let name = "audio \(trackIndex).\(index)"  // l10n:exempt: diagnostic for tests and logs
                check(event.t, name)
                if let loop = event.loop { check(loop.until, name) }
                let sounds = (event.variants ?? []).map(\.sound) + [event.sound].compactMap { $0 }
                if sounds.isEmpty { found.append("\(name) has no sound") }  // l10n:exempt: recipe diagnostic for tests
                for sound in sounds where Self.cueKinds[sound] == nil { found.append("\(name) sound \(sound)") }
                if let pitch = event.pitch, pitch.high > 0, pitch.high / max(pitch.low, 1e-6) > 1 + 2 * pitchBound + 1e-9 {
                    found.append("\(name) pitch range too wide")  // l10n:exempt: recipe diagnostic for tests
                }
                if (event.timingJitter ?? 0) > Self.maxTimingJitter { found.append("\(name) timing jitter too wide") }  // l10n:exempt: recipe diagnostic for tests
                if (event.gainJitter ?? 0) > Self.maxGainJitter { found.append("\(name) gain jitter too wide") }  // l10n:exempt: recipe diagnostic for tests
            }
        }
        var energy = 0.0, optionalEnergy = 0.0
        for (trackIndex, track) in (haptic?.tracks ?? []).enumerated() {
            for (index, event) in track.events.enumerated() {
                let name = "haptic \(trackIndex).\(index)"  // l10n:exempt: diagnostic for tests and logs
                check(event.t, name)
                if Self.hapticKinds[event.kind] == nil, !Self.experienceHapticKinds.contains(event.kind) { found.append("\(name) kind \(event.kind)") }
                if event.kind == "impact", let style = event.style, Self.impactStyles[style] == nil { found.append("\(name) style \(style)") }
                if (event.timingJitter ?? 0) > Self.maxTimingJitter { found.append("\(name) timing jitter too wide") }  // l10n:exempt: recipe diagnostic for tests
                if ["swell", "pulse", "rumble", "ramp"].contains(event.kind) {
                    let e = (event.intensity?.high ?? 0.6) * (event.duration ?? 0.3)
                    energy += e
                    if event.optional == true { optionalEnergy += e }
                }
            }
        }
        if energy - optionalEnergy > Self.hapticComfortBudget {
            found.append("haptics exceed the comfort budget")  // l10n:exempt: recipe diagnostic for tests
        }
        for (index, spec) in (interaction ?? []).enumerated() {
            if !Self.gestures.contains(spec.on) { found.append("interaction \(index) gesture \(spec.on)") }  // l10n:exempt: diagnostic for tests and logs
            if let sound = spec.sound, Self.cueKinds[sound] == nil { found.append("interaction \(index) sound \(sound)") }  // l10n:exempt: diagnostic for tests and logs
            if let layer = spec.layer, Self.kinds[layer.kind] == nil { found.append("interaction \(index) kind \(layer.kind)") }  // l10n:exempt: diagnostic for tests and logs
            if spec.layer == nil, spec.sound == nil, spec.haptic == nil { found.append("interaction \(index) does nothing") }  // l10n:exempt: recipe diagnostic for tests
        }
        if let name = variation?.profile, VariationSpec.families[name] == nil { found.append("variation profile \(name)") }  // l10n:exempt: diagnostic for tests and logs
        for name in variation?.invariant ?? [] where EffectVariationProfile.Invariant(rawValue: name) == nil {
            found.append("variation invariant \(name)")  // l10n:exempt: diagnostic for tests and logs
        }
        if let energy = variation?.energy, energy.count != 2 || energy[0] > energy[1] { found.append("variation energy range") }  // l10n:exempt: diagnostic for tests and logs
        if let poster = quality?.poster { check(poster, "quality poster") }  // l10n:exempt: diagnostic for tests and logs
        for level in [requires?.audio, requires?.haptics].compactMap({ $0 }) where !Self.requirementLevels.contains(level) {
            found.append("requires \(level)")  // l10n:exempt: recipe diagnostic for tests
        }
        return found
    }
}

extension EffectRecipe.Span {
    func draw(_ rng: inout SplitMix) -> Double { low + (high - low) * (Double(rng.next() >> 11) / Double(UInt64(1) << 53)) }
}

extension EffectStage {
    /// The experience layer: sound and touch on the timeline from their own random streams, then interaction, the Reduce
    /// Motion still and the recipe's mix. Runs after every visual block, and never touches `random`.
    mutating func performExperience(_ recipe: EffectRecipe) {
        let line = script.timeline
        var sound = stream(.audio)
        func unit(_ rng: inout SplitMix) -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }
        func jitter(_ amount: Double?, _ rng: inout SplitMix) -> Double { (unit(&rng) * 2 - 1) * (amount ?? 0) }
        for track in recipe.audio?.tracks ?? [] {
            for event in track.events {
                // Every event draws the same five numbers whatever it uses, so editing one never shifts the next.
                let pick = unit(&sound), pitchDraw = unit(&sound), gainDraw = jitter(event.gainJitter, &sound)
                let timeDraw = jitter(event.timingJitter, &sound), variation = sound.next()
                var name = event.sound
                if let variants = event.variants, !variants.isEmpty {
                    let total = variants.reduce(0) { $0 + max($1.weight ?? 1, 0) }
                    var target = pick * total
                    name = variants.last?.sound
                    for variant in variants {
                        target -= max(variant.weight ?? 1, 0)
                        if target < 0 { name = variant.sound; break }
                    }
                }
                guard let name, let kind = EffectRecipe.cueKinds[name] else { continue }
                let time = max(0, line.resolve(event.t) + timeDraw)
                let pitch = event.pitch.map { $0.low + ($0.high - $0.low) * pitchDraw } ?? 1
                let level = min(max((event.gain ?? 0.8) * (1 + gainDraw) * intensity.loudness, 0), 1)
                var cue = EffectScript.Cue(time: time, kind: kind, intensity: level, pan: pan(width * (event.x ?? 0.5)),
                                           variation: variation, pitch: max(0.25, min(4, pitch)))
                if event.envelope != nil || event.loop != nil {
                    cue.shape = .init(attack: event.envelope?.attack ?? 0, release: event.envelope?.release ?? 0,
                                      loopUntil: event.loop.map { line.resolve($0.until) }, crossfade: event.loop?.crossfade ?? 0.02)
                }
                script.cues.append(cue)
            }
        }
        var touch = stream(.haptic)
        let budget = EffectRecipe.hapticComfortBudget
        var energy = 0.0
        // Required events first, then optional ones while the comfort budget lasts.
        let events = (recipe.haptic?.tracks ?? []).flatMap(\.events)
        for event in events.filter({ $0.optional != true }) + events.filter({ $0.optional == true }) {
            let draw = unit(&touch), timeDraw = jitter(event.timingJitter, &touch)
            let time = max(0, line.resolve(event.t) + timeDraw)
            let level = event.intensity.map { $0.low + ($0.high - $0.low) * draw }
            let continuous = ["swell", "pulse", "rumble", "ramp"].contains(event.kind)
            let cost = continuous ? (level ?? 0.6) * (event.duration ?? 0.3) : 0
            if event.optional == true, energy + cost > budget { continue }
            energy += cost
            switch event.kind {
            case "impact":
                let preset = EffectRecipe.impactStyles[event.style ?? "medium"] ?? EffectRecipe.mediumImpact
                haptic(preset.kind, at: time, intensity: level ?? preset.intensity, sharpness: event.sharpness ?? preset.sharpness,
                       duration: event.duration ?? preset.duration)
            case "rumble":
                haptic(.pulse, at: time, intensity: level ?? 0.5, sharpness: event.sharpness ?? 0.1, duration: event.duration ?? 0.4)
            case "ramp":
                haptic(.swell, at: time, intensity: level ?? 0.6, sharpness: event.sharpness ?? 0.25, duration: event.duration ?? 0.6)
            case "pattern":
                let count = min(max(event.count ?? 4, 1), 8), every = max(event.every ?? 0.12, EffectHapticTiming.fastSpacing)
                for k in 0..<count {
                    // Repeats taper so a rhythm reads as one gesture, not as nagging.
                    haptic(.tap, at: time + Double(k) * every, intensity: (level ?? 0.5) * pow(0.85, Double(k)),
                           sharpness: event.sharpness ?? 0.6)
                }
            default:
                guard let kind = EffectRecipe.hapticKinds[event.kind] else { continue }
                haptic(kind, at: time, intensity: level ?? 0.6, sharpness: event.sharpness ?? 0.5, duration: event.duration ?? 0.08)
            }
        }
        script.interactions = (recipe.interaction ?? []).compactMap(EffectInteraction.init)
        script.posterTime = recipe.quality?.poster.map(line.resolve)
        script.defaults = ExperienceDefaults(soundGain: recipe.audio?.gain ?? 1, hapticGain: recipe.haptic?.gain ?? 1)
    }
}

/// Haptic spacing shared by the recipe interpreter and the Core Haptics engine (which only exists on iOS).
enum EffectHapticTiming {
    static let fastSpacing = 0.045
}
