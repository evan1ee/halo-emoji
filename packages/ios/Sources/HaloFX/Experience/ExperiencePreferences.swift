import Foundation

/// The reader's global choices for every experience ([Experience Preferences Specification](docs/effects/experience/HALO_EXPERIENCE_PREFERENCES_SPECIFICATION.md)).
/// The app persists them (`PreferencesSnapshot`); the engine only reads them. Each modality is independent: turning one off
/// never turns another off.
public struct EffectSensoryPreferences: Sendable, Equatable {
    /// How much of the picture plays: the share of small particles kept (timing, sound and identity never change).
    public enum VisualLevel: String, Sendable, CaseIterable { case subtle, balanced, full }

    public var sound: Bool
    public var haptics: Bool
    /// Reduce effect motion in Halo even when the system setting is off.
    public var reduceMotion: Bool
    /// 0…1, on top of the system volume.
    public var volume: Double
    /// 0…1.
    public var hapticIntensity: Double
    public var visual: VisualLevel
    /// Prefer the efficient tier even where the device could do more (battery, heat, taste).
    public var efficientQuality: Bool

    public init(sound: Bool = true, haptics: Bool = true, reduceMotion: Bool = false, volume: Double = 1, hapticIntensity: Double = 1,
                visual: VisualLevel = .full, efficientQuality: Bool = false) {
        self.sound = sound
        self.haptics = haptics
        self.reduceMotion = reduceMotion
        self.volume = volume
        self.hapticIntensity = hapticIntensity
        self.visual = visual
        self.efficientQuality = efficientQuality
    }
}

/// What the system allows right now. Gathered by the host; the engine never reads global state in resolution, so the
/// rules are testable.
struct ExperienceSystemState: Sendable, Equatable {
    var reduceMotion = false
    /// Another app (or Halo's own call, video or recording) owns audio: effects stay silent.
    var otherAudioPlaying = false
    var hapticsSupported = true
    var lowPower = false
    /// `ProcessInfo.ThermalState` as 0…3.
    var thermal = 0
    var gpuFamily = 7
}

/// What one experience (its host, or its sender's choice) allows. It can only lower or turn off, never raise or turn on.
struct ExperienceRestrictions: Sendable, Equatable {
    var sound = true
    var haptics = true
    var soundLevel = 1.0
    var hapticLevel = 1.0
    var visualLevel = 1.0
}

/// The recipe's own defaults (its authored mix), applied last.
struct ExperienceDefaults: Sendable, Equatable {
    var soundGain = 1.0
    var hapticGain = 1.0
}

/// What actually plays. A nil modality is not prepared at all: no audio render, no haptic engine.
struct ResolvedModalities: Sendable, Equatable {
    enum Visual: Sendable, Equatable {
        /// Full motion at `tier`, keeping `density` of the small particles.
        case full(tier: EffectTier, density: Double)
        /// Reduce Motion: a still of the experience's identity moment, dissolved in and out; no flashes or shakes.
        case reduced
    }

    struct Audio: Sendable, Equatable { var gain: Double }
    struct Haptics: Sendable, Equatable { var scale: Double }

    /// nil: nothing plays at all (critical heat).
    var visual: Visual?
    var audio: Audio?
    var haptics: Haptics?

    static let none = Self(visual: nil, audio: nil, haptics: nil)
}

enum ExperiencePreferenceResolver {
    /// Priority: 1. system restrictions and accessibility, 2. the reader's global preferences, 3. the experience's restrictions,
    /// 4. recipe defaults. A lower level can lower or turn off what a higher level allows; it can never turn back on what a
    /// higher level turned off.
    static func resolve(_ preferences: EffectSensoryPreferences, system: ExperienceSystemState,
                        restrictions: ExperienceRestrictions = .init(), defaults: ExperienceDefaults = .init()) -> ResolvedModalities {
        // 1. System. Critical heat plays nothing; serious heat drops the Taptic Engine (it adds heat).
        guard system.thermal < 3 else { return .none }
        let reduced = system.reduceMotion || preferences.reduceMotion
        var audioAllowed = !system.otherAudioPlaying
        var hapticsAllowed = system.hapticsSupported && system.thermal < 2
        var hapticCeiling = system.lowPower ? 0.7 : 1.0
        var density = system.lowPower ? 0.55 : 1.0

        // 2. The reader.
        audioAllowed = audioAllowed && preferences.sound
        hapticsAllowed = hapticsAllowed && preferences.haptics
        var gain = clamp(preferences.volume)
        hapticCeiling *= clamp(preferences.hapticIntensity)
        let visualShare: Double = switch preferences.visual {
        case .subtle: 0.45
        case .balanced: 0.75
        case .full: 1
        }
        density *= visualShare

        // 3. The experience.
        audioAllowed = audioAllowed && restrictions.sound
        hapticsAllowed = hapticsAllowed && restrictions.haptics
        gain *= clamp(restrictions.soundLevel)
        hapticCeiling *= clamp(restrictions.hapticLevel)
        density *= clamp(restrictions.visualLevel)

        // 4. The recipe's mix.
        gain *= clamp(defaults.soundGain)
        hapticCeiling *= clamp(defaults.hapticGain)

        let visual: ResolvedModalities.Visual
        if reduced {
            visual = .reduced
        } else {
            var facts = EffectDeviceFacts(gpuFamily: system.gpuFamily, thermal: system.thermal, lowPower: system.lowPower)
            if preferences.efficientQuality { facts.lowPower = true }  // the efficient tier, without Low Power's thinning
            visual = .full(tier: EffectQuality.tier(for: facts) ?? .mobile, density: max(0.1, density))
        }
        return ResolvedModalities(visual: visual,
                                  audio: audioAllowed && gain > 0.001 ? .init(gain: gain) : nil,
                                  haptics: hapticsAllowed && hapticCeiling > 0.001 ? .init(scale: hapticCeiling) : nil)
    }

    private static func clamp(_ value: Double) -> Double { value.isFinite ? min(max(value, 0), 1) : 0 }
}
