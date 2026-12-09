import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// `EffectCue` is the public way to play the engine's voices without a show (Halo's Lucky Wheel). Portable.
@Suite("Effect cues")
struct EffectCuePlayerTests {
    @Test("named cues become script cues in order, clamped, with the duration covering the last one")
    func script() {
        let script = EffectCue.script([
            EffectCue(time: 0.1, sound: "pop", intensity: 0.25, variation: 3),
            EffectCue(time: 2.0, sound: "fanfare", intensity: 1.4, pan: -2, variation: 7),
        ], duration: 1.5)
        #expect(script.cues.map(\.kind) == [.pop, .fanfare])
        #expect(script.cues[0].variation == 3)
        #expect(script.cues[1].intensity == 1)
        #expect(script.cues[1].pan == -1)
        #expect(script.duration == 2.0)
    }

    @Test("a name that is not a cue kind is skipped, as in a recipe")
    func unknown() {
        let script = EffectCue.script([EffectCue(time: 0, sound: "kazoo", intensity: 1), EffectCue(time: 0.2, sound: "boing", intensity: 0.5)],
                                      duration: 0.8)
        #expect(script.cues.map(\.kind) == [.boing])
        #expect(script.duration == 0.8)
    }

    @Test("every cue kind is reachable by its recipe name")
    func vocabulary() {
        for kind in EffectScript.Cue.Kind.allCases {
            #expect(EffectCue.script([EffectCue(time: 0, sound: "\(kind)", intensity: 1)], duration: 1).cues.first?.kind == kind)
        }
    }
}
