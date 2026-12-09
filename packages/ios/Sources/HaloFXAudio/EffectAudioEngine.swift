#if os(iOS)
import AVFoundation
import QuartzCore
import HaloFXCore
import Foundation

/// The engine's audio: the sound of a show, synthesised from its script's cues (no bundled audio): booms with a
/// low thump and a rolling tail, crackle, rocket hiss and whistle, firecracker pops, confetti poppers, chimes, heartbeats,
/// meteor rushes, wind, a hug's warm hum, thunder, fizz, claps, boings, fanfares, rain and a lullaby, panned to where they happen and given a little room echo. Rendered once, off the main thread, before the show starts, then played by one
/// `AVAudioPlayerNode` started together with the picture and the haptics.
///
/// It is polite: the `.ambient` category follows the Ring/Silent switch and mixes with other audio, and nothing plays while
/// another app's audio or Halo's own voice, video or recording session is active.
@MainActor
package final class EffectAudioEngine {
    package nonisolated static let sampleRate = 44_100.0

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    /// Interaction sounds, on their own node so they never queue behind the show's buffer. Attached on first use.
    private var live: AVAudioPlayerNode?
    private let format: AVAudioFormat
    private let space: EffectScript.AcousticSpace
    private var observers: [any NSObjectProtocol] = []
    /// Called once if the system takes the sound away (interruption, route change, engine reset). The show plays on silently.
    package var onStopped: (() -> Void)?
    package private(set) var isStopped = false

    /// Ready to `play(atHost:)`, or nil when sound shouldn't or can't play now. `gain` (0…1) is the resolved volume.
    package init?(script: EffectScript, gain: Double = 1) async {
        let session = AVAudioSession.sharedInstance()
        guard !session.isOtherAudioPlaying, session.category == .soloAmbient || session.category == .ambient else { return nil }
        do { try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers]) } catch { return nil }
        let cues = script.cues, duration = script.duration, space = script.acousticSpace
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 2) else { return nil }
        self.format = format
        self.space = space
        let channels = await Self.renderOffMain(cues, duration: duration, space: space)
        guard let buffer = Self.buffer(channels, format: format) else { return nil }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = Float(min(max(gain, 0), 1))
        guard start(buffer) else { return nil }
        observe(session)
    }

    private static func buffer(_ channels: Channels, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(channels.left.count)),
              let data = buffer.floatChannelData
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(channels.left.count)
        for (index, samples) in [channels.left, channels.right].enumerated() {
            samples.withUnsafeBufferPointer { source in
                if let base = source.baseAddress { data[index].update(from: base, count: source.count) }
            }
        }
        return buffer
    }

    /// Queues the whole show and starts the engine (synchronous, so the buffer is queued before `play`).
    private func start(_ buffer: AVAudioPCMBuffer) -> Bool {
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        do { try engine.start() } catch { return false }
        return true
    }

    /// The system can take the sound away at any moment: a call, Siri, an alarm, AirPods out, a media-services reset. The
    /// show's sound then stops for good (no resume: a show is a few seconds long), and the picture and haptics carry on.
    private func observe(_ session: AVAudioSession) {
        let center = NotificationCenter.default
        let stop: @Sendable (Notification) -> Void = { [weak self] _ in Task { @MainActor in self?.systemStopped() } }
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: nil, using: stop),
            center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: nil, using: stop),
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil, using: stop),
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: nil) { note in
                let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                guard raw.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:)) == .oldDeviceUnavailable else { return }
                stop(note)
            },
        ]
    }

    private func systemStopped() {
        guard !isStopped else { return }
        stop()
        onStopped?()
    }

    /// Starts so the first sample reaches the speaker at host time `host` (the experience clock's start): the output
    /// latency is taken off, so sound lines up with the picture rather than trailing it.
    package func play(atHost host: Double) {
        guard !isStopped else { return }
        let latency = AVAudioSession.sharedInstance().outputLatency
        let when = host - latency
        if when > CACurrentMediaTime() + 0.002 {
            player.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: when)))
        } else {
            player.play()
        }
    }

    /// Starts now (callers without a shared experience clock, such as the lucky wheel).
    package func play() { play(atHost: CACurrentMediaTime()) }

    package func pause() {
        player.pause()
        live?.pause()
    }

    package func resume() {
        guard !isStopped else { return }
        player.play()
        live?.play()
    }

    /// The resolved volume changed mid-show.
    package func setGain(_ gain: Double) { engine.mainMixerNode.outputVolume = Float(min(max(gain, 0), 1)) }

    /// An interaction's sound, now: rendered off the main thread (one voice, a few ms) and played on its own node.
    package func playLive(_ cue: EffectScript.Cue) async {
        guard !isStopped else { return }
        let space = space, format = format
        let channels = await Self.renderOffMain([cue], duration: 0.6, space: space)
        guard !isStopped, let buffer = Self.buffer(channels, format: format) else { return }
        let node: AVAudioPlayerNode
        if let live {
            node = live
        } else {
            node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            live = node
        }
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        node.play()
    }

    package func stop() {
        isStopped = true
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        player.stop()
        live?.stop()
        engine.stop()
    }

    // MARK: Synthesis

    package struct Channels: Sendable { package var left: [Float]; package var right: [Float] }

    /// A few milliseconds of arithmetic, kept off the main thread.
    @concurrent nonisolated private static func renderOffMain(_ cues: [EffectScript.Cue], duration: Double,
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

    nonisolated private static func voice(_ cue: EffectScript.Cue, noise: inout SplitMix) -> [Float] {
        let level = Float(cue.intensity)
        let pitch = max(0.25, min(4.0, cue.pitch))
        func white() -> Float { Float(Double(noise.next() >> 11) / Double(UInt64(1) << 53)) * 2 - 1 }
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
            var phase = 0.0
            let lpScale = Float(min(1.8, max(0.5, pitch)))
            return samples(1.8) { time, _ in
                phase += 2 * .pi * ((38 + 34 * exp(-time * 5)) * pitch) / sampleRate
                let thump = Float(sin(phase) * exp(-time * 5.5)) * 0.9
                let rumble = lowPass(white(), Float(0.02 + 0.2 * exp(-time * 6)) * lpScale) * Float(exp(-time * 2.6)) * 3.2
                let crack = time < 0.03 ? white() * Float(1 - time / 0.03) * 0.6 : 0
                let attack = Float(min(1, time / 0.004))
                return (thump + rumble + crack) * attack * level
            }
        case .bang:
            var phase = 0.0
            let lpScale = Float(min(1.8, max(0.5, pitch)))
            return samples(1.2) { time, _ in
                phase += 2 * .pi * ((60 + 40 * exp(-time * 8)) * pitch) / sampleRate
                let thump = Float(sin(phase) * exp(-time * 7)) * 0.8
                let snap = highPass(white()) * Float(exp(-time * 38)) * 1.4
                let tail = lowPass(white(), 0.08 * lpScale) * Float(exp(-time * 4)) * 1.6
                return (thump + snap + tail) * level
            }
        case .pop:
            var phase = 0.0
            let tone = (1_400 + Double(noise.next() % 900)) * pitch
            let bodyCut = Float(min(0.6, max(0.08, 0.25 * pitch)))
            return samples(0.22) { time, _ in
                phase += 2 * .pi * tone / sampleRate
                let snap = highPass(white()) * Float(exp(-time * 70)) * 1.3
                let body = lowPass(white(), bodyCut) * Float(exp(-time * 22)) * 0.9
                let ring = Float(sin(phase) * exp(-time * 90)) * 0.32
                return (snap + body + ring) * level
            }
        case .crackle:
            var output = [Float](repeating: 0, count: Int(0.9 * sampleRate))
            let decayDiv = max(8.0, 18.0 / pitch)
            for _ in 0..<70 {
                let at = Int(Double(noise.next() % UInt64(output.count - 200)))
                let loudness = Float(0.15 + 0.5 * Double(noise.next() % 1000) / 1000) * level
                let length = 40 + Int(noise.next() % 90)
                for offset in 0..<length {
                    output[at + offset] += highPass(white()) * loudness * Float(exp(-Double(offset) / decayDiv))
                }
            }
            return output
        case .launch:
            let cut = Float(min(0.75, max(0.12, 0.35 * pitch)))
            return samples(0.8) { time, _ in
                let swell = Float(min(1, time / 0.08) * exp(-time * 2.8))
                let hiss = highPass(lowPass(white(), cut)) * swell * 0.45
                let thump = time < 0.06 ? lowPass(white(), 0.05) * Float(1 - time / 0.06) * 2 : 0
                return (hiss + thump) * level
            }
        case .whistle:
            var phase = 0.0
            let lowNote = (1_200 + Double(noise.next() % 500)) * pitch
            return samples(0.75) { time, _ in
                let frequency = lowNote + 1_500 * pitch * time / 0.75 + 40 * sin(2 * .pi * 18 * time)
                phase += 2 * .pi * frequency / sampleRate
                let envelope = Float(min(1, time / 0.05) * min(1, (0.75 - time) / 0.1))
                return (Float(sin(phase)) * 0.2 + highPass(white()) * 0.05) * envelope * level
            }
        case .cannon:
            var phase = 0.0
            return samples(0.9) { time, _ in
                phase += 2 * .pi * ((180 * exp(-time * 20) + 70) * pitch) / sampleRate
                let pop = Float(sin(phase) * exp(-time * 25)) * 0.8 + highPass(white()) * Float(exp(-time * 45)) * 0.9
                let rustle = highPass(white()) * Float(min(1, time / 0.05) * exp(-time * 4.5)) * 0.22
                return (pop + rustle) * level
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
            // Air rushing past: band-limited noise whose brightness rises then falls.
            let brightScale = min(1.8, max(0.45, pitch))
            return samples(0.7) { time, _ in
                let swell = Float(min(1, time / 0.12) * exp(-max(0, time - 0.12) * 5))
                let bright = Float((0.05 + 0.35 * sin(min(time / 0.7, 1) * .pi)) * brightScale)
                return highPass(lowPass(white(), bright)) * swell * 0.55 * level
            }
        case .breeze:
            // A soft wind: low-passed noise breathing in and out.
            let rate = 0.6 + Double(noise.next() % 100) / 200
            let cut = Float(min(0.14, max(0.012, 0.03 * pitch)))
            return samples(2.6) { time, _ in
                let breath = Float((0.55 + 0.45 * sin(2 * .pi * rate * time)) * min(1, time / 0.5) * min(1, (2.6 - time) / 0.6))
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
            // A sharp crack, then a deep rumble that rolls unevenly away.
            let roll = 2.5 + Double(noise.next() % 100) / 50
            let cut = Float(min(0.05, max(0.008, 0.018 * pitch)))
            return samples(2.4) { time, _ in
                let crack = highPass(white()) * Float(exp(-time * 22)) * 0.7
                let rolling = 0.65 + 0.35 * sin(2 * .pi * roll * time) * sin(2 * .pi * 1.1 * time)
                let rumble = lowPass(white(), cut) * Float(min(1, time / 0.06) * exp(-time * 1.3) * rolling) * 4.2
                return (crack + rumble) * level
            }
        case .zap:
            // An electric crack with a short mains buzz.
            return samples(0.3) { time, _ in
                let crack = highPass(white()) * Float(exp(-time * 26)) * 1.1
                let buzz = Float(sin(2 * .pi * 110 * pitch * time) > 0 ? 1 : -1) * Float(exp(-time * 14)) * 0.14
                return (crack + buzz) * level
            }
        case .fizz:
            // Dozens of tiny bubbles popping: short sine blips that rise in pitch.
            var output = [Float](repeating: 0, count: Int(2.4 * sampleRate))
            for _ in 0..<60 {
                let at = Int(noise.next() % UInt64(output.count - Int(0.05 * sampleRate)))
                let note = (700 + Double(noise.next() % 1_500)) * pitch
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
            // Steady rain: soft hiss with a few nearby drips, fading in and out.
            let cut = Float(min(0.65, max(0.15, 0.35 * pitch)))
            var output = samples(3.2) { time, _ in
                let swell = Float(min(1, time / 0.6) * min(1, (3.2 - time) / 0.8))
                return lowPass(highPass(white()), cut) * swell * 0.32 * level
            }
            for _ in 0..<26 {
                let at = Int(noise.next() % UInt64(output.count - 2_000))
                let note = (1_800 + Double(noise.next() % 1_600)) * pitch
                for offset in 0..<1_800 {
                    let age = Double(offset) / sampleRate
                    output[at + offset] += Float(sin(2 * .pi * note * age) * exp(-age * 70)) * 0.08 * level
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
            // Cresting water wave and sparkling foam wash.
            let washScale = min(1.8, max(0.5, pitch))
            return samples(1.5) { time, _ in
                let swell = Float(min(1, time / 0.18) * exp(-max(0, time - 0.18) * 2.4))
                let wash = lowPass(white(), Float((0.06 + 0.22 * exp(-time * 2.5)) * washScale)) * swell * 1.4
                let spray = highPass(white()) * Float(min(1, time / 0.08) * exp(-time * 3.8)) * 0.38
                return (wash + spray) * level
            }
        case .fire:
            // Warm hearth roar + organic ember crackles.
            let roarCut = Float(min(0.12, max(0.02, 0.045 * pitch)))
            var output = samples(1.6) { time, _ in
                let env = Float(min(1, time / 0.2) * min(1, max(0, (1.6 - time) / 0.45)))
                let roar = lowPass(white(), roarCut) * env * 1.8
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
                let attack = min(1, time / 0.003)
                let env = exp(-time * 3.8)
                let body = sin(2 * .pi * freq * time)
                    + 0.36 * sin(2 * .pi * freq * 2.0 * time) * exp(-time * 5.5)
                    + 0.14 * sin(2 * .pi * freq * 3.0 * time) * exp(-time * 9.0)
                    + 0.06 * sin(2 * .pi * freq * 4.02 * time) * exp(-time * 14.0)
                let pluck = time < 0.006 ? highPass(white()) * Float(1 - time / 0.006) * 0.12 : 0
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
            // Deep mythic dragon/phoenix breath roar with sub-harmonic growl.
            var phase = 0.0
            return samples(1.55) { time, _ in
                let prog = min(1, time / 1.55)
                let env = pow(sin(prog * .pi), 0.7)
                let freq = (78 + 46 * sin(prog * .pi) + 12 * sin(2 * .pi * 22 * time)) * pitch
                phase += 2 * .pi * freq / sampleRate
                let growl = (sin(phase) + 0.55 * sin(phase * 1.5) + 0.35 * sin(phase * 2.02)) * 0.28
                let breath = lowPass(white(), Float(0.08 + 0.16 * env)) * Float(env) * 1.6
                return (Float(growl * env) + breath) * level
            }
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
#endif
