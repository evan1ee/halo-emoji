import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// The Unified Experience Engine: one clock, centralised preference resolution, the schema 3 experience layer (sound and
/// touch on the timeline from independent streams), interaction responses, Reduce Motion, the session lifecycle, and the
/// eight representative experiences.
@Suite("Experience engine")
struct ExperienceEngineTests {
    static let phone = CGSize(width: 390, height: 844)

    static func recipe(_ json: String) throws -> EffectRecipe {
        try JSONDecoder().decode(EffectRecipe.self, from: Data(json.utf8))
    }

    static func compose(_ json: String, seed: UInt64 = 21, tier: EffectTier = .high) throws -> EffectScript {
        let recipe = try Self.recipe(json)
        var stage = EffectStage(seed: seed, size: Self.phone, tier: tier)
        stage.perform(recipe)
        return EffectScript(composed: stage.script, effect: recipe.id, seed: seed, size: Self.phone, tier: tier)
    }

    static func visualHash(_ script: EffectScript) -> String {
        (script.back + script.light + script.front).map { "\($0.kind)\($0.origin)\($0.velocity)\($0.delay)\($0.life)\($0.size)\($0.motion)" }
            .joined(separator: "|")
    }

    // MARK: Clock

    @Test("the clock is monotonic show time that freezes while paused and resumes without a jump")
    func clock() {
        var clock = ExperienceClock(origin: 100)
        #expect(clock.showTime(at: 99) == -1, "before the start nothing plays")
        #expect(clock.showTime(at: 101.5) == 1.5)
        clock.pause(at: 102)
        #expect(clock.isPaused && clock.showTime(at: 110) == 2)
        clock.resume(at: 110)
        #expect(!clock.isPaused && clock.showTime(at: 110) == 2 && clock.showTime(at: 111) == 3)
        #expect(clock.hostTime(forShowTime: 3) == 111)
        clock.resume(at: 200)
        #expect(clock.showTime(at: 111) == 3, "resuming a running clock changes nothing")
    }

    // MARK: Preferences

    static let normal = ExperienceSystemState(gpuFamily: 9)

    @Test("each modality is independent: turning one off leaves the others as they were")
    func independentModalities() {
        let all = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(), system: Self.normal)
        #expect(all.visual == .full(tier: .experimental, density: 1) && all.audio != nil && all.haptics != nil)
        let silent = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(sound: false), system: Self.normal)
        #expect(silent.audio == nil && silent.haptics == all.haptics && silent.visual == all.visual)
        let still = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(haptics: false), system: Self.normal)
        #expect(still.haptics == nil && still.audio == all.audio && still.visual == all.visual)
        let reduced = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(reduceMotion: true), system: Self.normal)
        #expect(reduced.visual == .reduced && reduced.audio == all.audio && reduced.haptics == all.haptics)
    }

    @Test("a global off always wins; an experience can only lower or turn off")
    func priority() {
        let off = EffectSensoryPreferences(sound: false, haptics: false)
        let permissive = ExperienceRestrictions(sound: true, haptics: true, soundLevel: 1, hapticLevel: 1)
        let resolved = ExperiencePreferenceResolver.resolve(off, system: Self.normal, restrictions: permissive)
        #expect(resolved.audio == nil && resolved.haptics == nil)
        let quiet = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(volume: 0.8), system: Self.normal,
                                                         restrictions: ExperienceRestrictions(soundLevel: 0.5),
                                                         defaults: ExperienceDefaults(soundGain: 0.5))
        #expect(abs((quiet.audio?.gain ?? 0) - 0.2) < 1e-9, "0.8 × 0.5 × 0.5")
        let muted = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(), system: Self.normal,
                                                         restrictions: ExperienceRestrictions(sound: false))
        #expect(muted.audio == nil && muted.haptics != nil)
        let raised = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(volume: 0.5), system: Self.normal,
                                                          defaults: ExperienceDefaults(soundGain: 3))
        #expect(raised.audio?.gain == 0.5, "nothing raises above the reader's volume")
    }

    @Test("the system comes first: other audio, no Taptic Engine, heat, Low Power, Reduce Motion")
    func systemFirst() {
        let prefs = EffectSensoryPreferences()
        #expect(ExperiencePreferenceResolver.resolve(prefs, system: .init(otherAudioPlaying: true, gpuFamily: 9)).audio == nil)
        #expect(ExperiencePreferenceResolver.resolve(prefs, system: .init(hapticsSupported: false, gpuFamily: 9)).haptics == nil)
        let hot = ExperiencePreferenceResolver.resolve(prefs, system: .init(thermal: 2, gpuFamily: 9))
        #expect(hot.haptics == nil && hot.visual == .full(tier: .mobile, density: 1) && hot.audio != nil)
        #expect(ExperiencePreferenceResolver.resolve(prefs, system: .init(thermal: 3, gpuFamily: 9)) == .none)
        let saving = ExperiencePreferenceResolver.resolve(prefs, system: .init(lowPower: true, gpuFamily: 9))
        #expect(saving.visual == .full(tier: .mobile, density: 0.55) && saving.haptics?.scale == 0.7)
        #expect(ExperiencePreferenceResolver.resolve(prefs, system: .init(reduceMotion: true, gpuFamily: 9)).visual == .reduced)
        let efficient = ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(visual: .balanced, efficientQuality: true),
                                                             system: Self.normal)
        #expect(efficient.visual == .full(tier: .mobile, density: 0.75))
        #expect(ExperiencePreferenceResolver.resolve(EffectSensoryPreferences(volume: 0), system: Self.normal).audio == nil,
                "a zero volume prepares no audio at all")
    }

    // MARK: Session

    @Test("a session plays on one clock, pauses and resumes every modality together, and switches to Reduce Motion mid-show")
    @MainActor func sessionLifecycle() async throws {
        let session = ExperienceSession()
        let prefs = EffectSensoryPreferences(sound: false, haptics: false)
        // Pause the instant it starts, so a busy test machine can't let the show end first.
        session.onStart = { session.pause() }
        let task = Task { @MainActor in
            await session.run(effect: "firework_burst", seed: 3, intensity: .normal, message: nil, size: Self.phone, preferences: prefs,
                              system: Self.normal, screenPasses: nil, library: .standard)
        }
        for _ in 0..<1000 where session.phase != .paused { try await Task.sleep(for: .milliseconds(10)) }
        #expect(session.phase == .paused)
        #expect(session.resolved.audio == nil && session.resolved.haptics == nil, "nothing prepared for off modalities")
        let frozen = session.clock.showTime()
        try await Task.sleep(for: .milliseconds(120))
        #expect(session.isPaused && session.clock.showTime() == frozen)
        session.update(preferences: prefs, system: ExperienceSystemState(reduceMotion: true, gpuFamily: 9))
        #expect(session.visual == .reduced, "Reduce Motion switches the picture mid-show")
        session.update(preferences: prefs, system: Self.normal)
        #expect(session.visual != .reduced)
        session.resume()
        #expect(session.phase == .playing && abs(session.clock.showTime() - frozen) < 0.05, "no jump on resume")
        task.cancel()
        let completed = await task.value
        #expect(!completed && session.phase == .cancelled)
    }

    @Test("sound and touch start on the clock's instant, pause and resume together, follow preferences, and stop on cancel")
    @MainActor func sessionOutputs() async throws {
        let sound = FakeOutput(), touch = FakeOutput()
        var made: [String] = []
        let engines = ExperienceOutputs.Engines(
            sound: { _, gain in made.append("sound \(gain)"); return sound },
            touch: { _, scale in made.append("touch \(scale)"); return touch })
        let session = ExperienceSession(engines: engines)
        session.onStart = { session.pause() }
        let task = Task { @MainActor in
            await session.run(effect: "firework_burst", seed: 3, intensity: .normal, message: nil, size: Self.phone,
                              preferences: EffectSensoryPreferences(), system: Self.normal, screenPasses: nil, library: .standard)
        }
        for _ in 0..<1000 where session.phase != .paused { try await Task.sleep(for: .milliseconds(10)) }
        #expect(made.count == 2)
        let start = try #require(sound.log.first)
        #expect(start.hasPrefix("play@") && touch.log.first == start, "both start at the same host instant")
        #expect(start == "play@\(session.clock.origin)", "the clock's origin")
        #expect(sound.log.last == "pause" && touch.log.last == "pause")
        session.resume()
        #expect(sound.log.last == "resume" && touch.log.last == "resume")
        session.update(preferences: EffectSensoryPreferences(sound: false), system: Self.normal)
        #expect(sound.log.last == "stop" && touch.log.last == "resume", "turning sound off leaves touch playing")
        touch.onStopped?()  // the system takes the haptics away
        session.pause()
        #expect(touch.log.last == "resume", "a stopped engine is no longer driven")
        session.resume()
        task.cancel()
        _ = await task.value
        #expect(session.phase == .cancelled)
    }
}

/// A stand-in sound and touch engine that records what the orchestrator asks of it.
@MainActor
final class FakeOutput: ExperienceSoundOutput, ExperienceTouchOutput {
    var log: [String] = []
    var onStopped: (() -> Void)?
    func play(atHost host: Double) { log.append("play@\(host)") }
    func play() { log.append("play") }
    func pause() { log.append("pause") }
    func resume() { log.append("resume") }
    func stop() { log.append("stop") }
    func setGain(_ gain: Double) { log.append("gain \(gain)") }
    func playLive(_ cue: EffectScript.Cue) async { log.append("live") }
    func playLive(intensity: Double, sharpness: Double) { log.append("tap") }
}
