#if os(iOS)
import AVFoundation
import QuartzCore
import HaloFXCore
import Foundation

/// The engine's audio: the sound of a show, synthesised from its script's cues (no bundled audio): booms with a
/// low thump and a rolling tail, crackle, rocket hiss and whistle, firecracker pops, confetti poppers, chimes, heartbeats,
/// meteor rushes, wind, a hug's warm hum, thunder, fizz, claps, boings, fanfares, rain and a lullaby, panned to where they happen and placed in a room. Rendered once, off the main thread, before the show starts, then played by one
/// `AVAudioPlayerNode` started together with the picture and the haptics.
///
/// It is polite: the `.ambient` category follows the Ring/Silent switch and mixes with other audio, and nothing plays while
/// another app's audio or Halo's own voice, video or recording session is active.
@MainActor
package final class EffectAudioEngine {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    /// Interaction sounds, on their own node so they never queue behind the show's buffer. Attached on first use.
    private var live: AVAudioPlayerNode?
    private let format: AVAudioFormat
    private let space: EffectScript.AcousticSpace
    /// What the show was turned up or down by; its live sounds are too.
    private let evening: Double
    private var observers: [any NSObjectProtocol] = []
    /// Called once if the system takes the sound away (interruption, route change, engine reset). The show plays on silently.
    package var onStopped: (() -> Void)?
    package private(set) var isStopped = false
    /// Device diagnostics only (`HaloFXProfiler`): the show's mixed output as it leaves the engine, with the host time of each
    /// buffer. Called on an audio thread. Nil outside the device harness, and then no tap is installed.
    package static var onAnyOutput: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)?

    /// Ready to `play(atHost:)`, or nil when sound shouldn't or can't play now. `gain` (0…1) is the resolved volume. `evened`: a show,
    /// brought near the level all shows share; false for an app's own cues, which stay as loud as it asks.
    package init?(script: EffectScript, gain: Double = 1, evened: Bool = true) async {
        let session = AVAudioSession.sharedInstance()
        guard !session.isOtherAudioPlaying, session.category == .soloAmbient || session.category == .ambient else { return nil }
        do { try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers]) } catch { return nil }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: EffectSynth.sampleRate, channels: 2) else { return nil }
        self.format = format
        space = script.acousticSpace
        let channels: EffectSynth.Channels
        if evened {
            (channels, evening) = await EffectSynth.showOffMain(script)
        } else {
            channels = await EffectSynth.renderOffMain(script.cues, duration: script.duration, space: script.acousticSpace)
            evening = 1
        }
        guard let buffer = Self.buffer(channels, format: format) else { return nil }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = Float(min(max(gain, 0), 1))
        if let tap = Self.onAnyOutput { engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil, block: tap) }
        guard start(buffer) else { return nil }
        observe(session)
    }

    private static func buffer(_ channels: EffectSynth.Channels, format: AVAudioFormat) -> AVAudioPCMBuffer? {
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
        let channels = await EffectSynth.renderOffMain([cue], duration: 0.6, space: space, gain: evening)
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
}
#endif
