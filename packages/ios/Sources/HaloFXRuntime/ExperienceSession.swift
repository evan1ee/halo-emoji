import Observation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXVisual
import SwiftUI

/// The Experience Engine's orchestrator for one experience ([Unified Experience Engine Architecture](docs/effects/experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md)).
/// It owns the lifecycle (prepare → play ⇄ pause → finish or cancel), resolves which modalities play from the reader's
/// preferences and the system, prepares only those, starts them all against one clock, applies preference changes mid-show,
/// turns gestures into responses, and releases everything at the end. It holds no domain logic of its own: composition is
/// the Visual engine's (`EffectScript` and its modules), sound the Audio engine's, touch the Haptics engine's.
@MainActor @Observable
package final class ExperienceSession {
    package enum Phase: Sendable, Equatable { case idle, preparing, playing, paused, finished, cancelled }

    package struct Show {
        package let script: EffectScript
        package let size: CGSize
        /// Reduce Motion's still: the script without flashes and shakes, drawn at `posterTime`.
        package let poster: EffectScript
        package let posterTime: Double
    }

    package private(set) var phase: Phase = .idle
    package private(set) var show: Show?
    package private(set) var clock = ExperienceClock(origin: 0)
    package private(set) var visual: ResolvedModalities.Visual?
    package private(set) var responses: [EffectInteraction.Response] = []
    package private(set) var resolved = ResolvedModalities.none

    private var preferences = EffectSensoryPreferences()
    private var system = ExperienceSystemState()
    private var responseCounts: [EffectInteraction.Gesture: Int] = [:]
    #if os(iOS)
    private var audio: EffectAudioEngine?
    private var haptics: EffectHapticsEngine?
    #endif

    /// Lead between deciding to start and the shared start instant: enough for the audio output latency and the haptic
    /// engine to land their first event on the first frame.
    package static let lead = 0.05

    package init() {}

    package var isPaused: Bool { phase == .paused }
    /// Called on the main actor the moment every modality has been started (hosts and tests hook lifecycle here).
    package var onStart: (() -> Void)?

    // MARK: Lifecycle

    /// Plays `effect` once at `size` and returns when it has finished or the calling task is cancelled. Natural completion
    /// returns true; the caller decides what a cancellation means (a layout change restarts, a dismissal finishes).
    package func run(effect: String, seed: UInt64, intensity: EffectIntensity, message: String?, size: CGSize,
             preferences: EffectSensoryPreferences, system: ExperienceSystemState,
             screenPasses: EffectScreenPassSource?, variation: EffectVariation? = nil,
             library: EffectLibrary = .standard) async -> Bool {
        self.preferences = preferences
        self.system = system
        phase = .preparing
        responses = []
        responseCounts = [:]
        let first = ExperiencePreferenceResolver.resolve(preferences, system: system)
        guard let firstVisual = first.visual else { phase = .finished; return true }
        let (tier, density): (EffectTier, Double) = switch firstVisual {
        case let .full(tier, density): (tier, density)
        case .reduced: (.mobile, 1)
        }
        // Randomize at creation: the instance's variation comes from its seed (or a stored one, restored as it was), once.
        let variation = variation.flatMap { $0.version == EffectVariation.currentVersion && $0.seed == seed ? $0 : nil }
            ?? EffectVariation.make(seed: seed, profile: .profile(for: effect, in: library))
        let script = await Self.build(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message,
                                      tier: tier, variation: variation, library: library)
        guard !Task.isCancelled, script.duration > 0 else { phase = .cancelled; return !Task.isCancelled }
        // Shaders compile before the clock starts, so the first frame has its passes and doesn't stall.
        await EffectShaders.precompile(script.passes, size: size)
        guard !Task.isCancelled else { phase = .cancelled; return false }
        // The recipe's own mix is known only now: resolve again with it (it can only lower).
        resolved = ExperiencePreferenceResolver.resolve(preferences, system: system, defaults: script.defaults)
        #if os(iOS)
        let audio = resolved.audio != nil ? await EffectAudioEngine(script: script, gain: resolved.audio?.gain ?? 1) : nil
        let haptics = resolved.haptics.flatMap { EffectHapticsEngine(script: script, scale: $0.scale) }
        guard !Task.isCancelled else {
            audio?.stop()
            haptics?.stop()
            phase = .cancelled
            return false
        }
        self.audio = audio
        self.haptics = haptics
        audio?.onStopped = { [weak self] in self?.audio = nil }
        haptics?.onStopped = { [weak self] in self?.haptics = nil }
        #endif

        let start = ExperienceClock.now() + Self.lead
        clock = ExperienceClock(origin: start)
        visual = resolved.visual
        show = Show(script: script, size: size, poster: Self.still(script), posterTime: Self.posterTime(script))
        phase = .playing
        if case .full = visual { screenPasses?.publish(script, start: Date.now.addingTimeInterval(Self.lead)) }
        #if os(iOS)
        audio?.play(atHost: start)
        haptics?.play(atHost: start)
        #endif
        onStart?()

        // Wait on show time, not wall time: a pause holds the end back by exactly as long as it lasted.
        while !Task.isCancelled {
            let remaining = script.duration - clock.showTime()
            if remaining <= 0 { break }
            try? await Task.sleep(for: .seconds(min(max(remaining, 0.01), 0.25)))  // best-effort: a cancelled show just ends
        }
        let cancelled = Task.isCancelled
        screenPasses?.clear()
        release(cancelled: cancelled)
        phase = cancelled ? .cancelled : .finished
        return !cancelled
    }

    private func release(cancelled: Bool) {
        #if os(iOS)
        haptics?.stop()
        haptics = nil
        if let audio {
            self.audio = nil
            if cancelled {
                audio.stop()
            } else {
                // Let the last echo ring out after the picture ends, even though the view is going away.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    audio.stop()
                }
            }
        }
        #endif
    }

    /// Freezes every modality on the shared clock (the app went inactive: Control Center, a system alert).
    package func pause() {
        guard phase == .playing else { return }
        clock.pause()
        #if os(iOS)
        audio?.pause()
        haptics?.pause()
        #endif
        phase = .paused
    }

    package func resume() {
        guard phase == .paused else { return }
        clock.resume()
        #if os(iOS)
        audio?.resume()
        haptics?.resume()
        #endif
        phase = .playing
    }

    // MARK: Preferences mid-show

    /// The reader or the system changed something while the experience plays. Turning a modality off or down applies at
    /// once and leaves the others untouched; turning one on applies from the next experience (starting sound or touch
    /// halfway through a beat would land off the beat).
    package func update(preferences: EffectSensoryPreferences, system: ExperienceSystemState) {
        self.preferences = preferences
        self.system = system
        guard phase == .playing || phase == .paused, let show else { return }
        let next = ExperiencePreferenceResolver.resolve(preferences, system: system, defaults: show.script.defaults)
        #if os(iOS)
        if next.audio == nil {
            audio?.stop()
            audio = nil
        } else if let gain = next.audio?.gain {
            audio?.setGain(gain)
        }
        if next.haptics == nil || (next.haptics?.scale ?? 0) < (resolved.haptics?.scale ?? 0) - 0.25 {
            haptics?.stop()
            haptics = nil
        }
        #endif
        // Reduce Motion switched mid-show: the picture changes mode, sound and touch play on unchanged.
        switch (visual, next.visual) {
        case (.full, .reduced), (.reduced, .full): visual = next.visual
        case (_, nil): visual = nil
        default: break
        }
        resolved = next
    }

    // MARK: Interaction

    /// A gesture at `point`. `strength` (0…1) is the reader's control of intensity: how long they held, how fast they moved.
    package func interact(_ gesture: EffectInteraction.Gesture, at point: CGPoint, strength: Double) {
        guard phase == .playing, case .full = visual, let show,
              let interaction = show.script.interactions.first(where: { $0.gesture == gesture })
        else { return }
        let count = responseCounts[gesture, default: 0]
        guard count < interaction.limit else { return }
        responseCounts[gesture] = count + 1
        let response = interaction.respond(at: point, strength: strength, start: clock.showTime(), index: responses.count,
                                           seed: show.script.seed, size: show.size, tier: show.script.tier)
        responses.append(response)
        #if os(iOS)
        if let cue = response.cue, let audio { Task { await audio.playLive(cue) } }
        if let tap = response.haptic { haptics?.playLive(intensity: tap.intensity, sharpness: tap.sharpness) }
        #endif
    }

    // MARK: Reduce Motion

    /// The identity moment for the still: the recipe's `quality.poster`, else when a message has formed, else when the most
    /// particles are on screen.
    package nonisolated static func posterTime(_ script: EffectScript) -> Double {
        if let poster = script.posterTime { return poster }
        if let hold = script.textParticles.map(\.holdEnd).min(), hold > 0 { return hold * 0.9 }
        let samples = 24
        var best = (time: script.duration * 0.4, alive: -1)
        for k in 1..<samples {
            let t = script.duration * Double(k) / Double(samples)
            let alive = (script.back + script.light + script.front).count { $0.delay <= t && t < $0.delay + $0.life }
            if alive > best.alive { best = (t, alive) }
        }
        return best.time
    }

    /// The script with nothing that flashes or shakes (Reduce Motion).
    package nonisolated static func still(_ script: EffectScript) -> EffectScript {
        var still = script
        still.flashes = []
        still.shakes = []
        return still
    }

    /// Opacity of the Reduce Motion still at show time `t`: a slow dissolve in and out, never a cut.
    package nonisolated static func stillOpacity(at t: Double, duration: Double) -> Double {
        guard t >= 0, duration > 0 else { return 0 }
        let fadeIn = min(0.45, duration / 3), fadeOut = min(0.7, duration / 3)
        if t < fadeIn { return t / fadeIn }
        if t > duration - fadeOut { return max(0, (duration - t) / fadeOut) }
        return 1
    }

    // MARK: Build

    /// Builds the script off the main thread (a few hundred particles: well under a frame, but never on the main actor).
    @concurrent nonisolated private static func build(effect: String, seed: UInt64, size: CGSize, intensity: EffectIntensity,
                                                      density: Double, message: String?, tier: EffectTier,
                                                      variation: EffectVariation, library: EffectLibrary) async -> EffectScript {
        EffectScript(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message,
                     glyphs: CoreTextGlyphRasterizer(), tier: tier, shadersAvailable: EffectShaders.isAvailable,
                     variation: variation, in: library)
    }
}

extension ExperienceSystemState {
    /// The device now, plus the environment's Reduce Motion (read by the view, which owns it).
    @MainActor package static func current(reduceMotion: Bool) -> Self {
        let info = ProcessInfo.processInfo
        let facts = EffectDeviceFacts.current
        var state = Self(reduceMotion: reduceMotion, lowPower: info.isLowPowerModeEnabled, thermal: facts.thermal, gpuFamily: facts.gpuFamily)
        #if os(iOS)
        state.otherAudioPlaying = AVAudioSessionProbe.otherAudioPlaying
        state.hapticsSupported = HapticsProbe.supported
        #endif
        return state
    }
}
