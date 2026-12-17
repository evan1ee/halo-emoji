import Foundation
@testable import HaloFXArchive
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXLibrary
import Testing

/// The sound synthesiser (`EffectSynth`) on every platform, Linux included: it is arithmetic, so no device is needed.
@Suite("Sound synthesis")
struct EffectSynthTests {
    static let phone = CGSize(width: 390, height: 844)
    static let effects = EffectLibrary.complete.ids

    @Test("the synthesised sound is audible, never clips, uses its acoustic space, and is silent before the first cue",
          arguments: effects)
    func sound(effect: String) {
        let script = EffectScript(effect: effect, seed: 3, size: Self.phone)
        let channels = EffectSynth.render(script.cues, duration: script.duration, space: script.acousticSpace)
        #expect(channels.left.count == channels.right.count)
        let peak = max(channels.left.map(abs).max() ?? 0, channels.right.map(abs).max() ?? 0)
        #expect(peak > 0.02 && peak <= 0.8, "\(effect) peak \(peak)")
        let first = Int((script.cues.first?.time ?? 0) * EffectSynth.sampleRate)
        #expect(channels.left.prefix(first).allSatisfy { $0 == 0 })
    }

    @Test("every one of the 52 cue kinds has an audible voice that responds to pitch",
          arguments: EffectScript.Cue.Kind.allCases)
    func voices(kind: EffectScript.Cue.Kind) {
        let low = EffectSynth.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: 5, pitch: 0.7)], duration: 1)
        let high = EffectSynth.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: 5, pitch: 1.5)], duration: 1)
        let lowPeak = low.left.map(abs).max() ?? 0
        let highPeak = high.left.map(abs).max() ?? 0
        #expect(lowPeak > 0.01 && lowPeak <= 0.8, "\(kind) low pitch peak \(lowPeak)")
        #expect(highPeak > 0.01 && highPeak <= 0.8, "\(kind) high pitch peak \(highPeak)")
        let diff = zip(low.left, high.left).reduce(Float(0)) { max($0, abs($1.0 - $1.1)) }
        #expect(diff > 0.005, "\(kind) must respond to pitch")
    }

    /// The level going into the master soft clip (`tanh(1.1x) · 0.8`), recovered from the rendered output.
    static func preClip(_ channels: EffectSynth.Channels) -> [Float] {
        zip(channels.left, channels.right).map { max(atanhf(min(0.999_999, abs($0.0) / 0.8)), atanhf(min(0.999_999, abs($0.1) / 0.8))) / 1.1 }
    }

    @Test("one voice at full intensity keeps headroom into the master soft clip, at any pitch and seed",
          arguments: EffectScript.Cue.Kind.allCases)
    func headroom(kind: EffectScript.Cue.Kind) {
        for pitch in [0.7, 1.0, 1.5] {
            for variation: UInt64 in [1, 5, 9] {
                let out = EffectSynth.render([.init(time: 0, kind: kind, intensity: 1, pan: 0, variation: variation, pitch: pitch)], duration: 3)
                let peak = Self.preClip(out).max() ?? 0
                #expect(peak <= 2.0, "\(kind) pitch \(pitch) seed \(variation) drives the master to \(peak)× full scale")
            }
        }
    }

    @Test("every Halo Emoji v1.0 show stays out of saturation (≤ 1% of samples past the soft clip's knee)",
          arguments: HaloEmojiCatalogueBook.orderedIDs)
    func catalogueHeadroom(effect: String) {
        let script = EffectScript(effect: effect, seed: 42, size: Self.phone, in: .haloEmoji)
        let out = EffectSynth.render(script.cues, duration: script.duration, space: script.acousticSpace)
        let levels = Self.preClip(out)
        let saturated = Double(levels.count { $0 > 1 }) / Double(max(levels.count, 1))
        #expect(saturated <= 0.01, "\(effect): \(saturated * 100)% of samples saturated")
    }

    @Test("a looped voice fills its span and an envelope starts and ends silent")
    func audioShape() {
        let voice = [Float](repeating: 1, count: 4410)  // 0.1 s
        let shape = EffectScript.Cue.Shape(attack: 0.05, release: 0.05, loopUntil: 1.0, crossfade: 0.01)
        let out = EffectSynth.shaped(voice, shape, from: 0.5)
        #expect(out.count == Int(0.5 * EffectSynth.sampleRate))
        #expect(out[0] == 0 && abs(out[out.count - 1]) < 0.01)
        let middle = out[out.count / 2]
        #expect(middle > 0.9 && middle < 1.1, "crossfaded repeats keep the level steady (\(middle))")
    }
}
