import Foundation
import HaloFXCore

/// The show's sound synthesis (ADR-0005): pure arithmetic from cues to stereo samples, deterministic per cue variation,
/// with no audio framework. `EffectAudioEngine` (iOS) plays what it renders; keeping it apart lets every platform, Linux
/// included, build and test it.
package enum EffectSynth {
    package nonisolated static let sampleRate = 44_100.0

    package struct Channels: Sendable { package var left: [Float]; package var right: [Float] }

    /// A few milliseconds of arithmetic, kept off the main thread.
    @concurrent nonisolated package static func renderOffMain(_ cues: [EffectScript.Cue], duration: Double,
                                                            space: EffectScript.AcousticSpace) async -> Channels {
        render(cues, duration: duration, space: space)
    }

    package nonisolated static func render(_ cues: [EffectScript.Cue], duration: Double,
                                   space: EffectScript.AcousticSpace = .outdoor) -> Channels {
        let frames = Int((duration + 0.45) * sampleRate)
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
        switch space {
        case .intimate:
            echo(&left, delays: [0.031, 0.067], gains: [0.12, 0.06], damping: 0.35)
            echo(&right, delays: [0.037, 0.073], gains: [0.12, 0.06], damping: 0.35)
        case .studio:
            echo(&left, delays: [0.043, 0.089], gains: [0.14, 0.08], damping: 0.42)
            echo(&right, delays: [0.049, 0.097], gains: [0.14, 0.08], damping: 0.42)
        case .outdoor:
            echo(&left, delays: [0.093, 0.151, 0.237], gains: [0.22, 0.15, 0.09], damping: 0.25)
            echo(&right, delays: [0.107, 0.173, 0.211], gains: [0.22, 0.15, 0.09], damping: 0.25)
        case .cathedral:
            echo(&left, delays: [0.079, 0.143, 0.229, 0.347], gains: [0.26, 0.20, 0.14, 0.09], damping: 0.22)
            echo(&right, delays: [0.089, 0.163, 0.257, 0.373], gains: [0.26, 0.20, 0.14, 0.09], damping: 0.22)
        }
        for index in 0..<frames {
            left[index] = tanhf(left[index] * 1.1) * 0.8
            right[index] = tanhf(right[index] * 1.1) * 0.8
        }
        return Channels(left: left, right: right)
    }

    /// Tailored stereo low-passed reflections matching each effect's acoustic space.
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
    private enum Trim {
        static let boom: Float = 0.30
        static let fire: Float = 0.095
        static let roar: Float = 0.35
    }

    nonisolated private static func trimmed(_ voice: [Float], _ gain: Float) -> [Float] { voice.map { $0 * gain } }

    nonisolated private static func echo(_ samples: inout [Float], delays: [Double], gains: [Float], damping: Float = 0.25) {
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
    private struct PinkNoise {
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
    private struct BrownNoise {
        var state: Float = 0
        nonisolated mutating func next(_ white: Float) -> Float {
            state = (state + white * 0.045) * 0.985
            return state * 4.2
        }
    }

    /// Aperiodic smooth random turbulence (replaces synthetic periodic sine LFOs on fire, thunder, and rocket roar).
    private struct Turbulence {
        var s1: Float = 0, s2: Float = 0
        nonisolated mutating func next(_ white: Float, rate: Float) -> Float {
            s1 += rate * (white - s1)
            s2 += rate * (s1 - s2)
            return s2
        }
    }

    /// Friedlander blast wave pressure impulse: instant shock front -> steep drop into negative rarefaction trough.
    /// Models the real physical pressure wave of firecrackers and aerial shells without any synthetic sine oscillator.
    nonisolated private static func friedlander(time: Double, duration: Double) -> Float {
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

    nonisolated private static func voice(_ cue: EffectScript.Cue, noise: inout SplitMix) -> [Float] {
        let level = Float(cue.intensity)
        let pitch = max(0.25, min(4.0, cue.pitch))
        func white() -> Float { Float(Double(noise.next() >> 11) / Double(UInt64(1) << 53)) * 2 - 1 }
        var pinkGen = PinkNoise()
        func pink() -> Float { pinkGen.next(white()) }
        var brownGen = BrownNoise()
        func brown() -> Float { brownGen.next(white()) }
        var turbGen = Turbulence()
        func turb(_ rate: Float = 0.0025) -> Float { turbGen.next(white(), rate: rate) }
        func samples(_ seconds: Double, _ body: (Double, Int) -> Float) -> [Float] {
            (0..<Int(seconds * sampleRate)).map { body(Double($0) / sampleRate, $0) }
        }
        var low: Float = 0, high: Float = 0, previous: Float = 0
        func lowPass(_ input: Float, _ amount: Float) -> Float {
            let clamped = min(max(amount, 0.004), 0.95)
            low += clamped * (input - low)
            return low
        }
        func highPass(_ input: Float) -> Float { high = 0.92 * (high + input - previous); previous = input; return high }

        switch cue.kind {
        case .boom:
            // Realistic aerial firework shell break ("KRA-BOOOOM" echoing across night sky):
            // Zero sine-wave kick! Pure Friedlander shockwave + hard-driven broadband blast +
            // fast air-absorption low-pass sweep + aperiodic brown-noise rolling sky thunder + multi-distance reflections.
            var airLP1 = Biquad(), airLP2 = Biquad()
            var punchBP = Biquad()
            punchBP.setBandPass(center: 135 * pitch, q: 0.75) // iPhone-speaker-friendly chest punch band
            var rumbleLP = Biquad()
            rumbleLP.setLowPass(cutoff: 185 * pitch, q: 0.7)
            var out = samples(2.25) { time, index in
                if index % 16 == 0 {
                    // Air absorbs highs rapidly as the shockwave expands (9 kHz -> 130 Hz).
                    let cut = (130 + 8_800 * exp(-time * 13.5)) * pitch
                    airLP1.setLowPass(cutoff: cut, q: 0.72)
                    airLP2.setLowPass(cutoff: cut * 1.15, q: 0.72)
                }
                let w = white(), p = pink(), b = brown()
                // 1. Physical Friedlander shockwave front (0-12 ms)
                let shock = friedlander(time: time, duration: 0.0045 / pitch) * 1.15
                // 2. Hard-driven broadband explosion core (2-stage air-absorption LP)
                let blastRaw = tanhf((w * 0.9 + p * 1.5) * 1.9)
                let blast = airLP2.process(airLP1.process(blastRaw)) * Float(exp(-time * 4.4)) * 1.75
                // 3. Heavy pressurized air-displacement punch (noise-excited, NO sine sweep)
                let punch = tanhf(punchBP.process(b * 2.2 + p * 1.4) * 1.6) * Float(min(1, time / 0.005) * exp(-time * 6.8)) * 1.55
                // 4. Aperiodic rolling night-sky thunder tail (stochastic turbulence, NO sine LFO)
                let gust = max(0.25, min(1.8, 0.95 + turb(0.0014) * 4.2))
                let rumble = rumbleLP.process(b * 1.5 + p * 0.9) * Float(min(1, time / 0.035) * exp(-time * 1.65)) * gust * 1.95
                return (shock + blast + punch + rumble) * level
            }
            // Irregular open-sky / distant building reflections for authentic rolling "ba-da-boom" tail.
            echo(&out, delays: [0.115, 0.218, 0.347, 0.512, 0.71], gains: [0.28, 0.21, 0.16, 0.11, 0.07], damping: 0.16)
            return trimmed(out, Trim.boom)
        case .bang:
            // Realistic Chinese firecracker (`鞭炮`):
            // Pure dry aperiodic Friedlander shockwave CRACK! Zero sine oscillator, zero resonant ringing.
            var crackLP = Biquad()
            crackLP.setLowPass(cutoff: (6_800 + Double(noise.next() % 2_400)) * pitch, q: 0.65)
            var punchBP = Biquad()
            punchBP.setBandPass(center: (420 + Double(noise.next() % 260)) * pitch, q: 0.7)
            var out = samples(0.36) { time, _ in
                let w = white(), p = pink()
                // Instantaneous Friedlander blast pulse (0.9 ms positive phase -> sharp dry crack)
                let blast = friedlander(time: time, duration: 0.00095 / pitch) * 1.35
                // Hard-clipped ultra-dry broadband snap (0-9 ms)
                let snap = tanhf(crackLP.process(w * 1.4 + p * 0.6) * 2.4) * Float(exp(-time * 135)) * 1.45
                // Tight dry air-pressure slap (400-700 Hz, decays in ~25 ms, NO bass boom)
                let slap = punchBP.process(p * 1.8) * Float(exp(-time * 62)) * 1.25
                return (blast + snap + slap) * level
            }
            // Realistic street/courtyard multi-surface early reflections (dry slapback).
            echo(&out, delays: [0.009, 0.021, 0.039, 0.064], gains: [0.34, 0.24, 0.14, 0.08], damping: 0.32)
            return out
        case .pop:
            // Crisp dry secondary firecracker snap (smaller cracker / slightly tighter crack, zero sine tone).
            var snapLP = Biquad()
            snapLP.setLowPass(cutoff: (7_600 + Double(noise.next() % 2_800)) * pitch, q: 0.65)
            var bodyBP = Biquad()
            bodyBP.setBandPass(center: (580 + Double(noise.next() % 340)) * pitch, q: 0.75)
            var out = samples(0.26) { time, _ in
                let w = white(), p = pink()
                let blast = friedlander(time: time, duration: 0.00072 / pitch) * 1.25
                let snap = tanhf(snapLP.process(w * 1.5 + p * 0.5) * 2.2) * Float(exp(-time * 165)) * 1.35
                let body = bodyBP.process(p * 1.6) * Float(exp(-time * 78)) * 1.1
                return (blast + snap + body) * level
            }
            echo(&out, delays: [0.008, 0.019, 0.035], gains: [0.30, 0.19, 0.10], damping: 0.36)
            return out
        case .crackle:
            // Realistic firework chrysanthemum / dragon-egg crackle:
            // Dense irregular clusters of ultra-dry Friedlander micro-cracks (like tiny firecrackers in the sky).
            let total = Int(1.05 * sampleRate)
            var output = [Float](repeating: 0, count: total)
            let clusters = 12
            for c in 0..<clusters {
                let clusterCenter = Int((0.03 + (Double(c) / Double(clusters)) * 0.80 + Double(noise.next() % 65) / 1_000.0) * sampleRate)
                let popsInCluster = 8 + Int(noise.next() % 9)
                for _ in 0..<popsInCluster {
                    let jitter = Int(noise.next() % UInt64(Int(0.085 * sampleRate))) - Int(0.035 * sampleRate)
                    let at = max(0, min(total - 200, clusterCenter + jitter))
                    let loudness = Float(0.24 + 0.72 * Double(noise.next() % 1_000) / 1_000.0) * level
                    let snapCut = (3_800 + Double(noise.next() % 5_200)) * pitch
                    let microDur = (0.00035 + Double(noise.next() % 45) / 100_000.0) / pitch
                    let length = 60 + Int(noise.next() % 95)
                    var popLP = Biquad()
                    popLP.setLowPass(cutoff: snapCut, q: 0.7)
                    let polarity: Float = (noise.next() & 1) == 0 ? 1 : -1
                    for offset in 0..<length where at + offset < total {
                        let age = Double(offset) / sampleRate
                        let microBlast = friedlander(time: age, duration: microDur) * polarity * 0.95
                        let drySnap = tanhf(popLP.process(white()) * 2.1) * Float(exp(-age * 420.0)) * 0.95
                        output[at + offset] += (microBlast + drySnap) * loudness
                    }
                }
            }
            // Subtle high-air slapback so the crackling stars feel suspended in open sky.
            echo(&output, delays: [0.028, 0.067], gains: [0.18, 0.10], damping: 0.28)
            return output
        case .launch:
            // Realistic firework mortar-tube "THUMP" + turbulent rising black-powder whoosh (zero sine sweep!).
            var tubeBP1 = Biquad(), tubeBP2 = Biquad(), propBP = Biquad()
            tubeBP1.setBandPass(center: 125 * pitch, q: 1.8) // hollow cardboard mortar fundamental
            tubeBP2.setBandPass(center: 285 * pitch, q: 1.5) // mortar tube overtone
            var out = samples(0.90) { time, index in
                if index % 16 == 0 {
                    // Rising propellant air rush as the shell shoots skyward.
                    let center = (480 + 1_900 * pow(min(1, time / 0.78), 0.85)) * pitch
                    propBP.setBandPass(center: center, q: 1.15)
                }
                let w = white(), p = pink(), b = brown()
                // 1. Noise-excited hollow mortar-tube "THUMP!" (0-90 ms)
                let mortarExcite = (b * 1.8 + p * 1.2) * Float(min(1, time / 0.004) * exp(-time * 24))
                let thump = tanhf((tubeBP1.process(mortarExcite) * 2.6 + tubeBP2.process(mortarExcite) * 1.4) * 1.4) * 1.25
                let tubePop = friedlander(time: time, duration: 0.0022 / pitch) * 0.75
                // 2. Stochastically fluttered black-powder propellant tail (NO sine LFO!)
                let flutter = max(0.35, min(1.65, 0.95 + turb(0.006) * 3.8))
                let swell = Float(min(1, time / 0.065) * exp(-max(0, time - 0.065) * 2.8))
                let propellant = propBP.process(p * 1.5 + w * 0.45) * swell * flutter * 1.6
                return (thump + tubePop + propellant) * level
            }
            echo(&out, delays: [0.045, 0.11], gains: [0.18, 0.09], damping: 0.25)
            return out
        case .whistle:
            // Realistic screaming pyrotechnic rocket whistle:
            // 65% narrowband turbulent air shriek + 35% unstable breathy whistle tone with stochastic pitch wander.
            var phase = 0.0
            var shriekBP = Biquad()
            let lowNote = (1_350 + Double(noise.next() % 450)) * pitch
            var pitchWalk = 0.0
            return samples(0.78) { time, index in
                let prog = min(1, time / 0.78)
                // Aperiodic random-walk pitch instability (authentic ragged pyrotechnic whistle).
                pitchWalk = pitchWalk * 0.996 + Double(white()) * 0.0045
                let frequency = (lowNote + 1_750 * pitch * pow(prog, 0.8)) * (1.0 + pitchWalk * 1.8)
                phase += 2 * .pi * frequency / sampleRate
                if index % 16 == 0 {
                    shriekBP.setBandPass(center: frequency, q: 7.5)
                }
                let envelope = Float(min(1, time / 0.045) * min(1, max(0, (0.78 - time) / 0.12)))
                let airShriek = shriekBP.process(white() * 1.1 + pink() * 0.7) * 2.4
                let breathyTone = tanhf(Float(sin(phase) + 0.18 * sin(phase * 2.0)) * 1.15) * 0.14
                return (airShriek + breathyTone) * envelope * level
            }
        case .cannon:
            // Realistic party popper / confetti cannon: hollow compressed-air pop + fluttering papery confetti shower.
            var phase = 0.0
            var paperBP = Biquad()
            paperBP.setBandPass(center: 2_600 * pitch, q: 1.3)
            return samples(0.92) { time, _ in
                phase += 2 * .pi * ((78 + 195 * exp(-time * 32)) * pitch) / sampleRate
                let pop = tanhf(Float(sin(phase)) * 1.3) * Float(exp(-time * 28)) * 0.85
                let airSnap = highPass(white()) * Float(exp(-time * 65)) * 1.15
                let flutter = Float(0.65 + 0.35 * sin(2 * .pi * 24 * time) * cos(2 * .pi * 15 * time))
                let rustle = paperBP.process(white()) * Float(min(1, time / 0.04) * exp(-time * 4.2)) * flutter * 0.65
                return (pop + airSnap + rustle) * level
            }
        case .chime:
            let notes = [1_046.5, 1_318.5, 1_568.0, 2_093.0].map { $0 * pitch }
            return samples(1.6) { time, _ in
                var sum = 0.0
                for (index, note) in notes.enumerated() {
                    let start = Double(index) * 0.07
                    guard time >= start else { continue }
                    let age = time - start
                    sum += (sin(2 * .pi * note * age) + 0.3 * sin(2 * .pi * note * 2.01 * age)) * exp(-age * 3.5) * min(1, age / 0.003)
                }
                return Float(sum * 0.11) * level
            }
        case .shimmer:
            var output = [Float](repeating: 0, count: Int(1.2 * sampleRate))
            for _ in 0..<14 {
                let at = Int(noise.next() % UInt64(output.count / 2))
                let note = (2_000 + Double(noise.next() % 2_400)) * pitch
                for offset in 0..<Int(0.35 * sampleRate) where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += Float(sin(2 * .pi * note * age) * exp(-age * 12) * min(1, age / 0.002)) * 0.06 * level
                }
            }
            return output
        case .swoosh:
            // Rich air rushing past: pink noise through a sweeping resonant bandpass.
            var airBP = Biquad()
            return samples(0.72) { time, index in
                let prog = min(1, time / 0.72)
                if index % 16 == 0 {
                    let center = (260 + 1_450 * sin(prog * .pi)) * pitch
                    airBP.setBandPass(center: center, q: 1.65)
                }
                let swell = Float(min(1, time / 0.11) * exp(-max(0, time - 0.11) * 4.6))
                return airBP.process(pink() * 1.7 + white() * 0.25) * swell * 1.45 * level
            }
        case .breeze:
            // A soft wind: low-passed noise breathing in and out.
            let rate = 0.6 + Double(noise.next() % 100) / 200
            let cut = Float(min(0.14, max(0.012, 0.03 * pitch)))
            return samples(2.6) { time, _ in
                let swell: Double = (0.55 + 0.45 * sin(2 * .pi * rate * time)) * min(1, time / 0.5) * min(1, (2.6 - time) / 0.6)
                let breath = Float(swell)
                return lowPass(white(), cut) * breath * 1.4 * level
            }
        case .squeeze:
            // A warm, low hum that swells and lets go, like a long exhale.
            var root = 0.0, fifth = 0.0
            return samples(0.8) { time, _ in
                root += 2 * .pi * (130 * pitch) / sampleRate
                fifth += 2 * .pi * (195 * pitch) / sampleRate
                let envelope = sin(min(time / 0.8, 1) * .pi)
                return Float((sin(root) * 0.6 + sin(fifth) * 0.3) * envelope * envelope) * 0.5 * level
            }
        case .heartbeat:
            var phase = 0.0
            return samples(0.35) { time, _ in
                phase += 2 * .pi * ((58 - 14 * time) * pitch) / sampleRate
                let envelope = min(1, time / 0.012) * exp(-time * 16)
                return Float(sin(phase) * envelope) * 1.1 * level + lowPass(white(), 0.02) * Float(envelope) * 0.6 * level
            }
        case .thunder:
            // Forked lightning discharge (staggered jagged whip-cracks) -> deep rolling sky thunder with air absorption.
            let roll1 = 2.1 + Double(noise.next() % 100) / 60.0
            let roll2 = 3.7 + Double(noise.next() % 100) / 55.0
            let branches: [(t: Double, amp: Float)] = [
                (0.0, 1.0),
                (0.032 + Double(noise.next() % 22) / 1_000.0, 0.78),
                (0.095 + Double(noise.next() % 35) / 1_000.0, 0.55),
            ]
            var crackLP = Biquad()
            var rumbleLP = Biquad()
            rumbleLP.setLowPass(cutoff: 165 * pitch, q: 0.75)
            return samples(2.5) { time, index in
                if index % 16 == 0 {
                    crackLP.setLowPass(cutoff: (380 + 4_600 * exp(-time * 7.5)) * pitch, q: 0.85)
                }
                var branchEnv: Float = 0
                for b in branches where time >= b.t {
                    branchEnv += Float(exp(-(time - b.t) * 46)) * b.amp
                }
                let crack = crackLP.process(white() * 0.8 + pink() * 0.8) * branchEnv * 1.55
                let rolling = 0.62 + 0.24 * sin(2 * .pi * roll1 * time) + 0.18 * sin(2 * .pi * roll2 * time)
                let rumble = rumbleLP.process(pink()) * Float(min(1, time / 0.05) * exp(-time * 1.25) * rolling) * 3.4
                return (crack + rumble) * level
            }
        case .zap:
            // High-voltage electric arc: jagged corona crackle + resonant plasma hum.
            var arcBP = Biquad()
            arcBP.setBandPass(center: 3_200 * pitch, q: 1.9)
            return samples(0.34) { time, _ in
                let corona = (highPass(white()) * 0.85 + arcBP.process(white()) * 1.6) * Float(exp(-time * 24))
                let f = 120.0 * pitch
                let plasma = tanhf(Float(sin(2 * .pi * f * time) + 0.6 * sin(2 * .pi * f * 2 * time) + 0.35 * sin(2 * .pi * f * 3 * time)) * 1.4)
                    * Float(exp(-time * 13)) * 0.22
                return (corona + plasma) * level
            }
        case .fizz:
            // Realistic burning black-powder fuse sizzle: aperiodic stochastic sputter + dry white-hot micro-spits (zero sine LFO).
            let total = Int(1.45 * sampleRate)
            var sizzleHP = Biquad()
            sizzleHP.setHighPass(cutoff: 2_800 * pitch, q: 0.7)
            var output = samples(1.45) { time, _ in
                let env = Float(min(1, time / 0.025) * (time < 0.62 ? 1.0 : exp(-(time - 0.62) * 2.8)))
                let sputter = max(0.22, min(1.9, 0.9 + turb(0.009) * 5.2))
                let hiss = sizzleHP.process(white() * 0.9 + pink() * 0.35) * env * sputter * 0.52
                return hiss * level
            }
            for _ in 0..<110 {
                let at = Int(noise.next() % UInt64(max(1, total - 120)))
                let prog = Double(at) / Double(total)
                let fade = Float(prog < 0.45 ? 1.0 : exp(-(prog - 0.45) * 2.8))
                let gain = Float(0.22 + 0.55 * Double(noise.next() % 1_000) / 1_000.0) * fade * level
                let microDur = (0.00025 + Double(noise.next() % 25) / 100_000.0) / pitch
                let polarity: Float = (noise.next() & 1) == 0 ? 1 : -1
                for offset in 0..<65 where at + offset < total {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += (friedlander(time: age, duration: microDur) * polarity * 0.55 + highPass(white()) * Float(exp(-age * 480)) * 0.65) * gain
                }
            }
            return output
        case .clap:
            // Two hands meeting: three quick bursts of bright noise and a short body.
            let bursts = [0.0, 0.009, 0.019]
            let bodyCut = Float(min(0.55, max(0.08, 0.2 * pitch)))
            return samples(0.35) { time, _ in
                let crack = bursts.reduce(0.0) { sum, start in time >= start ? sum + exp(-(time - start) * 130) : sum }
                let body = lowPass(white(), bodyCut) * Float(exp(-time * 20)) * 0.5
                return (highPass(white()) * Float(crack) * 1.2 + body) * level
            }
        case .boing:
            // A cartoon spring: a sliding, wobbling tone.
            var phase = 0.0
            let base = (130 + Double(noise.next() % 80)) * pitch
            return samples(0.5) { time, _ in
                let frequency = base + 170 * pitch * (1 - exp(-time * 12)) + 35 * pitch * sin(2 * .pi * 15 * time) * exp(-time * 4)
                phase += 2 * .pi * frequency / sampleRate
                let envelope = min(1, time / 0.006) * exp(-time * 5.5)
                return Float((sin(phase) + 0.25 * sin(phase * 2)) * envelope) * 0.45 * level
            }
        case .fanfare:
            // A short brass call up a major chord, the last note held.
            let notes: [(start: Double, frequency: Double, length: Double)] = [
                (0, 523.3 * pitch, 0.16), (0.13, 659.3 * pitch, 0.16), (0.26, 784 * pitch, 0.16), (0.42, 1_046.5 * pitch, 0.9),
            ]
            return samples(1.45) { time, _ in
                var sum = 0.0
                for note in notes where time >= note.start {
                    let age = time - note.start
                    let envelope = min(1, age / 0.025) * (age < note.length ? 1 : exp(-(age - note.length) * 9)) * (1 + 0.04 * sin(2 * .pi * 5.5 * age))
                    for harmonic in 1...5 {
                        sum += sin(2 * .pi * note.frequency * Double(harmonic) * age) / Double(harmonic * harmonic) * envelope
                    }
                }
                return Float(sum * 0.11) * level
            }
        case .rain:
            // Steady natural rainfall (pink-noise bed) + realistic upward-chirping water-drop plinks.
            var rainBP = Biquad()
            rainBP.setBandPass(center: 1_250 * pitch, q: 0.65)
            var output = samples(3.2) { time, _ in
                let swell = Float(min(1, time / 0.55) * min(1, (3.2 - time) / 0.75))
                return rainBP.process(pink() * 1.4 + white() * 0.2) * swell * 0.58 * level
            }
            for _ in 0..<32 {
                let at = Int(noise.next() % UInt64(output.count - 1_600))
                let base = (1_400 + Double(noise.next() % 1_500)) * pitch
                var phase = 0.0
                for offset in 0..<1_400 {
                    let age = Double(offset) / sampleRate
                    let freq = base * (1.0 + 1.15 * min(1, age / 0.014))
                    phase += 2 * .pi * freq / sampleRate
                    output[at + offset] += Float(sin(phase) * exp(-age * 95) * min(1, age / 0.0015)) * 0.11 * level
                }
            }
            return output
        case .lullaby:
            // A music box: a few soft notes falling gently.
            let melody: [(Double, Double)] = [
                (0, 783.99 * pitch), (0.34, 659.26 * pitch), (0.68, 523.25 * pitch), (1.02, 587.33 * pitch), (1.5, 523.25 * pitch),
            ]
            return samples(2.6) { time, _ in
                var sum = 0.0
                for (start, note) in melody where time >= start {
                    let age = time - start
                    sum += (sin(2 * .pi * note * age) + 0.18 * sin(2 * .pi * note * 3 * age)) * exp(-age * 3.2) * min(1, age / 0.004)
                }
                return Float(sum * 0.13) * level
            }
        case .clink:
            // A crisp glass/ceramic clink: bright inharmonic overtones with a sharp tap transient.
            let fundamental = (2_200 + Double(noise.next() % 500)) * pitch
            return samples(0.65) { time, _ in
                let tap = time < 0.005 ? highPass(white()) * Float(1 - time / 0.005) * 0.45 : 0
                let attack = min(1, time / 0.002)
                let ring1 = sin(2 * .pi * fundamental * time) * exp(-time * 8.5)
                let ring2 = 0.55 * sin(2 * .pi * fundamental * 2.76 * time) * exp(-time * 16)
                let ring3 = 0.25 * sin(2 * .pi * fundamental * 5.4 * time) * exp(-time * 28)
                return (tap + Float((ring1 + ring2 + ring3) * attack) * 0.26) * level
            }
        case .siren:
            // A short sweeping alert tone oscillating between two pitches.
            var phase = 0.0
            return samples(1.15) { time, _ in
                let freq = (750 + 210 * sin(2 * .pi * 2.4 * time)) * pitch
                phase += 2 * .pi * freq / sampleRate
                let envelope = min(1, time / 0.04) * min(1, max(0, (1.15 - time) / 0.18))
                return Float((sin(phase) + 0.18 * sin(phase * 2)) * envelope) * 0.24 * level
            }
        case .drumroll:
            // Rapid accelerating snare taps building tension to a peak.
            let hitCount = 16
            var output = [Float](repeating: 0, count: Int(1.1 * sampleRate))
            for hit in 0..<hitCount {
                let frac = Double(hit) / Double(hitCount - 1)
                let startSec = 0.96 * pow(frac, 0.86)
                let startIdx = Int(startSec * sampleRate)
                let gain = Float(0.42 + 0.58 * frac) * level
                let hitLen = Int(0.08 * sampleRate)
                for offset in 0..<hitLen where startIdx + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let snare = highPass(white()) * Float(exp(-age * 110)) * 0.55
                    let body = Float(sin(2 * .pi * 185 * pitch * age) * exp(-age * 45)) * 0.35
                    output[startIdx + offset] += (snare + body) * gain
                }
            }
            return output
        case .arcade:
            // Retro 8-bit rising arpeggio (C5 -> E5 -> G5 -> C6).
            let notes: [(start: Double, freq: Double, length: Double)] = [
                (0.0, 523.25 * pitch, 0.10), (0.095, 659.25 * pitch, 0.10), (0.19, 783.99 * pitch, 0.10), (0.285, 1_046.5 * pitch, 0.42),
            ]
            return samples(0.85) { time, _ in
                var sum = 0.0
                for note in notes where time >= note.start {
                    let age = time - note.start
                    let env = min(1, age / 0.004) * (age < note.length ? 1 : exp(-(age - note.length) * 14))
                    let sine = sin(2 * .pi * note.freq * age)
                    let square = sine >= 0 ? 1.0 : -1.0
                    sum += (0.62 * sine + 0.22 * square) * env
                }
                return Float(sum * 0.24) * level
            }
        case .bell:
            // Rich bronze/wedding bell with strike tone, hum, and shimmering inharmonic partials.
            let fundamental = 587.33 * pitch
            let partials: [(ratio: Double, amp: Double, decay: Double)] = [
                (0.5, 0.35, 1.4), (1.0, 1.0, 2.1), (1.183, 0.55, 2.8), (1.506, 0.42, 3.6), (2.0, 0.48, 4.5), (2.514, 0.25, 6.2),
            ]
            return samples(1.9) { time, _ in
                let strike = time < 0.008 ? highPass(white()) * Float(1 - time / 0.008) * 0.35 : 0
                let attack = min(1, time / 0.003)
                var sum = 0.0
                for partial in partials {
                    sum += partial.amp * sin(2 * .pi * fundamental * partial.ratio * time) * exp(-time * partial.decay)
                }
                return (strike + Float(sum * attack * 0.14)) * level
            }
        case .harp:
            // Ethereal pentatonic harp glissando rising with plucked warmth.
            let notes = [523.25, 587.33, 659.25, 783.99, 880.0, 1_046.5, 1_174.66, 1_318.51, 1_567.98].map { $0 * pitch }
            return samples(1.75) { time, _ in
                var sum = 0.0
                for (index, freq) in notes.enumerated() {
                    let start = Double(index) * 0.055
                    guard time >= start else { continue }
                    let age = time - start
                    let env = min(1, age / 0.004) * exp(-age * 2.8)
                    sum += (sin(2 * .pi * freq * age) + 0.32 * sin(2 * .pi * freq * 2 * age) * exp(-age * 4)) * env
                }
                return Float(sum * 0.085) * level
            }
        case .splash:
            // Cresting ocean wave / water splash: surging pink-noise surf body + aerated spray + bubbling droplets.
            var surfBP = Biquad()
            var output = samples(1.55) { time, index in
                let prog = min(1, time / 1.55)
                if index % 16 == 0 {
                    let center = (240 + 760 * sin(prog * .pi) * exp(-time * 0.7)) * pitch
                    surfBP.setBandPass(center: center, q: 1.1)
                }
                let swell = Float(min(1, time / 0.16) * exp(-max(0, time - 0.16) * 2.2))
                let wash = surfBP.process(pink() * 1.8) * swell * 1.6
                let spray = highPass(white()) * Float(min(1, time / 0.07) * exp(-time * 3.4)) * 0.36
                return (wash + spray) * level
            }
            for _ in 0..<24 {
                let at = Int((0.06 + Double(noise.next() % 950) / 1_000.0) * sampleRate)
                let base = (480 + Double(noise.next() % 900)) * pitch
                var phase = 0.0
                for offset in 0..<1_100 where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let freq = base * (1.0 + 1.45 * min(1, age / 0.015))
                    phase += 2 * .pi * freq / sampleRate
                    output[at + offset] += Float(sin(phase) * exp(-age * 110) * min(1, age / 0.0015)) * 0.12 * level
                }
            }
            return output
        case .fire:
            // Realistic turbulent rocket/flame exhaust roar:
            // Deep aperiodic brown/pink combustion rumble + signature supersonic jet shock-cell crackle!
            var roarLP = Biquad(), jetBP = Biquad()
            jetBP.setBandPass(center: 920 * pitch, q: 0.85)
            let total = Int(1.85 * sampleRate)
            var output = samples(1.85) { time, index in
                if index % 32 == 0 {
                    let cut = (180 + 140 * Double(max(0, min(1, 0.5 + turb(0.0018) * 2.8)))) * pitch
                    roarLP.setLowPass(cutoff: cut, q: 0.8)
                }
                let env = Float(min(1, time / 0.16) * min(1, max(0, (1.85 - time) / 0.45)))
                let surge = max(0.45, min(1.7, 0.95 + turb(0.0022) * 3.6))
                let w = white(), p = pink(), b = brown()
                // Deep low-end combustion thrust
                let rumble = roarLP.process(b * 1.7 + p * 1.1) * surge * 2.2
                // Signature asymmetric rocket/flame shock-cell rasp (hard-clipped high-energy gusts)
                let rawJet = jetBP.process(p * 1.4 + w * 0.55)
                let rasp = (rawJet > 0.18 ? tanhf(rawJet * 3.2) * 1.1 : rawJet * 0.75) * surge * 1.15
                return (rumble + rasp) * env * level
            }
            // Dense stochastic jet-crackle / woody ember snaps embedded in the roar
            for _ in 0..<55 {
                let at = Int(noise.next() % UInt64(max(1, total - 140)))
                let prog = Double(at) / Double(total)
                let env = Float(min(1, prog / 0.12) * min(1, (1 - prog) / 0.25))
                let gain = Float(0.22 + 0.52 * Double(noise.next() % 1_000) / 1_000.0) * env * level
                let microDur = (0.0004 + Double(noise.next() % 40) / 100_000.0) / pitch
                let polarity: Float = (noise.next() & 1) == 0 ? 1 : -1
                for offset in 0..<75 where at + offset < total {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += friedlander(time: age, duration: microDur) * polarity * gain * 0.85
                }
            }
            return trimmed(output, Trim.fire)
        case .ice:
            // Crystalline frost freeze: brittle stress-fracture snaps + cold glassy shimmering overtones.
            let total = Int(1.3 * sampleRate)
            var output = [Float](repeating: 0, count: total)
            for idx in 0..<14 {
                let at = Int((Double(idx) * 0.042 + Double(noise.next() % 35) / 1_000.0) * sampleRate)
                let freq = (2_500 + Double(noise.next() % 2_800)) * pitch
                let grainLen = Int(0.28 * sampleRate)
                var crackBP = Biquad()
                crackBP.setBandPass(center: (4_200 + Double(noise.next() % 2_200)) * pitch, q: 2.6)
                for offset in 0..<grainLen where at + offset < total {
                    let age = Double(offset) / sampleRate
                    let crack = offset < 220 ? crackBP.process(white()) * Float(exp(-age * 280)) * 1.4 : 0
                    let ping = (sin(2 * .pi * freq * age) + 0.42 * sin(2 * .pi * freq * 2.71 * age) + 0.2 * sin(2 * .pi * freq * 4.18 * age))
                        * exp(-age * 15) * min(1, age / 0.0012)
                    output[at + offset] += (crack * 0.45 + Float(ping) * 0.095) * level
                }
            }
            return output
        case .vortex:
            // Deep resonant sci-fi/cosmic warp: sweeping harmonic hum + sub-bass pull.
            var phase1 = 0.0, phase2 = 0.0
            return samples(1.6) { time, _ in
                let prog = min(1, time / 1.6)
                let freq = (95 + 165 * sin(prog * .pi)) * pitch
                phase1 += 2 * .pi * freq / sampleRate
                phase2 += 2 * .pi * (freq * 1.498) / sampleRate
                let env = sin(prog * .pi)
                let whoosh = lowPass(white(), Float(0.03 + 0.1 * env)) * Float(env) * 1.1
                let hum = Float((sin(phase1) * 0.55 + sin(phase2) * 0.25) * env) * 0.38
                return (hum + whoosh) * level
            }
        case .applause:
            // Layered warm crowd clapping wave.
            let snapCut = Float(min(0.75, max(0.2, 0.42 * pitch)))
            var output = [Float](repeating: 0, count: Int(1.8 * sampleRate))
            for _ in 0..<48 {
                let at = Int(noise.next() % UInt64(max(1, output.count - 2_000)))
                let prog = Double(at) / Double(output.count)
                let env = Float(sin(prog * .pi)) * level
                let gain = Float(0.18 + 0.32 * Double(noise.next() % 1000) / 1000) * env
                for offset in 0..<900 where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let snap = highPass(lowPass(white(), snapCut)) * Float(exp(-age * 75))
                    output[at + offset] += snap * gain
                }
            }
            return output
        case .bubblePop:
            // Playful liquid bloop: rapid upward pitch chirp with hollow sine resonance.
            var phase = 0.0
            let startFreq = (320 + Double(noise.next() % 240)) * pitch
            return samples(0.18) { time, _ in
                let freq = startFreq * (1 + 2.6 * min(1, time / 0.08))
                phase += 2 * .pi * freq / sampleRate
                let env = min(1, time / 0.004) * exp(-time * 28)
                return Float(sin(phase) * env) * 0.52 * level
            }
        case .sparklePing:
            // Intimate crystalline glint: pure bell-like star ping with gentle octave halo.
            let freq = (1_760 + Double(noise.next() % 600)) * pitch
            return samples(0.65) { time, _ in
                let env = min(1, time / 0.002) * exp(-time * 7.5)
                let tone = sin(2 * .pi * freq * time) + 0.35 * sin(2 * .pi * freq * 2.0 * time) * exp(-time * 6)
                return Float(tone * env) * 0.22 * level
            }
        case .honk:
            // Playful comic brass/party horn honk with buzzy overtones.
            var phase = 0.0
            let base = 310 * pitch
            return samples(0.42) { time, _ in
                let freq = base * (1 + 0.08 * sin(2 * .pi * 9 * time))
                phase += 2 * .pi * freq / sampleRate
                let env = min(1, time / 0.015) * (time < 0.28 ? 1 : exp(-(time - 0.28) * 18))
                let raw = sin(phase) + 0.65 * sin(phase * 2) + 0.45 * sin(phase * 3) + 0.25 * sin(phase * 4)
                return Float(raw * env) * 0.16 * level
            }
        case .glitch:
            // Digital bit-crushed data cascade: stepped rapid frequency hops.
            var phase = 0.0
            let seedStep = Double(noise.next() % 7)
            return samples(0.55) { time, _ in
                let step = floor(time * 28)
                let freq = (240 + (step.truncatingRemainder(dividingBy: 5) + seedStep) * 190) * pitch
                phase += 2 * .pi * freq / sampleRate
                let env = min(1, time / 0.005) * (1 - time / 0.55)
                let bit = sin(phase) >= 0 ? 0.65 : -0.65
                let tick = highPass(white()) * Float(exp(-time * 18)) * 0.22
                return (Float(bit * env) * 0.24 + tick) * level
            }
        case .gong:
            // Warm meditative singing bowl / temple gong with slow shimmer beating.
            let fundamental = 220 * pitch
            return samples(2.4) { time, _ in
                let attack = min(1, time / 0.04)
                let decay = exp(-time * 1.35)
                let beat = 1 + 0.14 * sin(2 * .pi * 2.2 * time)
                let sum = sin(2 * .pi * fundamental * time) * beat
                    + 0.42 * sin(2 * .pi * fundamental * 2.756 * time) * exp(-time * 2.0)
                    + 0.18 * sin(2 * .pi * fundamental * 5.404 * time) * exp(-time * 3.5)
                return Float(sum * attack * decay) * 0.24 * level
            }
        case .bassDrop:
            // Sub-bass cinematic impact drop (808-style pitch dive + punch).
            var phase = 0.0
            return samples(1.1) { time, _ in
                let freq = (32 + 128 * exp(-time * 9.5)) * pitch
                phase += 2 * .pi * freq / sampleRate
                let attack = min(1, time / 0.004)
                let body = sin(phase) * exp(-time * 3.2) * 0.95
                let punch = time < 0.025 ? lowPass(white(), 0.18) * Float(1 - time / 0.025) * 0.9 : 0
                return (Float(body * attack) + punch) * level
            }
        case .windChime:
            // Delicate bamboo/glass pentatonic wind chimes dancing gently in stereo.
            let notes = [1_318.51, 1_567.98, 1_760.0, 2_093.0, 2_349.32, 2_637.02].map { $0 * pitch }
            var output = [Float](repeating: 0, count: Int(1.85 * sampleRate))
            for _ in 0..<8 {
                let at = Int(noise.next() % UInt64(Int(0.95 * sampleRate)))
                let freq = notes[Int(noise.next() % UInt64(notes.count))]
                let grainLen = Int(0.75 * sampleRate)
                for offset in 0..<grainLen where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let tone = (sin(2 * .pi * freq * age) + 0.25 * sin(2 * .pi * freq * 2.02 * age)) * exp(-age * 5.2) * min(1, age / 0.003)
                    output[at + offset] += Float(tone) * 0.075 * level
                }
            }
            return output
        case .notePluck:
            // Pitched celesta/harp/kalimba note (`pitch = 1.0` -> A4 440Hz) for bespoke melodic motifs.
            let freq = 440.0 * pitch
            return samples(1.05) { time, _ in
                let attack: Double = min(1, time / 0.003)
                let env: Double = exp(-time * 3.8)
                // Harmonics summed left to right, as one expression would (split for the Linux type checker).
                let h1: Double = sin(2 * .pi * freq * time)
                let h2: Double = 0.36 * sin(2 * .pi * freq * 2.0 * time) * exp(-time * 5.5)
                let h3: Double = 0.14 * sin(2 * .pi * freq * 3.0 * time) * exp(-time * 9.0)
                let h4: Double = 0.06 * sin(2 * .pi * freq * 4.02 * time) * exp(-time * 14.0)
                let body = h1 + h2 + h3 + h4
                let pluck: Float = time < 0.006 ? highPass(white()) * Float(1 - time / 0.006) * 0.12 : 0
                return (Float(body * attack * env) * 0.24 + pluck) * level
            }
        case .padSwell:
            // Lush breathing major-fifth + octave harmonic pad swell.
            let root = 220.0 * pitch
            return samples(2.2) { time, _ in
                let prog = min(1, time / 2.2)
                let env = pow(sin(prog * .pi), 1.35)
                let detune = 1 + 0.0035 * sin(2 * .pi * 1.4 * time)
                let sum = sin(2 * .pi * root * time) * 0.45
                    + sin(2 * .pi * root * 1.498 * detune * time) * 0.32
                    + sin(2 * .pi * root * 2.002 * time) * 0.22
                    + sin(2 * .pi * root * 2.5 * time) * 0.1
                return Float(sum * env) * 0.22 * level
            }
        case .kissPop:
            // Playful crisp lip-smack pop with airy breath tail.
            var phase = 0.0
            let base = 520.0 * pitch
            return samples(0.28) { time, _ in
                let freq = base * (1 + 2.8 * exp(-time * 32))
                phase += 2 * .pi * freq / sampleRate
                let pop = sin(phase) * min(1, time / 0.003) * exp(-time * 38) * 0.65
                let air = time > 0.02 ? highPass(white()) * Float(exp(-(time - 0.02) * 18)) * 0.26 : 0
                return (Float(pop) + air) * level
            }
        case .snip:
            // Crisp metallic scissor blades sliding & snapping silk.
            return samples(0.32) { time, _ in
                let slide = time < 0.08 ? highPass(white()) * Float(time / 0.08) * 0.32 : 0
                let snapAge = max(0, time - 0.07)
                let snap = time >= 0.07 ? highPass(white()) * Float(exp(-snapAge * 85)) * 1.25 : 0
                let metal = time >= 0.07
                    ? Float((sin(2 * .pi * 3_400 * pitch * snapAge) + 0.5 * sin(2 * .pi * 5_650 * pitch * snapAge)) * exp(-snapAge * 24)) * 0.24
                    : 0
                return (slide + snap + metal) * level
            }
        case .lockClick:
            // Precision metallic tumbler click + heavy solid latch thump.
            return samples(0.34) { time, _ in
                let click1 = time < 0.025 ? highPass(white()) * Float(exp(-time * 160)) * 0.9 : 0
                let latchAge = max(0, time - 0.055)
                let click2 = time >= 0.055 ? highPass(white()) * Float(exp(-latchAge * 95)) * 1.2 : 0
                let thump = time >= 0.055 ? Float(sin(2 * .pi * 160 * pitch * latchAge) * exp(-latchAge * 32)) * 0.55 : 0
                let ring = time >= 0.055 ? Float(sin(2 * .pi * 2_600 * pitch * latchAge) * exp(-latchAge * 28)) * 0.22 : 0
                return (click1 + click2 + thump + ring) * level
            }
        case .steamHiss:
            // Pressurized kettle/steam jet hiss with sibilant formant sweep.
            let cut = Float(min(0.85, max(0.22, 0.52 * pitch)))
            return samples(0.95) { time, _ in
                let env = Float(min(1, time / 0.06) * exp(-max(0, time - 0.14) * 3.4))
                let jet = highPass(lowPass(white(), cut)) * env * 0.72
                let whistle = Float(sin(2 * .pi * (1_850 * pitch) * time) * Double(env)) * 0.07
                return (jet + whistle) * level
            }
        case .corkPop:
            // Hollow bottle-neck tug followed by resonant wooden "thwop!".
            var phase = 0.0
            return samples(0.36) { time, _ in
                if time < 0.07 {
                    let squeak = Float(sin(2 * .pi * (680 + 420 * time / 0.07) * pitch * time) * (time / 0.07)) * 0.16
                    return squeak * level
                }
                let age = time - 0.07
                let freq = (320 + 780 * exp(-age * 45)) * pitch
                phase += 2 * .pi * freq / sampleRate
                let thwop = Float(sin(phase) * exp(-age * 24)) * 0.9
                let snap = highPass(white()) * Float(exp(-age * 75)) * 0.95
                return (thwop + snap) * level
            }
        case .laughChime:
            // Bubbly rising staccato marimba giggle cascade.
            let notes = [523.25, 659.25, 587.33, 783.99, 698.46, 987.77, 1_046.5].map { $0 * pitch }
            return samples(1.05) { time, _ in
                var sum = 0.0
                for (idx, freq) in notes.enumerated() {
                    let start = Double(idx) * 0.082
                    guard time >= start else { continue }
                    let age = time - start
                    let env = min(1, age / 0.003) * exp(-age * 16)
                    sum += (sin(2 * .pi * freq * age) + 0.25 * sin(2 * .pi * freq * 3.98 * age) * exp(-age * 24)) * env
                }
                return Float(sum * 0.24) * level
            }
        case .roar:
            // Massive turbulent rocket-engine / mythic roar:
            // Heavy brown-noise thrust + sweeping jet-exhaust bandpass + supersonic crackle-rasp (zero synth sine).
            var thrustLP = Biquad(), exhaustBP = Biquad()
            thrustLP.setLowPass(cutoff: 240 * pitch, q: 0.75)
            let total = Int(1.75 * sampleRate)
            var out = samples(1.75) { time, index in
                let prog = min(1, time / 1.75)
                if index % 24 == 0 {
                    // Exhaust spectrum rises as thrust peaks and Doppler shifts upward
                    let center = (360 + 980 * sin(prog * .pi)) * pitch
                    exhaustBP.setBandPass(center: center, q: 0.95)
                }
                let env = Float(pow(sin(prog * .pi), 0.65))
                let surge = max(0.5, min(1.75, 1.0 + turb(0.002) * 3.8))
                let w = white(), p = pink(), b = brown()
                let thrust = tanhf(thrustLP.process(b * 2.2 + p * 1.1) * 1.4) * surge * 1.7
                let jet = exhaustBP.process(p * 1.5 + w * 0.65)
                let crackleRasp = (jet > 0.14 ? tanhf(jet * 3.4) * 1.25 : jet * 0.8) * surge * 1.25
                return (thrust + crackleRasp) * env * level
            }
            // Supersonic rocket shock-cell micro-crackle bursts across peak thrust
            for _ in 0..<64 {
                let at = Int((0.12 + Double(noise.next() % 1_300) / 1_000.0) * sampleRate)
                let gain = Float(0.18 + 0.45 * Double(noise.next() % 1_000) / 1_000.0) * level
                let microDur = (0.0005 + Double(noise.next() % 45) / 100_000.0) / pitch
                let polarity: Float = (noise.next() & 1) == 0 ? 1 : -1
                for offset in 0..<80 where at + offset < total {
                    let age = Double(offset) / sampleRate
                    out[at + offset] += friedlander(time: age, duration: microDur) * polarity * gain * 0.75
                }
            }
            return trimmed(out, Trim.roar)
        case .flutter:
            // Delicate rapid papery wing/page/petal flutters.
            var output = [Float](repeating: 0, count: Int(0.95 * sampleRate))
            let flaps = 7
            for idx in 0..<flaps {
                let startSec = Double(idx) * 0.105 + Double(noise.next() % 20) / 1_000.0
                let startIdx = Int(startSec * sampleRate)
                let len = Int(0.085 * sampleRate)
                let cut = Float(min(0.6, max(0.15, 0.26 * pitch)))
                for offset in 0..<len where startIdx + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let env = Float(sin(min(1, age / 0.085) * .pi)) * (0.65 + 0.35 * Float(idx) / Float(flaps))
                    output[startIdx + offset] += highPass(lowPass(white(), cut)) * env * 0.45 * level
                }
            }
            return output
        case .discoBeat:
            // Punchy 4-on-the-floor kick + crisp hi-hat + funky octave bass pulse.
            let bpm = 122.0
            let beatDur = 60.0 / bpm
            var output = [Float](repeating: 0, count: Int(2.1 * sampleRate))
            for step in 0..<4 {
                let startSec = Double(step) * beatDur
                let startIdx = Int(startSec * sampleRate)
                let len = Int(0.32 * sampleRate)
                var kPhase = 0.0
                for offset in 0..<len where startIdx + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let kFreq = (48 + 115 * exp(-age * 28)) * pitch
                    kPhase += 2 * .pi * kFreq / sampleRate
                    let kick = Float(sin(kPhase) * exp(-age * 11)) * 0.72
                    let hatAge = age - beatDur * 0.5
                    let hat = hatAge >= 0 ? highPass(white()) * Float(exp(-hatAge * 65)) * 0.34 : 0
                    let bassFreq = (step % 2 == 0 ? 110.0 : 146.83) * pitch
                    let bass = Float(sin(2 * .pi * bassFreq * age) * exp(-age * 7.5)) * 0.28
                    output[startIdx + offset] += (kick + hat + bass) * level
                }
            }
            return output
        case .cameraSnap:
            // Crisp theater spotlight relay / camera shutter snap.
            return samples(0.26) { time, _ in
                let click1 = time < 0.018 ? highPass(white()) * Float(exp(-time * 180)) * 1.15 : 0
                let age2 = max(0, time - 0.042)
                let click2 = time >= 0.042 ? highPass(white()) * Float(exp(-age2 * 140)) * 0.85 : 0
                let mech = Float(sin(2 * .pi * 920 * pitch * time) * exp(-time * 42)) * 0.26
                return (click1 + click2 + mech) * level
            }
        case .crystalChoir:
            // Shimmering glass-harmonica triad with ethereal slow beating.
            let root = 880.0 * pitch
            let ratios = [1.0, 1.25, 1.5, 2.0]
            return samples(2.0) { time, _ in
                let prog = min(1, time / 2.0)
                let env = min(1, time / 0.14) * pow(1 - prog, 1.25)
                var sum = 0.0
                for (idx, ratio) in ratios.enumerated() {
                    let beat = 1 + 0.12 * sin(2 * .pi * (1.8 + Double(idx) * 0.6) * time)
                    sum += sin(2 * .pi * root * ratio * time) * beat / (1 + Double(idx) * 0.35)
                }
                return Float(sum * env) * 0.14 * level
            }
        }
    }
}
