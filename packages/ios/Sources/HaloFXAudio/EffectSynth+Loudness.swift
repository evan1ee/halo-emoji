#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// How loud a show sounds, as a number (ITU-R BS.1770: weighted like an ear, in steps of 0.4 s, silence left out), and the gain
/// that brings one show level with another (`audio.level`, ADR-0049).
extension EffectSynth {
    /// Loudness in LUFS; nil for silence.
    package nonisolated static func loudness(_ channels: Channels) -> Double? {
        let count = min(channels.left.count, channels.right.count)
        // Four steps make one block, so blocks lie over each other by three quarters.
        let step = Int(sampleRate * 0.1)
        guard count >= step * 4 else { return nil }
        var steps = [Double](repeating: 0, count: count / step)
        for samples in [channels.left, channels.right] {
            var shelf = Weighting.shelf, floor = Weighting.floor
            samples.withUnsafeBufferPointer { samples in
                for k in steps.indices {
                    var sum = 0.0, index = k * step
                    let end = index + step
                    while index < end {
                        let y = floor.process(shelf.process(Double(samples[index])))
                        sum += y * y
                        index += 1
                    }
                    steps[k] += sum
                }
            }
        }
        let samples = Double(step * 4)
        let blocks: [Double] = (0...(steps.count - 4)).map { first in steps[first..<first + 4].reduce(0, +) / samples }
        func level(_ power: Double) -> Double { -0.691 + 10 * log10(power) }
        func mean(_ over: Double) -> Double? {
            let heard = blocks.filter { $0 > 0 && level($0) > over }
            return heard.isEmpty ? nil : heard.reduce(0, +) / Double(heard.count)
        }
        guard let first = mean(-70) else { return nil }
        return mean(level(first) - 10).map(level)
    }

    /// The level shows are brought near, in LUFS.
    package static let level = -18.0

    /// The gain that takes a mix three quarters of the way to `level`: a bomb stays a little louder than a rose. At most 12 dB up,
    /// so what is meant to be nearly silent stays so.
    nonisolated static func evening(_ mix: Channels) -> Double {
        guard let loudness = loudness(mix) else { return 1 }
        return pow(10, min(max((level - loudness) * 0.75, -12), 12) / 20)
    }

    /// `mix` times `gain`, turned down for a moment where a peak would pass full scale: it starts 4 ms ahead, so nothing is cut off.
    nonisolated static func limited(_ mix: Channels, gain: Float) -> Channels {
        let ahead = Int(sampleRate * 0.004), release = Float(1 - exp(-1 / (sampleRate * 0.12)))
        let count = min(mix.left.count, mix.right.count)
        // Down in a straight line before a peak, reached exactly at it.
        let slope = 1 / Float(ahead)
        var out = mix, allowed = [Float](repeating: 1, count: count)
        out.left.withUnsafeMutableBufferPointer { left in
            out.right.withUnsafeMutableBufferPointer { right in
                allowed.withUnsafeMutableBufferPointer { allowed in
                    var next: Float = 1, index = count - 1
                    while index >= 0 {
                        let a = left[index], b = right[index], peak = (a < 0 ? -a : a) > (b < 0 ? -b : b) ? (a < 0 ? -a : a) : (b < 0 ? -b : b)
                        next = next + slope
                        if next > 1 { next = 1 }
                        if peak * gain * next > 1 { next = 1 / (peak * gain) }
                        allowed[index] = next
                        index -= 1
                    }
                    var hold: Float = 1
                    index = 0
                    while index < count {
                        hold += (1 - hold) * release
                        if allowed[index] < hold { hold = allowed[index] }
                        left[index] *= gain * hold
                        right[index] *= gain * hold
                        index += 1
                    }
                }
            }
        }
        return out
    }

    /// The two filters of BS.1770, worked out for this sample rate from the analogue ones they stand for.
    private struct Weighting {
        var b0, b1, b2, a1, a2: Double
        var z1 = 0.0, z2 = 0.0

        /// The head: high tones reach the ear stronger.
        static var shelf: Weighting {
            let k = tan(.pi * 1681.974450955533 / EffectSynth.sampleRate), q = 0.7071752369554196
            let high = pow(10, 3.999843853973347 / 20), band = pow(high, 0.4996667741545416), n = 1 + k / q + k * k
            return Weighting(b0: (high + band * k / q + k * k) / n, b1: 2 * (k * k - high) / n, b2: (high - band * k / q + k * k) / n,
                             a1: 2 * (k * k - 1) / n, a2: (1 - k / q + k * k) / n)
        }

        /// The ear hears little of the lowest tones.
        static var floor: Weighting {
            let k = tan(.pi * 38.13547087602444 / EffectSynth.sampleRate), q = 0.5003270373238773, n = 1 + k / q + k * k
            return Weighting(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / n, a2: (1 - k / q + k * k) / n)
        }

        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }
}
