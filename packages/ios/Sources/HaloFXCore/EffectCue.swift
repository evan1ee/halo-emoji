#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
    package static func script(_ cues: [EffectCue], duration: Double) -> EffectScript {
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
