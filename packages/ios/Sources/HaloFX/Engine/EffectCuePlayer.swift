import Foundation

/// One sound (and its buzz) at a moment, named with the recipe vocabulary (`pop`, `fanfare`, `boing`, … — the cue kinds of
/// `EffectScript.Cue.Kind`). For app chrome that wants the engine's synthesiser and haptics without a visual show, such as
/// Halo's Lucky Wheel; effects themselves keep their cues in their recipe or choreography.
public struct EffectCue: Sendable, Equatable {
    public var time: Double
    public var sound: String
    /// 0…1.
    public var intensity: Double
    /// −1 (left) … 1 (right).
    public var pan: Double
    /// Picks one of the voice's variations; the same value sounds the same.
    public var variation: UInt64

    public init(time: Double, sound: String, intensity: Double, pan: Double = 0, variation: UInt64 = 0) {
        self.time = time
        self.sound = sound
        self.intensity = intensity
        self.pan = pan
        self.variation = variation
    }
}

extension EffectCue {
    /// The script that plays `cues` over `duration` seconds. A name that is not a cue kind is skipped, as in a recipe.
    static func script(_ cues: [EffectCue], duration: Double) -> EffectScript {
        var script = EffectScript()
        script.cues = cues.compactMap { cue in
            EffectRecipe.cueKinds[cue.sound].map {
                EffectScript.Cue(time: cue.time, kind: $0, intensity: min(max(cue.intensity, 0), 1), pan: min(max(cue.pan, -1), 1),
                                 variation: cue.variation)
            }
        }
        script.duration = max(duration, script.cues.map(\.time).max() ?? 0)
        return script
    }
}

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
