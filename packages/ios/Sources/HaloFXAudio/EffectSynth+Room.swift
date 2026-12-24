#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore

/// The rooms a show can sound in (`audio.space.*`, ADR-0049): a few early reflections, then a dense tail from a feedback delay
/// network. Eight delays feed each other through a matrix that keeps the energy, so every echo becomes eight and they soon run
/// together. No random numbers: the same samples in, the same out.
extension EffectSynth {
    package struct Room: Sendable {
        /// Seconds until the tail is 60 dB down.
        package var decay: Double
        /// Seconds before the tail starts: how far the walls are.
        var before: Double
        /// Seconds of the shortest and the longest delay.
        var size: (Double, Double)
        /// Walls and air take the high tones first: above this many Hz an echo loses more each time.
        var bright: Double
        /// The tail's energy against that of the sound that made it.
        var wet: Double
        /// Single echoes: seconds left, seconds right, gain.
        var early: [(left: Double, right: Double, gain: Float)]
        /// How long the sound goes on after the show, fading.
        package var ringOut: Double

        package init(_ space: EffectScript.AcousticSpace) {
            switch space {
            case .intimate:
                self.init(decay: 0.32, before: 0.004, size: (0.0117, 0.0297), bright: 4200, wet: 0.035,
                          early: [(0.0113, 0.0137, 0.10), (0.0191, 0.0173, 0.07)], ringOut: 0.45)
            case .studio:
                self.init(decay: 0.6, before: 0.011, size: (0.0127, 0.0331), bright: 5200, wet: 0.06,
                          early: [(0.0170, 0.0210, 0.13), (0.0290, 0.0260, 0.09), (0.0410, 0.0440, 0.06)], ringOut: 0.6)
            case .outdoor:
                // No walls: far things answer, each on its own, over a faint dark wash.
                self.init(decay: 1.3, before: 0.085, size: (0.0411, 0.0973), bright: 1500, wet: 0.05,
                          early: [(0.093, 0.107, 0.15), (0.151, 0.173, 0.10), (0.237, 0.211, 0.06)], ringOut: 0.9)
            case .cathedral:
                self.init(decay: 2.8, before: 0.031, size: (0.0293, 0.0797), bright: 3400, wet: 0.22,
                          early: [(0.023, 0.029, 0.14), (0.047, 0.041, 0.12), (0.071, 0.079, 0.09)], ringOut: 1.8)
            }
        }

        private init(decay: Double, before: Double, size: (Double, Double), bright: Double, wet: Double,
                     early: [(left: Double, right: Double, gain: Float)], ringOut: Double) {
            (self.decay, self.before, self.size, self.bright) = (decay, before, size, bright)
            (self.wet, self.early, self.ringOut) = (wet, early, ringOut)
        }
    }

    /// `channels` heard in `room`. Raw buffers and plain loops: this runs over every sample of a show.
    nonisolated static func placed(_ channels: Channels, in room: Room) -> Channels {
        var out = channels
        let count = min(channels.left.count, channels.right.count)
        channels.left.withUnsafeBufferPointer { dryLeft in
            channels.right.withUnsafeBufferPointer { dryRight in
                out.left.withUnsafeMutableBufferPointer { left in
                    out.right.withUnsafeMutableBufferPointer { right in
                        guard let l = dryLeft.baseAddress, let r = dryRight.baseAddress, let toLeft = left.baseAddress, let toRight = right.baseAddress else { return }
                        for echo in room.early {
                            reflect(l, count, delay: echo.left, gain: echo.gain, bright: room.bright, into: toLeft)
                            reflect(r, count, delay: echo.right, gain: echo.gain, bright: room.bright, into: toRight)
                        }
                        tail(l, r, count, room, toLeft, toRight)
                    }
                }
            }
        }
        return out
    }

    /// The share of the way to a new value one step of a one-pole low-pass at `cutoff` Hz goes.
    private nonisolated static func share(_ cutoff: Double) -> Float { Float(1 - exp(-2 * .pi * cutoff / sampleRate)) }

    private nonisolated static func reflect(_ dry: UnsafePointer<Float>, _ count: Int, delay: Double, gain: Float, bright: Double, into out: UnsafeMutablePointer<Float>) {
        let offset = Int(delay * sampleRate), share = share(bright)
        var smooth: Float = 0, index = offset
        while index < count {
            smooth += share * (dry[index - offset] - smooth)
            out[index] += smooth * gain
            index += 1
        }
    }

    private nonisolated static func tail(_ left: UnsafePointer<Float>, _ right: UnsafePointer<Float>, _ count: Int, _ room: Room,
                                         _ outLeft: UnsafeMutablePointer<Float>, _ outRight: UnsafeMutablePointer<Float>) {
        let lines = 8
        // Lengths spread evenly by ratio, each a prime number of samples, so their echoes do not fall together.
        let lengths = (0..<lines).map { i -> Int in
            prime(from: Int(room.size.0 * pow(room.size.1 / room.size.0, Double(i) / Double(lines - 1)) * sampleRate))
        }
        // Each turn through a line loses what `decay` asks for that length.
        let keep = lengths.map { Float(pow(10, -3 * Double($0) / (room.decay * sampleRate))) }
        let lost = keep.reduce(0.0) { $0 + 1 - Double($1 * $1) } / Double(lines), level = Float((room.wet * lost).squareRoot())
        // The sound goes into the lines, and comes out of them to each ear, with signs that differ: the tail is all around.
        let into: [(left: Float, right: Float)] = [(0.5, 0), (0, 0.5), (-0.5, 0), (0, -0.5), (0.5, 0), (0, 0.5), (-0.5, 0), (0, -0.5)]
        let signs: [(left: Float, right: Float)] = [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, -1), (-1, -1), (1, 1), (-1, 1)]
        let damp = share(room.bright), deep = share(140), before = Int(room.before * sampleRate)

        // No line is shorter than a block, so within one no line hears another: each runs through the block on its own.
        let block = min(256, lengths[0])
        let memory = lengths.map { UnsafeMutablePointer<Float>.allocate(capacity: $0) }
        let work = UnsafeMutablePointer<Float>.allocate(capacity: block * (lines + 3))
        defer {
            memory.forEach { $0.deallocate() }
            work.deallocate()
        }
        for i in 0..<lines { memory[i].initialize(repeating: 0, count: lengths[i]) }
        work.initialize(repeating: 0, count: block * (lines + 3))
        let sum = work + block * lines, inLeft = sum + block, inRight = inLeft + block
        var place = [Int](repeating: 0, count: lines), smooth = [Float](repeating: 0, count: lines)
        var lowLeft: Float = 0, lowRight: Float = 0

        var start = before
        while start < count {
            let size = min(block, count - start)
            var k = 0
            while k < size {
                // Deep tones in a tail turn to mud: they go into it thinned.
                let l = left[start - before + k], r = right[start - before + k]
                lowLeft += deep * (l - lowLeft)
                lowRight += deep * (r - lowRight)
                inLeft[k] = l - lowLeft * 0.8
                inRight[k] = r - lowRight * 0.8
                sum[k] = 0
                k += 1
            }
            for i in 0..<lines {
                let line = memory[i], out = work + block * i, length = lengths[i], kept = keep[i]
                let toLeft = level * signs[i].left, toRight = level * signs[i].right
                var at = place[i], s = smooth[i]
                k = 0
                while k < size {
                    let v = line[at]
                    s += damp * (v - s)
                    let now = (s + 0.25 * (v - s)) * kept
                    out[k] = now
                    sum[k] += now
                    outLeft[start + k] += toLeft * now
                    outRight[start + k] += toRight * now
                    at += 1
                    if at == length { at = 0 }
                    k += 1
                }
                smooth[i] = s
            }
            // The matrix: each line gets what came out of it less a quarter of the sum, which keeps the energy.
            for i in 0..<lines {
                let line = memory[i], out = work + block * i, length = lengths[i], l = into[i].left, r = into[i].right
                var at = place[i]
                k = 0
                while k < size {
                    line[at] = out[k] - 0.25 * sum[k] + l * inLeft[k] + r * inRight[k]
                    at += 1
                    if at == length { at = 0 }
                    k += 1
                }
                place[i] = at
            }
            start += size
        }
    }

    private nonisolated static func prime(from start: Int) -> Int {
        var n = max(3, start | 1)
        while stride(from: 3, through: Int(Double(n).squareRoot()), by: 2).contains(where: { n % $0 == 0 }) { n += 2 }
        return n
    }
}
