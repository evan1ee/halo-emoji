import CoreGraphics
import Testing
@testable import HaloDesignSystem

/// Celebration effects (D157): one seed gives one show everywhere; different seeds give different shows; the show stays
/// within its time and particle budget; sound and haptics come from the same cues as the picture.
@Suite("Effect script (D157)")
struct EffectScriptTests {
    static let phone = CGSize(width: 390, height: 844)
    static let styles: [EffectPlayer.Style] = [.fireworks, .firecrackers, .celebration, .heart]

    func fingerprint(_ script: EffectScript) -> [Double] {
        (script.back + script.light + script.front).flatMap { [$0.origin.x, $0.origin.y, $0.velocity.dx, $0.velocity.dy, $0.delay, $0.life] }
            + script.cues.flatMap { [$0.time, $0.intensity, $0.pan] }
    }

    @Test("the same seed builds the same show; another seed builds another", arguments: styles)
    func deterministic(style: EffectPlayer.Style) {
        let one = EffectScript(style: style, seed: 7, size: Self.phone)
        let again = EffectScript(style: style, seed: 7, size: Self.phone)
        let other = EffectScript(style: style, seed: 8, size: Self.phone)
        #expect(fingerprint(one) == fingerprint(again))
        #expect(one.cues == again.cues)
        #expect(fingerprint(one) != fingerprint(other))
    }

    @Test("a bigger screen gets the same show, scaled: same timing and sound", arguments: styles)
    func scaled(style: EffectPlayer.Style) {
        let phone = EffectScript(style: style, seed: 99, size: Self.phone)
        let pad = EffectScript(style: style, seed: 99, size: CGSize(width: 1024, height: 1366))
        #expect(phone.cues.map(\.time) == pad.cues.map(\.time))
        #expect(phone.cues.map(\.kind) == pad.cues.map(\.kind))
        #expect(phone.particleCount == pad.particleCount)
        #expect(phone.duration == pad.duration)
    }

    @Test("every show fits the time and particle budget, has sound cues, and Low Power Mode thins it", arguments: styles)
    func budget(style: EffectPlayer.Style) {
        for seed in UInt64(0)..<40 {
            let script = EffectScript(style: style, seed: seed, size: Self.phone)
            #expect(script.duration > 1 && script.duration <= EffectPlayer.maximumDuration)
            #expect(script.particleCount > 50 && script.particleCount < 1_200)
            #expect(!script.cues.isEmpty)
            #expect(script.cues.allSatisfy { $0.time >= 0 && $0.time < script.duration && (-1...1).contains($0.pan) })
            let thin = EffectScript(style: style, seed: seed, size: Self.phone, density: 0.55)
            #expect(thin.particleCount < script.particleCount)
            #expect(thin.cues.map(\.time) == script.cues.map(\.time), "the sound keeps its timing")
        }
    }

    @Test("seeds give varied fireworks: the shell count and the number of whistles change")
    func variety() {
        let shows = (UInt64(0)..<30).map { EffectScript(style: .fireworks, seed: $0, size: Self.phone) }
        #expect(Set(shows.map { $0.cues.filter { $0.kind == .boom }.count }).count > 1)
        #expect(Set(shows.map { $0.cues.filter { $0.kind == .whistle }.count }).count > 1)
    }

    #if os(iOS)
    @Test("the synthesised sound is audible, never clips, and is silent before the first cue", arguments: styles)
    func sound(style: EffectPlayer.Style) {
        let script = EffectScript(style: style, seed: 3, size: Self.phone)
        let channels = EffectSound.render(script.cues, duration: script.duration)
        #expect(channels.left.count == channels.right.count)
        let peak = max(channels.left.map(abs).max() ?? 0, channels.right.map(abs).max() ?? 0)
        #expect(peak > 0.05 && peak <= 0.8)
        let first = Int((script.cues.first?.time ?? 0) * EffectSound.sampleRate)
        #expect(channels.left.prefix(first).allSatisfy { $0 == 0 })
    }

    @Test("haptics: taps on booms, pops, cannons and beats only; spaced and capped", arguments: styles)
    func haptics(style: EffectPlayer.Style) {
        let script = EffectScript(style: style, seed: 5, size: Self.phone)
        let taps = EffectHaptics.events(script.cues).filter { $0.type == .hapticTransient }
        #expect(!taps.isEmpty && taps.count <= EffectHaptics.limit)
        for (earlier, later) in zip(taps, taps.dropFirst()) { #expect(later.relativeTime - earlier.relativeTime >= 0.06) }
    }
    #endif
}
