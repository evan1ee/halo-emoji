#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
package struct ExperienceSystemState: Sendable, Equatable {
    package var reduceMotion = false
    /// Another app (or Halo's own call, video or recording) owns audio: effects stay silent.
    package var otherAudioPlaying = false
    package var hapticsSupported = true
    package var lowPower = false
    /// `ProcessInfo.ThermalState` as 0…3.
    package var thermal = 0
    package var gpuFamily = 7

    /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
    package init(
        reduceMotion: Bool = false,
        otherAudioPlaying: Bool = false,
        hapticsSupported: Bool = true,
        lowPower: Bool = false,
        thermal: Int = 0,
        gpuFamily: Int = 7
    ) {
        self.reduceMotion = reduceMotion
        self.otherAudioPlaying = otherAudioPlaying
        self.hapticsSupported = hapticsSupported
        self.lowPower = lowPower
        self.thermal = thermal
        self.gpuFamily = gpuFamily
    }
}

/// What one experience (its host, or its sender's choice) allows. It can only lower or turn off, never raise or turn on.
package struct ExperienceRestrictions: Sendable, Equatable {
    package var sound = true
    package var haptics = true
    package var soundLevel = 1.0
    package var hapticLevel = 1.0
    package var visualLevel = 1.0
}

/// The recipe's own defaults (its authored mix), applied last.
package struct ExperienceDefaults: Sendable, Equatable {
    package var soundGain = 1.0
    package var hapticGain = 1.0
}

/// What actually plays. A nil modality is not prepared at all: no audio render, no haptic engine.
package struct ResolvedModalities: Sendable, Equatable {
    package enum Visual: Sendable, Equatable {
        /// Full motion at `tier`, keeping `density` of the small particles.
        case full(tier: EffectTier, density: Double)
        /// Reduce Motion: a still of the experience's identity moment, dissolved in and out; no flashes or shakes.
        case reduced
    }

    package struct Audio: Sendable, Equatable { package var gain: Double }
    package struct Haptics: Sendable, Equatable { package var scale: Double }

    /// nil: nothing plays at all (critical heat).
    package var visual: Visual?
    package var audio: Audio?
    package var haptics: Haptics?

    package static let none = Self(visual: nil, audio: nil, haptics: nil)
}

package enum ExperiencePreferenceResolver {
    /// Priority: 1. system restrictions and accessibility, 2. the reader's global preferences, 3. the experience's restrictions,
    /// 4. recipe defaults. A lower level can lower or turn off what a higher level allows; it can never turn back on what a
    /// higher level turned off.
    package static func resolve(_ preferences: EffectSensoryPreferences, system: ExperienceSystemState,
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
