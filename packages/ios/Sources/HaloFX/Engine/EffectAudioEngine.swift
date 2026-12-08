#if os(iOS)
import AVFoundation
import Foundation

/// The engine's audio: the sound of a show, synthesised from its script's cues (no bundled audio): booms with a
/// low thump and a rolling tail, crackle, rocket hiss and whistle, firecracker pops, confetti poppers, chimes, heartbeats,
/// meteor rushes, wind, a hug's warm hum, thunder, fizz, claps, boings, fanfares, rain and a lullaby, panned to where they happen and given a little room echo. Rendered once, off the main thread, before the show starts, then played by one
/// `AVAudioPlayerNode` started together with the picture and the haptics.
///
/// It is polite: the `.ambient` category follows the Ring/Silent switch and mixes with other audio, and nothing plays while
/// another app's audio or Halo's own voice, video or recording session is active.
@MainActor
final class EffectAudioEngine {
    nonisolated static let sampleRate = 44_100.0

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()

    /// Ready to `play()`, or nil when sound shouldn't or can't play now.
    init?(script: EffectScript) async {
        let session = AVAudioSession.sharedInstance()
        guard !session.isOtherAudioPlaying, session.category == .soloAmbient || session.category == .ambient else { return nil }
        do { try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers]) } catch { return nil }
        let cues = script.cues, duration = script.duration
        let channels = await Self.renderOffMain(cues, duration: duration)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(channels.left.count)),
              let data = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(channels.left.count)
        for (index, samples) in [channels.left, channels.right].enumerated() {
            samples.withUnsafeBufferPointer { source in
                if let base = source.baseAddress { data[index].update(from: base, count: source.count) }
            }
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        guard start(buffer) else { return nil }
    }

    /// Queues the whole show and starts the engine (synchronous, so the buffer is queued before `play()`).
    private func start(_ buffer: AVAudioPCMBuffer) -> Bool {
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        do { try engine.start() } catch { return false }
        return true
    }

    func play() { player.play() }

    func stop() {
        player.stop()
        engine.stop()
    }

    // MARK: Synthesis

    struct Channels: Sendable { var left: [Float]; var right: [Float] }

    /// A few milliseconds of arithmetic, kept off the main thread.
    @concurrent nonisolated private static func renderOffMain(_ cues: [EffectScript.Cue], duration: Double) async -> Channels {
        render(cues, duration: duration)
    }

    nonisolated static func render(_ cues: [EffectScript.Cue], duration: Double) -> Channels {
        let frames = Int((duration + 0.4) * sampleRate)
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for cue in cues {
            var noise = SplitMix(seed: cue.variation)
            let voice = Self.voice(cue, noise: &noise)
            let start = Int(cue.time * sampleRate)
            let angle = (cue.pan * 0.7 + 1) * .pi / 4
            let gainLeft = Float(cos(angle)), gainRight = Float(sin(angle))
            for index in voice.indices where start + index < frames {
                left[start + index] += voice[index] * gainLeft
                right[start + index] += voice[index] * gainRight
            }
        }
        echo(&left, delays: [0.093, 0.151, 0.237], gains: [0.22, 0.15, 0.09])
        echo(&right, delays: [0.107, 0.173, 0.211], gains: [0.22, 0.15, 0.09])
        for index in 0..<frames {
            left[index] = tanhf(left[index] * 1.1) * 0.8
            right[index] = tanhf(right[index] * 1.1) * 0.8
        }
        return Channels(left: left, right: right)
    }

    /// A few soft, low-passed reflections: the "outdoors at night" tail that makes booms sound far away.
    nonisolated private static func echo(_ samples: inout [Float], delays: [Double], gains: [Float]) {
        let dry = samples
        for (delay, gain) in zip(delays, gains) {
            let offset = Int(delay * sampleRate)
            var smooth: Float = 0
            for index in offset..<samples.count {
                smooth += 0.25 * (dry[index - offset] - smooth)
                samples[index] += smooth * gain
            }
        }
    }

    nonisolated private static func voice(_ cue: EffectScript.Cue, noise: inout SplitMix) -> [Float] {
        let level = Float(cue.intensity)
        let pitch = max(0.4, min(2.4, cue.pitch))
        func white() -> Float { Float(Double(noise.next() >> 11) / Double(UInt64(1) << 53)) * 2 - 1 }
        func samples(_ seconds: Double, _ body: (Double, Int) -> Float) -> [Float] {
            (0..<Int(seconds * sampleRate)).map { body(Double($0) / sampleRate, $0) }
        }
        var low: Float = 0, high: Float = 0, previous: Float = 0
        func lowPass(_ input: Float, _ amount: Float) -> Float { low += amount * (input - low); return low }
        func highPass(_ input: Float) -> Float { high = 0.92 * (high + input - previous); previous = input; return high }

        switch cue.kind {
        case .boom:
            var phase = 0.0
            return samples(1.8) { time, _ in
                phase += 2 * .pi * (38 + 34 * exp(-time * 5)) / sampleRate
                let thump = Float(sin(phase) * exp(-time * 5.5)) * 0.9
                let rumble = lowPass(white(), Float(0.02 + 0.2 * exp(-time * 6))) * Float(exp(-time * 2.6)) * 3.2
                let crack = time < 0.03 ? white() * Float(1 - time / 0.03) * 0.6 : 0
                let attack = Float(min(1, time / 0.004))
                return (thump + rumble + crack) * attack * level
            }
        case .bang:
            var phase = 0.0
            return samples(1.2) { time, _ in
                phase += 2 * .pi * (60 + 40 * exp(-time * 8)) / sampleRate
                let thump = Float(sin(phase) * exp(-time * 7)) * 0.8
                let snap = highPass(white()) * Float(exp(-time * 38)) * 1.4
                let tail = lowPass(white(), 0.08) * Float(exp(-time * 4)) * 1.6
                return (thump + snap + tail) * level
            }
        case .pop:
            var phase = 0.0
            let tone = 1_400 + Double(noise.next() % 900)
            return samples(0.22) { time, _ in
                phase += 2 * .pi * tone / sampleRate
                let snap = highPass(white()) * Float(exp(-time * 70)) * 1.3
                let body = lowPass(white(), 0.25) * Float(exp(-time * 22)) * 0.9
                let ring = Float(sin(phase) * exp(-time * 90)) * 0.25
                return (snap + body + ring) * level
            }
        case .crackle:
            var output = [Float](repeating: 0, count: Int(0.9 * sampleRate))
            for _ in 0..<70 {
                let at = Int(Double(noise.next() % UInt64(output.count - 200)))
                let loudness = Float(0.15 + 0.5 * Double(noise.next() % 1000) / 1000) * level
                let length = 40 + Int(noise.next() % 90)
                for offset in 0..<length {
                    output[at + offset] += highPass(white()) * loudness * Float(exp(-Double(offset) / 18))
                }
            }
            return output
        case .launch:
            return samples(0.8) { time, _ in
                let swell = Float(min(1, time / 0.08) * exp(-time * 2.8))
                let hiss = highPass(lowPass(white(), 0.35)) * swell * 0.45
                let thump = time < 0.06 ? lowPass(white(), 0.05) * Float(1 - time / 0.06) * 2 : 0
                return (hiss + thump) * level
            }
        case .whistle:
            var phase = 0.0
            let lowNote = 1_200 + Double(noise.next() % 500)
            return samples(0.75) { time, _ in
                let frequency = lowNote + 1_500 * time / 0.75 + 40 * sin(2 * .pi * 18 * time)
                phase += 2 * .pi * frequency / sampleRate
                let envelope = Float(min(1, time / 0.05) * min(1, (0.75 - time) / 0.1))
                return (Float(sin(phase)) * 0.2 + highPass(white()) * 0.05) * envelope * level
            }
        case .cannon:
            var phase = 0.0
            return samples(0.9) { time, _ in
                phase += 2 * .pi * (180 * exp(-time * 20) + 70) / sampleRate
                let pop = Float(sin(phase) * exp(-time * 25)) * 0.8 + highPass(white()) * Float(exp(-time * 45)) * 0.9
                let rustle = highPass(white()) * Float(min(1, time / 0.05) * exp(-time * 4.5)) * 0.22
                return (pop + rustle) * level
            }
        case .chime:
            let notes = [1_046.5, 1_318.5, 1_568.0, 2_093.0]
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
                let note = 2_000 + Double(noise.next() % 2_400)
                for offset in 0..<Int(0.35 * sampleRate) where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += Float(sin(2 * .pi * note * age) * exp(-age * 12) * min(1, age / 0.002)) * 0.06 * level
                }
            }
            return output
        case .swoosh:
            // Air rushing past: band-limited noise whose brightness rises then falls.
            return samples(0.7) { time, _ in
                let swell = Float(min(1, time / 0.12) * exp(-max(0, time - 0.12) * 5))
                let bright = Float(0.05 + 0.35 * sin(min(time / 0.7, 1) * .pi))
                return highPass(lowPass(white(), bright)) * swell * 0.55 * level
            }
        case .breeze:
            // A soft wind: low-passed noise breathing in and out.
            let rate = 0.6 + Double(noise.next() % 100) / 200
            return samples(2.6) { time, _ in
                let breath = Float((0.55 + 0.45 * sin(2 * .pi * rate * time)) * min(1, time / 0.5) * min(1, (2.6 - time) / 0.6))
                return lowPass(white(), 0.03) * breath * 1.4 * level
            }
        case .squeeze:
            // A warm, low hum that swells and lets go, like a long exhale.
            var root = 0.0, fifth = 0.0
            return samples(0.8) { time, _ in
                root += 2 * .pi * 130 / sampleRate
                fifth += 2 * .pi * 195 / sampleRate
                let envelope = sin(min(time / 0.8, 1) * .pi)
                return Float((sin(root) * 0.6 + sin(fifth) * 0.3) * envelope * envelope) * 0.5 * level
            }
        case .heartbeat:
            var phase = 0.0
            return samples(0.35) { time, _ in
                phase += 2 * .pi * (58 - 14 * time) / sampleRate
                let envelope = min(1, time / 0.012) * exp(-time * 16)
                return Float(sin(phase) * envelope) * 1.1 * level + lowPass(white(), 0.02) * Float(envelope) * 0.6 * level
            }
        case .thunder:
            // A sharp crack, then a deep rumble that rolls unevenly away.
            let roll = 2.5 + Double(noise.next() % 100) / 50
            return samples(2.4) { time, _ in
                let crack = highPass(white()) * Float(exp(-time * 22)) * 0.7
                let rolling = 0.65 + 0.35 * sin(2 * .pi * roll * time) * sin(2 * .pi * 1.1 * time)
                let rumble = lowPass(white(), 0.018) * Float(min(1, time / 0.06) * exp(-time * 1.3) * rolling) * 4.2
                return (crack + rumble) * level
            }
        case .zap:
            // An electric crack with a short mains buzz.
            return samples(0.3) { time, _ in
                let crack = highPass(white()) * Float(exp(-time * 26)) * 1.1
                let buzz = Float(sin(2 * .pi * 110 * time) > 0 ? 1 : -1) * Float(exp(-time * 14)) * 0.12
                return (crack + buzz) * level
            }
        case .fizz:
            // Dozens of tiny bubbles popping: short sine blips that rise in pitch.
            var output = [Float](repeating: 0, count: Int(2.4 * sampleRate))
            for _ in 0..<60 {
                let at = Int(noise.next() % UInt64(output.count - Int(0.05 * sampleRate)))
                let note = 700 + Double(noise.next() % 1_500)
                let fade = 1 - Double(at) / Double(output.count)
                for offset in 0..<Int(0.04 * sampleRate) {
                    let age = Double(offset) / sampleRate
                    let blip = sin(2 * .pi * note * (1 + age * 6) * age) * exp(-age * 90) * min(1, age / 0.001)
                    output[at + offset] += Float(blip * fade) * 0.16 * level
                }
            }
            return output
        case .clap:
            // Two hands meeting: three quick bursts of bright noise and a short body.
            let bursts = [0.0, 0.009, 0.019]
            return samples(0.35) { time, _ in
                let crack = bursts.reduce(0.0) { sum, start in time >= start ? sum + exp(-(time - start) * 130) : sum }
                let body = lowPass(white(), 0.2) * Float(exp(-time * 20)) * 0.5
                return (highPass(white()) * Float(crack) * 1.2 + body) * level
            }
        case .boing:
            // A cartoon spring: a sliding, wobbling tone.
            var phase = 0.0
            let base = 130 + Double(noise.next() % 80)
            return samples(0.5) { time, _ in
                let frequency = base + 170 * (1 - exp(-time * 12)) + 35 * sin(2 * .pi * 15 * time) * exp(-time * 4)
                phase += 2 * .pi * frequency / sampleRate
                let envelope = min(1, time / 0.006) * exp(-time * 5.5)
                return Float((sin(phase) + 0.25 * sin(phase * 2)) * envelope) * 0.45 * level
            }
        case .fanfare:
            // A short brass call up a major chord, the last note held.
            let notes: [(start: Double, frequency: Double, length: Double)] = [(0, 523.3, 0.16), (0.13, 659.3, 0.16), (0.26, 784, 0.16), (0.42, 1_046.5, 0.9)]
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
            // Steady rain: soft hiss with a few nearby drips, fading in and out.
            var output = samples(3.2) { time, _ in
                let swell = Float(min(1, time / 0.6) * min(1, (3.2 - time) / 0.8))
                return lowPass(highPass(white()), 0.35) * swell * 0.32 * level
            }
            for _ in 0..<26 {
                let at = Int(noise.next() % UInt64(output.count - 2_000))
                let note = 1_800 + Double(noise.next() % 1_600)
                for offset in 0..<1_800 {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += Float(sin(2 * .pi * note * age) * exp(-age * 70)) * 0.08 * level
                }
            }
            return output
        case .lullaby:
            // A music box: a few soft notes falling gently.
            let melody: [(Double, Double)] = [(0, 783.99), (0.34, 659.26), (0.68, 523.25), (1.02, 587.33), (1.5, 523.25)]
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
            let fundamental = 2_200 + Double(noise.next() % 500)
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
                let freq = 750 + 210 * sin(2 * .pi * 2.4 * time)
                phase += 2 * .pi * freq / sampleRate
                let envelope = min(1, time / 0.04) * min(1, max(0, (1.15 - time) / 0.18))
                return Float((sin(phase) + 0.18 * sin(phase * 2)) * envelope) * 0.24 * level
            }
        case .drumroll:
            // Rapid accelerating snare taps building tension to a peak.
            let hitCount = 14
            var output = [Float](repeating: 0, count: Int(1.1 * sampleRate))
            for hit in 0..<hitCount {
                let frac = Double(hit) / Double(hitCount - 1)
                let startSec = 0.96 * pow(frac, 0.88)
                let startIdx = Int(startSec * sampleRate)
                let gain = Float(0.45 + 0.55 * frac) * level
                let hitLen = Int(0.08 * sampleRate)
                for offset in 0..<hitLen where startIdx + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let snare = highPass(white()) * Float(exp(-age * 110)) * 0.55
                    let body = Float(sin(2 * .pi * 185 * age) * exp(-age * 45)) * 0.35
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
            // Cresting water wave and sparkling foam wash.
            return samples(1.5) { time, _ in
                let swell = Float(min(1, time / 0.18) * exp(-max(0, time - 0.18) * 2.4))
                let wash = lowPass(white(), Float(0.06 + 0.22 * exp(-time * 2.5))) * swell * 1.4
                let spray = highPass(white()) * Float(min(1, time / 0.08) * exp(-time * 3.8)) * 0.38
                return (wash + spray) * level
            }
        case .fire:
            // Warm hearth roar + organic ember crackles.
            var output = samples(1.6) { time, _ in
                let env = Float(min(1, time / 0.2) * min(1, max(0, (1.6 - time) / 0.45)))
                let roar = lowPass(white(), 0.045) * env * 1.8
                return roar * level
            }
            for _ in 0..<28 {
                let at = Int(noise.next() % UInt64(max(1, output.count - 300)))
                let gain = Float(0.2 + 0.45 * Double(noise.next() % 1000) / 1000) * level
                for offset in 0..<110 where at + offset < output.count {
                    output[at + offset] += highPass(white()) * gain * Float(exp(-Double(offset) / 16))
                }
            }
            return output
        case .ice:
            // Crystalline frost freeze: glassy high-frequency pings + brittle shimmer.
            var output = [Float](repeating: 0, count: Int(1.25 * sampleRate))
            for idx in 0..<12 {
                let at = Int((Double(idx) * 0.045 + Double(noise.next() % 40) / 1000.0) * sampleRate)
                let freq = (2_400 + Double(noise.next() % 2_600)) * pitch
                let grainLen = Int(0.28 * sampleRate)
                for offset in 0..<grainLen where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let ping = (sin(2 * .pi * freq * age) + 0.4 * sin(2 * .pi * freq * 2.71 * age)) * exp(-age * 16) * min(1, age / 0.0015)
                    output[at + offset] += Float(ping) * 0.09 * level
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
            var output = [Float](repeating: 0, count: Int(1.8 * sampleRate))
            for _ in 0..<48 {
                let at = Int(noise.next() % UInt64(max(1, output.count - 2_000)))
                let prog = Double(at) / Double(output.count)
                let env = Float(sin(prog * .pi)) * level
                let gain = Float(0.18 + 0.32 * Double(noise.next() % 1000) / 1000) * env
                for offset in 0..<900 where at + offset < output.count {
                    let age = Double(offset) / sampleRate
                    let snap = highPass(lowPass(white(), 0.42)) * Float(exp(-age * 75))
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
        }
    }
}
#endif
