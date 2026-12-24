#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

/// The show's sound synthesis (ADR-0005): pure arithmetic from cues to stereo samples, deterministic per cue variation,
/// with no audio framework. `EffectAudioEngine` (iOS) plays what it renders; keeping it apart lets every platform, Linux
/// included, build and test it.
package enum EffectSynth {
    package nonisolated static let sampleRate = 44_100.0

    package struct Channels: Sendable { package var left: [Float]; package var right: [Float] }

    /// The sound of a whole show, near the level all shows share, and the gain that took: its live sounds take the same.
    package nonisolated static func show(_ script: EffectScript) -> (channels: Channels, gain: Double) {
        let script = script.played
        let mix = mixed(script.cues, duration: script.duration, space: script.acousticSpace), gain = evening(mix)
        return (finished(mix, gain: gain), gain)
    }

    /// `show`, kept off the main thread.
    @concurrent nonisolated package static func showOffMain(_ script: EffectScript) async -> (channels: Channels, gain: Double) { show(script) }

    /// `render`, kept off the main thread.
    @concurrent nonisolated package static func renderOffMain(_ cues: [EffectScript.Cue], duration: Double,
                                                            space: EffectScript.AcousticSpace, gain: Double = 1) async -> Channels {
        render(cues, duration: duration, space: space, gain: gain)
    }

    /// Cues as loud as they are written, times `gain`.
    package nonisolated static func render(_ cues: [EffectScript.Cue], duration: Double,
                                   space: EffectScript.AcousticSpace = .outdoor, gain: Double = 1) -> Channels {
        finished(mixed(cues, duration: duration, space: space), gain: gain)
    }

    /// The cues in their room, before the master level.
    private nonisolated static func mixed(_ cues: [EffectScript.Cue], duration: Double, space: EffectScript.AcousticSpace) -> Channels {
        let room = Room(space), frames = Int((duration + room.ringOut) * sampleRate)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for cue in cues {
            var noise = SplitMix(seed: cue.variation)
            var voice = Self.voice(cue, noise: &noise)
            if let changes = cue.changes {
                mix(voice, of: cue, changes, left: &left, right: &right)
                continue
            }
            if let shape = cue.shape { voice = Self.shaped(voice, shape, from: cue.time) }
            let start = Int(cue.time * sampleRate)
            let angle = (cue.pan * 0.72 + 1) * .pi / 4
            let gainLeft = Float(cos(angle)), gainRight = Float(sin(angle))
            for index in voice.indices where start + index < frames {
                left[start + index] += voice[index] * gainLeft
                right[start + index] += voice[index] * gainRight
            }
        }
        var out = placed(Channels(left: left, right: right), in: room)
        // The picture is gone: what still rings fades with it, to nothing at the last sample.
        let end = min(frames, max(0, Int(duration * sampleRate)))
        for index in end..<frames {
            let left = Float(frames - 1 - index) / Float(max(1, frames - 1 - end)), fade = left * left * (3 - 2 * left)
            out.left[index] *= fade
            out.right[index] *= fade
        }
        return out
    }

    private nonisolated static func finished(_ mix: Channels, gain: Double) -> Channels {
        var out = gain == 1 ? mix : limited(mix, gain: Float(gain))
        for index in out.left.indices {
            out.left[index] = tanhf(out.left[index] * 1.1) * 0.8
            out.right[index] = tanhf(out.right[index] * 1.1) * 0.8
        }
        return out
    }

    /// Loops a voice until `loopUntil` (crossfading each repeat) and applies an attack/release envelope over the result.
    package nonisolated static func shaped(_ voice: [Float], _ shape: EffectScript.Cue.Shape, from start: Double) -> [Float] {
        guard !voice.isEmpty else { return voice }
        var out = voice
        if let until = shape.loopUntil, until > start {
            let total = Int((until - start) * sampleRate)
            let fade = min(max(1, Int(shape.crossfade * sampleRate)), voice.count / 2)
            let stride = max(1, voice.count - fade)
            out = [Float](repeating: 0, count: max(total, voice.count))
            var offset = 0
            while offset < out.count {
                for index in voice.indices where offset + index < out.count {
                    var gain: Float = 1
                    if offset > 0, index < fade { gain = Float(index) / Float(fade) }
                    if offset + stride < out.count, index >= stride { gain *= Float(voice.count - index) / Float(fade) }
                    out[offset + index] += voice[index] * gain
                }
                offset += stride
            }
            out = Array(out.prefix(total))
        }
        let attack = Int(max(0, shape.attack) * sampleRate), release = Int(max(0, shape.release) * sampleRate)
        for index in out.indices {
            var gain: Float = 1
            if attack > 0, index < attack { gain = Float(index) / Float(attack) }
            let left = out.count - index
            if release > 0, left < release { gain *= Float(left) / Float(release) }
            out[index] *= gain
        }
        return out
    }

    /// Fixed output trims for the dense physical-model voices, so one voice at full intensity keeps the pre-clip headroom
    /// the earlier voices had (boom ≈ 1.5, fire ≈ 0.6, roar ≈ 1.0 into the master soft clip) instead of driving it into
    /// saturation: their layers are kept in balance, only the voice's level changes. Constants, not peak normalisation,
    /// so the sound stays a pure function of the cue and seed.
    enum Trim {
        static let boom: Float = 0.30
        static let fire: Float = 0.095
        static let roar: Float = 0.35
    }

    nonisolated static func trimmed(_ voice: [Float], _ gain: Float) -> [Float] { voice.map { $0 * gain } }

    /// The single echoes inside a voice, such as a boom's roll; the room comes after (`Room`).
    nonisolated static func echo(_ samples: inout [Float], delays: [Double], gains: [Float], damping: Float = 0.25) {
        let dry = samples
        for (delay, gain) in zip(delays, gains) {
            let offset = Int(delay * sampleRate)
            var smooth: Float = 0
            for index in offset..<samples.count {
                smooth += damping * (dry[index - offset] - smooth)
                samples[index] += smooth * gain
            }
        }
    }

    /// Paul Kellet's 7-pole pink noise (1/f) filter — essential for natural explosions, fire, thunder, wind, and water.
    struct PinkNoise {
        var b0: Float = 0, b1: Float = 0, b2: Float = 0, b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0
        nonisolated mutating func next(_ white: Float) -> Float {
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362) * 0.14
            b6 = white * 0.115926
            return pink
        }
    }

    /// Leaky-integrator brown noise (1/f²) for heavy low-end explosion pressure, rocket thrust, and rolling sky thunder.
    struct BrownNoise {
        var state: Float = 0
        nonisolated mutating func next(_ white: Float) -> Float {
            state = (state + white * 0.045) * 0.985
            return state * 4.2
        }
    }

    /// Aperiodic smooth random turbulence (replaces synthetic periodic sine LFOs on fire, thunder, and rocket roar).
    struct Turbulence {
        var s1: Float = 0, s2: Float = 0
        nonisolated mutating func next(_ white: Float, rate: Float) -> Float {
            s1 += rate * (white - s1)
            s2 += rate * (s1 - s2)
            return s2
        }
    }

    /// Friedlander blast wave pressure impulse: instant shock front -> steep drop into negative rarefaction trough.
    /// Models the real physical pressure wave of firecrackers and aerial shells without any synthetic sine oscillator.
    nonisolated static func friedlander(time: Double, duration: Double) -> Float {
        guard time >= 0 && time < duration * 3.5 else { return 0 }
        let u = time / max(duration, 0.0002)
        // Fast 80-microsecond rise into (1 - u) * exp(-2.2 * u)
        let rise = min(1.0, time / 0.00008)
        return Float(rise * (1.0 - u) * exp(-2.2 * u))
    }

    /// Lightweight Direct-Form-II Transposed RBJ biquad filter (low-pass, band-pass, high-pass) with safe bounds.
    struct Biquad {
        var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
        var z1: Float = 0, z2: Float = 0

        nonisolated mutating func setLowPass(cutoff: Double, q: Double = 0.707) {
            let f = min(max(cutoff, 25.0), EffectSynth.sampleRate * 0.44)
            let w0 = 2.0 * .pi * f / EffectSynth.sampleRate
            let cosW = cos(w0), alpha = sin(w0) / (2.0 * max(q, 0.25))
            let invA0 = 1.0 / (1.0 + alpha)
            b0 = Float(((1.0 - cosW) * 0.5) * invA0)
            b1 = Float((1.0 - cosW) * invA0)
            b2 = b0
            a1 = Float((-2.0 * cosW) * invA0)
            a2 = Float((1.0 - alpha) * invA0)
        }

        nonisolated mutating func setBandPass(center: Double, q: Double = 1.5) {
            let f = min(max(center, 30.0), EffectSynth.sampleRate * 0.44)
            let w0 = 2.0 * .pi * f / EffectSynth.sampleRate
            let cosW = cos(w0), alpha = sin(w0) / (2.0 * max(q, 0.25))
            let invA0 = 1.0 / (1.0 + alpha)
            b0 = Float(alpha * invA0)
            b1 = 0
            b2 = -b0
            a1 = Float((-2.0 * cosW) * invA0)
            a2 = Float((1.0 - alpha) * invA0)
        }

        nonisolated mutating func setHighPass(cutoff: Double, q: Double = 0.707) {
            let f = min(max(cutoff, 25.0), EffectSynth.sampleRate * 0.44)
            let w0 = 2.0 * .pi * f / EffectSynth.sampleRate
            let cosW = cos(w0), alpha = sin(w0) / (2.0 * max(q, 0.25))
            let invA0 = 1.0 / (1.0 + alpha)
            b0 = Float(((1.0 + cosW) * 0.5) * invA0)
            b1 = Float(-(1.0 + cosW) * invA0)
            b2 = b0
            a1 = Float((-2.0 * cosW) * invA0)
            a2 = Float((1.0 - alpha) * invA0)
        }

        nonisolated mutating func process(_ x: Float) -> Float {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

}
