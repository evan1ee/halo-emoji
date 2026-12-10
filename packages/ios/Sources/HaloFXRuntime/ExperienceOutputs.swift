import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary

/// The sound and touch of one show: the Audio and Haptics engines behind one lifecycle (prepare → play ⇄ pause → stop),
/// so the session and the cue player never deal with platforms. Both engines exist on iOS only; elsewhere every call does
/// nothing and a show is picture only. Either engine may be absent (the reader's choice, the system, no hardware) or go
/// away mid-show (the system took it), and the other plays on.
@MainActor
package final class ExperienceOutputs {
    #if os(iOS)
    private var audio: EffectAudioEngine?
    private var haptics: EffectHapticsEngine?
    #endif

    package init() {}

    /// Prepares the engines `script` needs: sound at `gain` when non-nil, haptics at `hapticScale` when non-nil. Returns
    /// false, with nothing left running, when the calling task was cancelled meanwhile.
    package func prepare(_ script: EffectScript, gain: Double?, hapticScale: Double?) async -> Bool {
        #if os(iOS)
        stop()
        let audio = if let gain { await EffectAudioEngine(script: script, gain: gain) } else { EffectAudioEngine?.none }
        let haptics = hapticScale.flatMap { EffectHapticsEngine(script: script, scale: $0) }
        guard !Task.isCancelled else {
            audio?.stop()
            haptics?.stop()
            return false
        }
        self.audio = audio
        self.haptics = haptics
        audio?.onStopped = { [weak self] in self?.audio = nil }
        haptics?.onStopped = { [weak self] in self?.haptics = nil }
        #endif
        return !Task.isCancelled
    }

    /// Starts both at host time `host` (`ExperienceClock.now()`'s timebase), or now.
    package func play(atHost host: Double? = nil) {
        #if os(iOS)
        if let host {
            audio?.play(atHost: host)
            haptics?.play(atHost: host)
        } else {
            audio?.play()
            haptics?.play()
        }
        #endif
    }

    package func pause() {
        #if os(iOS)
        audio?.pause()
        haptics?.pause()
        #endif
    }

    package func resume() {
        #if os(iOS)
        audio?.resume()
        haptics?.resume()
        #endif
    }

    /// Stops both at once.
    package func stop() {
        #if os(iOS)
        audio?.stop()
        audio = nil
        haptics?.stop()
        haptics = nil
        #endif
    }

    /// The show ended. Haptics stop now; sound stops now if `cancelled`, else after `ringOut` seconds so the last echo
    /// rings out after the picture ends.
    package func finish(cancelled: Bool, ringOut: Duration = .milliseconds(600)) {
        #if os(iOS)
        haptics?.stop()
        haptics = nil
        if let audio {
            self.audio = nil
            if cancelled {
                audio.stop()
            } else {
                Task { @MainActor in
                    try? await Task.sleep(for: ringOut)
                    audio.stop()
                }
            }
        }
        #endif
    }

    /// Mid-show preference change: sound stops when `gain` is nil, else follows it; haptics stop when `keepHaptics` is false.
    package func update(gain: Double?, keepHaptics: Bool) {
        #if os(iOS)
        if let gain {
            audio?.setGain(gain)
        } else {
            audio?.stop()
            audio = nil
        }
        if !keepHaptics {
            haptics?.stop()
            haptics = nil
        }
        #endif
    }

    /// An interaction's response: its sound cue and tap, on the live voices.
    package func respond(cue: EffectScript.Cue?, tap: (intensity: Double, sharpness: Double)?) {
        #if os(iOS)
        if let cue, let audio { Task { await audio.playLive(cue) } }
        if let tap { haptics?.playLive(intensity: tap.intensity, sharpness: tap.sharpness) }
        #endif
    }
}
