import Accelerate
import AVFoundation
import SwiftUI

/// `-mic-timing`: when does a scheduled sound really leave the speaker? Short chirps are scheduled the way the sound engine schedules a
/// show and heard by the phone's own microphone.
///
/// Privacy: nothing is recorded before a person taps Start and allows the microphone. It is on only while a batch of about four
/// seconds plays. The audio stays in memory, is never written or sent, and is zeroed as soon as the batch's timings are out.
struct MicTimingView: View {
    @State private var status = "Speaker timing test.\n\nThe microphone listens to about 90 seconds of chirps and silence. No audio is saved or sent; only timings are kept.\n\nMake sure the room is quiet and nobody is talking, put the phone down, then tap Start."
    @State private var running = false

    var body: some View {
        VStack(spacing: 32) {
            Text(status).multilineTextAlignment(.center).foregroundStyle(.white)
            if !running {
                Button("Start") { running = true; Task { await run() } }.buttonStyle(.borderedProminent).font(.title2)
            }
        }
        .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            AcceptanceView.emit("MIC", ["state": "waiting", "permission": "\(AVAudioApplication.shared.recordPermission.rawValue)"])
        }
    }

    private struct Slot { let t: Double; let late: Double; let silent: Bool }

    private func run() async {
        guard await AVAudioApplication.requestRecordPermission() else {
            status = "Microphone not allowed. Nothing was recorded."
            AcceptanceView.emit("MIC", ["state": "denied"]); print("HALO_ACCEPT_DONE")
            return
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers]); try? session.setActive(true)
        let ambient: [String: Any] = ["outputLatencyMs": session.outputLatency * 1000, "ioBufferMs": session.ioBufferDuration * 1000, "rate": session.sampleRate]
        AcceptanceView.emit("MIC", ["state": "ambient"].merging(ambient) { a, _ in a })
        var results: [[String: Any]] = []
        for (name, mode) in [("default", AVAudioSession.Mode.default), ("measurement", .measurement)] {
            do {
                try session.setCategory(.playAndRecord, mode: mode, options: [.defaultToSpeaker, .mixWithOthers])
                try session.setActive(true)
            } catch { AcceptanceView.emit("MIC", ["state": "session failed", "mode": name, "error": "\(error)"]); continue }
            for batch in 0..<8 {
                status = "Quiet, please.\n\(name) \(batch + 1) of 8"
                try? await Task.sleep(for: .milliseconds(150))
                let rows = await measure(batch: batch, session: session)
                for row in rows { results.append(row.merging(["mode": name, "batch": batch]) { a, _ in a }) }
            }
            AcceptanceView.emit("MIC", ["state": "mode done", "mode": name, "outputLatencyMs": session.outputLatency * 1000, "inputLatencyMs": session.inputLatency * 1000,
                                        "ioBufferMs": session.ioBufferDuration * 1000, "rate": session.sampleRate, "volume": session.outputVolume,
                                        "output": session.currentRoute.outputs.first?.portType.rawValue ?? "", "input": session.currentRoute.inputs.first?.portType.rawValue ?? ""])
        }
        try? session.setActive(false); try? session.setCategory(.ambient, options: [.mixWithOthers])
        AcceptanceView.save("mic_timing", ["ambient": ambient, "rows": results])
        AcceptanceView.emit("MIC", ["state": "finished", "rows": results.count, "audioKept": false])
        status = "Done. The audio is already deleted; only the timings were kept. Thank you."
        print("HALO_ACCEPT_DONE")
    }

    /// One batch: 8 chirps on time, 4 chirps 30 ms late, 4 silent slots, in a scattered order and at scattered times.
    private func measure(batch: Int, session: AVAudioSession) async -> [[String: Any]] {
        let rate = 44_100.0, format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!  // as the sound engine's
        var seed = UInt64(batch * 7919 + 17)
        func random() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) }
        var kinds = [Int](repeating: 0, count: 8) + [1, 1, 1, 1, 2, 2, 2, 2]
        for i in stride(from: kinds.count - 1, to: 0, by: -1) { kinds.swapAt(i, Int(random() * Double(i + 1))) }
        var slots: [Slot] = [], t = 0.1
        for kind in kinds { slots.append(Slot(t: t, late: kind == 1 ? 0.03 : 0, silent: kind == 2)); t += 0.24 + random() * 0.04 }
        let play = (0..<Int((t + 0.1) * rate)).map { _ in Float(0) }
        var sound = play
        let chirp = Self.chirp(rate: rate)
        for slot in slots where !slot.silent {
            let first = Int(((slot.t + slot.late) * rate).rounded())
            for (i, v) in chirp.enumerated() { sound[first + i] = v }
        }
        let engine = AVAudioEngine(), player = AVAudioPlayerNode(), heard = MicBuffer(), api = OutputTap()
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count)), let out = buffer.floatChannelData else { return [] }
        buffer.frameLength = AVAudioFrameCount(sound.count)
        for c in 0..<2 { out[c].update(from: sound, count: sound.count) }
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { @Sendable in api.add($0, $1) }
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { @Sendable in heard.add($0, $1) }
        await player.scheduleBufferNow(buffer)
        defer { heard.erase() }
        guard (try? engine.start()) != nil else { AcceptanceView.emit("MIC", ["state": "engine failed"]); return [] }
        try? await Task.sleep(for: .milliseconds(200))
        let outputLatency = session.outputLatency, inputLatency = session.inputLatency, start = CACurrentMediaTime() + 0.25
        player.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: start - outputLatency)))
        try? await Task.sleep(for: .seconds(0.25 + t + 0.15))
        engine.inputNode.removeTap(onBus: 0); engine.mainMixerNode.removeTap(onBus: 0); engine.stop()
        let lag = api.compare(with: sound, rate: rate, start: start - outputLatency)
        return slots.map { slot in
            // Raw: on the host time stamped on the microphone's buffers, before any latency is taken off.
            var row = heard.find(chirp: Self.chirp, around: start + slot.t)
            row["kind"] = slot.silent ? "silent" : slot.late > 0 ? "late30" : "ontime"
            row["apiMs"] = lag["lagMs"] ?? -999; row["gaps"] = (lag["gaps"] as? Int ?? 0)
            row["outputLatencyMs"] = outputLatency * 1000; row["inputLatencyMs"] = inputLatency * 1000
            return row
        }
    }

    /// 40 ms rising from 1.5 to 6 kHz with soft edges: compresses to a peak a fraction of a millisecond wide.
    static func chirp(rate: Double) -> [Float] {
        let n = Int(0.04 * rate), d = 0.04
        return (0..<n).map { i in
            let x = Double(i) / rate, edge = min(1, x / 0.003, (d - x) / 0.003)
            return Float(0.8 * edge * sin(2 * .pi * (1500 * x + (6000 - 1500) * x * x / (2 * d))))
        }
    }
}

/// Microphone samples in memory only, for the length of one batch.
final class MicBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = [], rate = 0.0, firstHost = 0.0, firstSample: AVAudioFramePosition = 0, broken = 0

    func add(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        guard let data = buffer.floatChannelData, time.isHostTimeValid, time.isSampleTimeValid else { return }
        lock.withLock {
            if rate == 0 { rate = buffer.format.sampleRate; firstHost = AVAudioTime.seconds(forHostTime: time.hostTime); firstSample = time.sampleTime; samples.reserveCapacity(Int(rate * 8)) }
            if time.sampleTime != firstSample + AVAudioFramePosition(samples.count) { broken += 1 }
            samples += UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))
        }
    }

    func erase() {
        lock.withLock {
            samples.withUnsafeMutableBufferPointer { p in if let b = p.baseAddress { memset_s(b, p.count * 4, 0, p.count * 4) } }
            samples = []
        }
    }

    /// Where the chirp best fits within -60...+110 ms of `host`, and how well.
    func find(chirp: (Double) -> [Float], around host: Double) -> [String: Any] {
        lock.withLock {
            guard rate > 0 else { return ["r": 0] }
            let want = chirp(rate), n = vDSP_Length(want.count), base = (host - firstHost) * rate
            let from = Int(base - 0.06 * rate), to = Int(base + 0.11 * rate)
            guard from >= 0, to + want.count < samples.count else { return ["r": 0, "outside": true] }
            var energy: Float = 0; vDSP_svesq(want, 1, &energy, n)
            var fit = [Float](repeating: 0, count: to - from + 1), level = fit
            samples.withUnsafeBufferPointer { s in
                for i in fit.indices {
                    var d: Float = 0, e: Float = 0
                    vDSP_dotpr(want, 1, s.baseAddress! + from + i, 1, &d, n); vDSP_svesq(s.baseAddress! + from + i, 1, &e, n)
                    fit[i] = abs(d) / max((energy * e).squareRoot(), 1e-12); level[i] = abs(d)
                }
            }
            let best = level.indices.max { level[$0] < level[$1] }!
            // Straight from the speaker comes first; a louder echo would come after it.
            let first = level.indices.first { level[$0] > level[best] * 0.6 }!
            return ["rawMs": (Double(from + best) - base) / rate * 1000, "firstMs": (Double(from + first) - base) / rate * 1000,
                    "r": Double(fit[best]), "level": Double(level[best]), "broken": broken, "rate": rate]
        }
    }
}
