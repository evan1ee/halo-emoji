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
    #if os(iOS)
    private var audio: EffectAudioEngine?
    private var buzz: EffectHapticsEngine?
    #endif

    public init() {}

    /// Stops whatever is playing, then plays `cues`; `duration` is how long the last sound may ring.
    public func play(_ cues: [EffectCue], duration: Double, sound: Bool, haptics: Bool) async {
        #if os(iOS)
        stop()
        let script = EffectCue.script(cues, duration: duration)
        let audio = sound ? await EffectAudioEngine(script: script) : nil
        let buzz = haptics ? EffectHapticsEngine(script: script) : nil
        self.audio = audio
        self.buzz = buzz
        audio?.play()
        buzz?.play()
        #endif
    }

    public func stop() {
        #if os(iOS)
        audio?.stop(); audio = nil
        buzz?.stop(); buzz = nil
        #endif
    }
}
