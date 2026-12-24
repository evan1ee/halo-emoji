import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary

/// What the orchestrator needs from a sound engine ([MULTI_ENGINE_ARCHITECTURE](docs/architecture/MULTI_ENGINE_ARCHITECTURE.md)):
/// a show's sound, prepared before the clock starts and played against it. `EffectAudioEngine` is the iOS one.
@MainActor
package protocol ExperienceSoundOutput: AnyObject {
    /// Called once if the system takes the sound away; the show plays on without it.
    var onStopped: (() -> Void)? { get set }
    func play(atHost host: Double)
    func play()
    func pause()
    func resume()
    func stop()
    func setGain(_ gain: Double)
    /// An interaction's sound, on its own voice.
    func playLive(_ cue: EffectScript.Cue) async
}

/// What the orchestrator needs from a touch engine. `EffectHapticsEngine` is the iOS one.
@MainActor
package protocol ExperienceTouchOutput: AnyObject {
    var onStopped: (() -> Void)? { get set }
    func play(atHost host: Double)
    func play()
    func pause()
    func resume()
    func stop()
    func playLive(intensity: Double, sharpness: Double)
}

#if os(iOS)
extension EffectAudioEngine: ExperienceSoundOutput {}
#endif
#if canImport(CoreHaptics) && os(iOS)
extension EffectHapticsEngine: ExperienceTouchOutput {}
#endif

/// The sound and touch of one show: whichever engines `Engines` makes, behind one lifecycle (prepare → play ⇄ pause →
/// finish), so the session and the cue player never deal with platforms. Either engine may be absent (the reader's
/// choice, the system, no hardware, a platform without it) or go away mid-show (the system took it), and the other plays on.
@MainActor
package final class ExperienceOutputs {
    /// How engines are made for a script: sound at a gain, touch at a scale. Nil means none (declined or unavailable).
    package struct Engines {
        package var sound: @MainActor (EffectScript, Double) async -> (any ExperienceSoundOutput)?
        package var touch: @MainActor (EffectScript, Double) -> (any ExperienceTouchOutput)?

        package init(sound: @escaping @MainActor (EffectScript, Double) async -> (any ExperienceSoundOutput)?,
                     touch: @escaping @MainActor (EffectScript, Double) -> (any ExperienceTouchOutput)?) {
            self.sound = sound
            self.touch = touch
        }

        /// No sound or touch: picture only.
        package static let none = Engines(sound: { _, _ in nil }, touch: { _, _ in nil })

        /// The platform's engines: `EffectAudioEngine` and `EffectHapticsEngine` on iOS, none elsewhere.
        package static var system: Engines { system(evened: true) }

        /// The same for an app's own cues, which stay as loud as it asks.
        package static var cues: Engines { system(evened: false) }

        private static func system(evened: Bool) -> Engines {
            var engines = Engines.none
            #if os(iOS)
            engines.sound = { script, gain in await EffectAudioEngine(script: script, gain: gain, evened: evened) }
            #endif
            #if canImport(CoreHaptics) && os(iOS)
            engines.touch = { script, scale in EffectHapticsEngine(script: script, scale: scale) }
            #endif
            return engines
        }
    }

    private let engines: Engines
    private var ringOut = 0.6
    package private(set) var sound: (any ExperienceSoundOutput)?
    package private(set) var touch: (any ExperienceTouchOutput)?

    package init(engines: Engines = .system) {
        self.engines = engines
    }

    /// Prepares the engines `script` needs: sound at `gain` when non-nil, touch at `hapticScale` when non-nil. Returns
    /// false, with nothing left running, when the calling task was cancelled meanwhile.
    package func prepare(_ script: EffectScript, gain: Double?, hapticScale: Double?) async -> Bool {
        stop()
        let sound = if let gain { await engines.sound(script, gain) } else { (any ExperienceSoundOutput)?.none }
        let touch = hapticScale.flatMap { engines.touch(script, $0) }
        guard !Task.isCancelled else {
            sound?.stop()
            touch?.stop()
            return false
        }
        self.sound = sound
        self.touch = touch
        ringOut = EffectSynth.Room(script.acousticSpace).ringOut + 0.15
        sound?.onStopped = { [weak self] in self?.sound = nil }
        touch?.onStopped = { [weak self] in self?.touch = nil }
        return true
    }

    /// Starts both at host time `host` (`ExperienceClock.now()`'s timebase), or now.
    package func play(atHost host: Double? = nil) {
        if let host {
            sound?.play(atHost: host)
            touch?.play(atHost: host)
        } else {
            sound?.play()
            touch?.play()
        }
    }

    package func pause() {
        sound?.pause()
        touch?.pause()
    }

    package func resume() {
        sound?.resume()
        touch?.resume()
    }

    /// Stops both at once.
    package func stop() {
        sound?.stop()
        sound = nil
        touch?.stop()
        touch = nil
    }

    /// The show ended. Touch stops now; sound stops now if `cancelled`, else once its room has rung out,
    /// which the picture does not wait for.
    package func finish(cancelled: Bool) {
        let ringOut = ringOut
        touch?.stop()
        touch = nil
        guard let sound else { return }
        self.sound = nil
        if cancelled {
            sound.stop()
        } else {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(ringOut))
                sound.stop()
            }
        }
    }

    /// Mid-show preference change: sound stops when `gain` is nil, else follows it; touch stops when `keepTouch` is false.
    package func update(gain: Double?, keepTouch: Bool) {
        if let gain {
            sound?.setGain(gain)
        } else {
            sound?.stop()
            sound = nil
        }
        if !keepTouch {
            touch?.stop()
            touch = nil
        }
    }

    /// An interaction's response: its sound cue and tap, on the live voices.
    package func respond(cue: EffectScript.Cue?, tap: (intensity: Double, sharpness: Double)?) {
        if let cue, let sound { Task { await sound.playLive(cue) } }
        if let tap { touch?.playLive(intensity: tap.intensity, sharpness: tap.sharpness) }
    }
}
