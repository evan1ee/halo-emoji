import Foundation
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXLibrary
import Testing

/// ADR-0049: rooms with a dense tail, and shows brought near one level.
@Suite("Rooms and loudness")
struct EffectRoomTests {
    typealias Space = EffectScript.AcousticSpace
    static let rate = EffectSynth.sampleRate

    /// What a room makes of one click in both ears, without the click.
    static func answer(_ space: Space, seconds: Double = 4) -> EffectSynth.Channels {
        var click = [Float](repeating: 0, count: Int(seconds * rate))
        click[0] = 1
        var out = EffectSynth.placed(.init(left: click, right: click), in: .init(space))
        (out.left[0], out.right[0]) = (0, 0)
        return out
    }

    static func power(_ samples: ArraySlice<Float>) -> Double { samples.reduce(0.0) { $0 + Double($1) * Double($1) } }

    /// Seconds to fall 60 dB, from how fast the rest of the energy goes between 5 and 25 dB down.
    static func decay(_ samples: [Float]) -> Double {
        var rest = [Double](repeating: 0, count: samples.count + 1)
        for i in samples.indices.reversed() { rest[i] = rest[i + 1] + Double(samples[i]) * Double(samples[i]) }
        func time(_ down: Double) -> Double { Double(rest.firstIndex { 10 * log10(max($0, 1e-30) / rest[0]) <= -down } ?? 0) / rate }
        return (time(25) - time(5)) * 3
    }

    @Test("every room dies away in its own time, the larger the longer")
    func decays() {
        let times = [Space.intimate, .studio, .outdoor, .cathedral].map { Self.decay(Self.answer($0).left) }
        #expect(times == times.sorted(), "\(times)")
        #expect(times[0] < 0.4 && times[3] > 1.6 && times[3] < 3, "\(times)")
    }

    @Test("the tail is dense, not a row of echoes: soon its samples spread like noise", arguments: Space.allCases)
    func dense(space: Space) {
        let room = EffectSynth.Room(space), answer = Self.answer(space).left
        // A quarter into the tail. Noise has a third of its samples outside one deviation; a few echoes leave nearly none.
        let from = Int((0.1 + room.decay * 0.25) * Self.rate), part = answer[from..<from + Int(0.05 * Self.rate)]
        let deviation = Float((Self.power(part) / Double(part.count)).squareRoot())
        let outside = Double(part.count { abs($0) > deviation }) / Double(part.count)
        #expect(outside > 0.24 && outside < 0.4, "\(space): \(outside)")
    }

    @Test("the tail is around the listener: the ears hear different ones, equally loud", arguments: Space.allCases)
    func wide(space: Space) {
        let answer = Self.answer(space), from = Int(0.25 * Self.rate), to = from + Int(0.3 * Self.rate)
        let l = answer.left[from..<to], r = answer.right[from..<to]
        let both = zip(l, r).reduce(0.0) { $0 + Double($1.0) * Double($1.1) }
        #expect(abs(both) / (Self.power(l) * Self.power(r)).squareRoot() < 0.4)
        #expect(abs(10 * log10(Self.power(l) / Self.power(r))) < 3)
    }

    @Test("a sound ends in silence, not in a cut, and the same show is the same samples")
    func ends() throws {
        let script = EffectScript(effect: "royal_crown", seed: 42, size: EffectSynthTests.phone, in: .haloEmoji)
        let sound = EffectSynth.show(script).channels
        #expect(sound.left.count == Int((script.duration + 1.8) * Self.rate))
        #expect(sound.left.suffix(200).allSatisfy { abs($0) < 0.001 })
        #expect(EffectSynth.show(script).channels.left == sound.left)
    }

    @Test("loudness is what the standard says: a full tone of 997 Hz in one ear is -3.01")
    func standard() throws {
        let tone = (0..<Int(3 * Self.rate)).map { Float(sin(2 * .pi * 997 * Double($0) / Self.rate)) }, none = [Float](repeating: 0, count: tone.count)
        #expect(abs(try #require(EffectSynth.loudness(.init(left: tone, right: none))) + 3.01) < 0.05)
        #expect(abs(try #require(EffectSynth.loudness(.init(left: tone, right: tone)))) < 0.05)
        // Silence around it is left out, but for the blocks it shares with the tone's end.
        let long: [Float] = tone + none + none, silent: [Float] = none + none + none
        let gated = try #require(EffectSynth.loudness(.init(left: long, right: silent)))
        #expect(abs(gated + 3.01) < 0.3)
        #expect(EffectSynth.loudness(.init(left: none, right: none)) == nil)
    }

    @Test("a loud mix is turned down before its peak, never cut, and quiet parts stay as they are")
    func limits() {
        var mix = [Float](repeating: 0.1, count: 20_000)
        for i in 10_000..<10_040 { mix[i] = 3 }
        let out = EffectSynth.limited(.init(left: mix, right: mix), gain: 2).left
        #expect(out.allSatisfy { abs($0) <= 1.0001 })
        #expect(abs(out[5000] - 0.2) < 1e-6 && out[9990] < 0.2)
        #expect(zip(out[9_800..<9_999], out[9_801..<10_000]).allSatisfy { abs($1 - $0) < 0.01 }, "it glides down")
    }

    @Test("every show of the catalogue sounds about as loud as the others")
    func even() async throws {
        let levels = await withTaskGroup(of: Double?.self) { group in
            for id in HaloEmojiCatalogueBook.orderedIDs {
                group.addTask { EffectSynth.loudness(EffectSynth.show(EffectScript(effect: id, seed: 42, size: EffectSynthTests.phone, in: .haloEmoji)).channels) }
            }
            return await group.reduce(into: [Double]()) { if let level = $1 { $0.append(level) } }
        }
        let least = try #require(levels.min()), most = try #require(levels.max())
        #expect(levels.count == HaloEmojiCatalogueBook.orderedIDs.count)
        #expect(most - least < 6 && most < -16 && least > -24, "\(least) to \(most) LUFS")
    }
}
