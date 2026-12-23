#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

/// Sounds that change while they last (`audio.motion`, `audio.ducking`, ADR-0037). Like the voices, pure arithmetic: the same
/// cue gives the same samples. Cues without changes never come here.
extension EffectSynth {
    /// Samples between two readings of a curve (1.5 ms); gains are straight lines in between, so nothing clicks.
    static let controlSpan = 64

    /// `cue` mixed into the two channels with its loudness, place, pitch and brightness following their curves.
    nonisolated static func mix(_ voice: [Float], of cue: EffectScript.Cue, _ changes: EffectScript.Cue.Motion, left: inout [Float], right: inout [Float]) {
        var sound = voice
        if let shape = cue.shape {
            var repeated = shape
            (repeated.attack, repeated.release) = (0, 0)
            if let until = shape.loopUntil, let pitch = changes.pitch {
                // A raised pitch reads its source faster, so more of it has to be there.
                repeated.loopUntil = cue.time + read(pitch, from: cue.time, for: max(0, until - cue.time)) + 0.01
            }
            sound = shaped(sound, repeated, from: cue.time)
        }
        if let pitch = changes.pitch { sound = bent(sound, pitch, from: cue.time, until: cue.shape?.loopUntil) }
        if let cutoff = changes.cutoff { sound = filtered(sound, cutoff, from: cue.time) }
        if let shape = cue.shape { sound = shaped(sound, .init(attack: shape.attack, release: shape.release), from: cue.time) }

        func gains(_ t: Double) -> (Float, Float) {
            let level = max(0, changes.gain?.value(at: t) ?? 1) * (changes.duck?.gain(at: t) ?? 1)
            let pan = min(max(changes.pan?.value(at: t) ?? cue.pan, -1), 1), angle = (pan * 0.72 + 1) * .pi / 4
            return (Float(level * cos(angle)), Float(level * sin(angle)))
        }
        let start = Int(cue.time * sampleRate), count = min(sound.count, left.count - start)
        var from = gains(cue.time), index = 0
        while index < count {
            let next = min(index + controlSpan, count), to = gains(cue.time + Double(index + controlSpan) / sampleRate)
            for k in index..<next {
                let u = Float(k - index) / Float(controlSpan)
                left[start + k] += sound[k] * (from.0 + (to.0 - from.0) * u)
                right[start + k] += sound[k] * (from.1 + (to.1 - from.1) * u)
            }
            (from, index) = (to, next)
        }
    }

    private nonisolated static func rate(_ pitch: EffectCurve, _ t: Double) -> Double { min(max(pitch.value(at: t), 0.25), 4) }

    /// Seconds of source read in `seconds` of show.
    private nonisolated static func read(_ pitch: EffectCurve, from start: Double, for seconds: Double) -> Double {
        let span = Double(controlSpan) / sampleRate
        return (0..<Int((seconds / span).rounded(.up))).reduce(0) { $0 + rate(pitch, start + Double($1) * span) * span }
    }

    private nonisolated static func bent(_ source: [Float], _ pitch: EffectCurve, from start: Double, until: Double?) -> [Float] {
        let most = until.map { max(0, Int(($0 - start) * sampleRate)) } ?? source.count * 4
        var out: [Float] = []
        out.reserveCapacity(min(most, source.count * 2))
        var place = 0.0, speed = rate(pitch, start)
        while out.count < most {
            let next = rate(pitch, start + Double(out.count + controlSpan) / sampleRate)
            for k in 0..<controlSpan where out.count < most {
                let i = Int(place)
                guard i + 1 < source.count else { return out }
                let t = Float(place - Double(i)), a = source[max(0, i - 1)], b = source[i], c = source[i + 1], d = source[min(i + 2, source.count - 1)]
                out.append(b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))))
                place += speed + (next - speed) * Double(k) / Double(controlSpan)
            }
            speed = next
        }
        return out
    }

    private nonisolated static func filtered(_ source: [Float], _ cutoff: EffectCurve, from start: Double) -> [Float] {
        var out = source, filter = Biquad()
        for index in out.indices {
            if index % controlSpan == 0 { filter.setLowPass(cutoff: cutoff.value(at: start + Double(index) / sampleRate)) }
            out[index] = filter.process(out[index])
        }
        return out
    }
}
