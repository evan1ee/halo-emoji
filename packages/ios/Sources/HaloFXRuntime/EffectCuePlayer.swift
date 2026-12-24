import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual

/// Plays a list of `EffectCue`s through the engine's audio and haptics, which stay polite as in every effect: sound follows
/// the Ring/Silent switch and yields to other audio, haptics need haptic hardware. The caller passes the reader's sound and
/// haptics choices; this never decides them. Does nothing on platforms without the engines.
@MainActor
public final class EffectCuePlayer {
    private let outputs = ExperienceOutputs(engines: .cues)

    public init() {}

    /// Stops whatever is playing, then plays `cues`; `duration` is how long the last sound may ring.
    public func play(_ cues: [EffectCue], duration: Double, sound: Bool, haptics: Bool) async {
        let script = EffectCue.script(cues, duration: duration)
        guard await outputs.prepare(script, gain: sound ? 1 : nil, hapticScale: haptics ? 1 : nil) else { return }
        outputs.play()
    }

    public func stop() {
        outputs.stop()
    }
}
