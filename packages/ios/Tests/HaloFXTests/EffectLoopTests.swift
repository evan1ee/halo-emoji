import CoreGraphics
import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXDraw
import HaloFXTestSupport
import Testing

/// Registry 32 (ADR-0051): a part of the show that plays more than once.
@Suite("Looping")
struct EffectLoopTests {
    private static let size = CGSize(width: 390, height: 844)

    /// Confetti that falls through the seam, a chime in the part, a bang after it.
    private func script(_ loop: String? = #"{"from": 1, "to": 2, "times": 5}"#, more: String = "") throws -> EffectScript {
        let stage = loop.map { #""stage": {"loop": \#($0)},"# } ?? ""
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.loop", "meta": { "name": "Loop", "origin": "ai" }, \(stage) \(more)
          "characters": [ { "id": "hero", "emoji": "🥳", "at": [0.5, 0.6], "start": 0, "duration": 3 } ],
          "visual": { "layers": [ { "shape": "confetti", "layer": "front", "count": 80, "colors": ["#ffd84a"], "emitter": { "type": "area", "x": [0, 1], "y": [-0.02, 0] },
            "velocity": { "x": [-30, 30], "y": [220, 340] }, "timing": { "delay": [0.2, 2.4], "life": [1.2, 2] }, "size": [8, 14] } ] },
          "audio": { "cues": [ { "t": 0.2, "sound": "pop", "intensity": 0.8 }, { "t": 1.5, "sound": "chime", "intensity": 0.8 }, { "t": 2.5, "sound": "clap", "intensity": 0.8 } ] },
          "haptics": { "beats": [ { "t": 1.5, "kind": "impact", "intensity": 0.8 } ] } }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage5 = EffectStage(seed: 9, size: Self.size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage5)
        return EffectScript(composed: stage5.script, effect: "ai.loop", seed: 9, size: Self.size)
    }

    private func pieces(_ playback: EffectPlayback, at play: Double) -> [ShapeInstance] {
        let (script, time) = playback.frame(at: play)
        return FrameList(script, at: time, size: Self.size, viewport: SIMD2(390, 844), scale: 1).front
    }

    @Test("a show plays longer than a plan, and its sounds and touches with it")
    func longer() throws {
        let once = try script(nil), show = try script()
        #expect(show.duration <= EffectLimits.maximumDuration && show.playLength > EffectLimits.maximumDuration)
        #expect(abs(show.playLength - once.duration - 4) < 1e-9)
        #expect(show.played.cues.map(\.time) == [0.2, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5])
        #expect(show.played.haptics.map(\.time) == [1.5, 2.5, 3.5, 4.5, 5.5])
        #expect(show.played.played.cues.count == 7, "written out once")
        #expect(EffectSynth.show(show).channels.left.count > EffectSynth.show(once).channels.left.count + Int(3.9 * EffectSynth.sampleRate))
        #expect(EffectPlayback(once).length == once.duration && EffectPlayback(once).frame(at: 1.3).time == 1.3)
    }

    @Test("nothing pops at the seam: every piece in the air goes on falling")
    func seam() throws {
        let playback = EffectPlayback(try script())
        for seam in [2.0, 3, 4, 5, 6] {
            let before = pieces(playback, at: seam - 0.0005), after = pieces(playback, at: seam + 0.0005)
            #expect(before.count > 10)
            // One may be born or die in that millisecond.
            let kept = before.filter { a in after.contains { b in
                let moved = abs(a.from.x - b.from.x) + abs(a.from.y - b.from.y), tint = a.inner - b.inner
                return moved < 1.5 && (tint * tint).sum() < 1e-4
            } }
            #expect(kept.count >= before.count - 1 && abs(after.count - before.count) <= 1, "\(seam): \(before.count) to \(after.count), \(kept.count) kept")
        }
        #expect(pieces(playback, at: playback.length).isEmpty, "all of it ends")
    }

    @Test("a held sound goes on through the repeats, and one inside the part gives way to its own repeat")
    func held() throws {
        var plan = try script()
        plan.cues = Array(plan.cues.prefix(2))
        plan.cues[0].time = 0.5
        plan.cues[1].time = 1.2
        plan.cues[0].shape = .init(loopUntil: 2.6)
        plan.cues[1].shape = .init(loopUntil: 2.6)
        let ends = plan.played.cues.map { ($0.shape?.loopUntil ?? 0) }
        #expect(zip(ends, [6.6, 2, 3, 4, 5, 6.6]).allSatisfy { abs($0 - $1) < 1e-9 }, "\(ends)")
    }

    @Test("too short a part, too long a show, and a loop with a time remap are refused")
    func refused() throws {
        #expect(throws: (any Error).self) { try script(#"{"from": 1, "to": 1.2, "times": 3}"#) }
        #expect(throws: (any Error).self) { try script(#"{"from": 0, "to": 3, "times": 5}"#) }
        #expect(throws: (any Error).self) { try script(#"{"from": 1, "to": 2, "times": 3}"#, more: #""timeline": {"remap": [[0, 0], [2, 1]]},"#) }
    }
}
