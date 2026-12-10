import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXCore
@testable import HaloFXArchive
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

    // MARK: Experience recipes

    @Test("the eight representative experiences validate, fit every tier and keep their modalities")
    func representativeExperiences() throws {
        #expect(ExperienceBook.entries.count == 8)
        for entry in ExperienceBook.entries {
            let recipe = try Self.recipe(entry.json)
            #expect(recipe.problems.isEmpty, "\(entry.id): \(recipe.problems)")
            #expect(recipe.id == entry.id && recipe.name != nil && recipe.version == 1)
            for tier in EffectTier.allCases {
                let script = try Self.compose(entry.json, tier: tier)
                let cost = EffectCost.measure(script, screen: Self.phone)
                #expect(tier.budget.violations(of: cost).isEmpty, "\(entry.id) @\(tier): \(tier.budget.violations(of: cost))")
                #expect(script.duration > 0 && script.duration <= EffectPlayer.maximumDuration)
                #expect(!script.cues.isEmpty == entry.audio, "\(entry.id) sound")
                #expect(!script.haptics.isEmpty == entry.haptics, "\(entry.id) touch")
                #expect(!script.interactions.isEmpty == entry.interactive, "\(entry.id) interaction")
            }
        }
    }

    @Test("sound and touch land on their timeline beats, within the variation bounds")
    func onTheBeat() throws {
        let script = try Self.compose(ExperienceBook.blackHole)
        let infall = script.timeline.resolve(.beat("infall", offset: 0))
        let impact = try #require(script.cues.first { $0.kind == .bassDrop })
        #expect(abs(impact.time - infall) <= EffectRecipe.maxTimingJitter + 1e-9)
        #expect(script.haptics.contains { $0.kind == .thud && abs($0.time - infall) < 1e-9 }, "the heavy impact on the infall")
        let drone = try #require(script.cues.first { $0.kind == .vortex })
        #expect(drone.shape?.loopUntil == 4.2 && drone.shape?.attack == 0.5)
        #expect((0.92...1.0).contains(drone.pitch))
    }

    @Test("adding sound, touch or interaction never moves a particle")
    func streamsIndependent() throws {
        let full = try Self.compose(ExperienceBook.fireworks)
        var stripped = try Self.recipe(ExperienceBook.fireworks)
        stripped.audio = nil
        stripped.haptic = nil
        stripped.interaction = nil
        var stage = EffectStage(seed: 21, size: Self.phone)
        stage.perform(stripped)
        let visualOnly = EffectScript(composed: stage.script, effect: stripped.id, seed: 21, size: Self.phone)
        #expect(Self.visualHash(full) == Self.visualHash(visualOnly))
        #expect(!full.cues.isEmpty && visualOnly.cues.isEmpty)
    }

    @Test("variation: a fixed seed replays exactly, a fresh seed varies, identity holds")
    func variation() throws {
        let a = try Self.compose(ExperienceBook.fireworks, seed: 5), b = try Self.compose(ExperienceBook.fireworks, seed: 5)
        #expect(Self.visualHash(a) == Self.visualHash(b) && a.cues == b.cues && a.haptics == b.haptics)
        var differ = 0
        for seed in UInt64(6)...UInt64(30) {
            let c = try Self.compose(ExperienceBook.fireworks, seed: seed)
            if c.cues.map(\.pitch) != a.cues.map(\.pitch) { differ += 1 }
            // Identity: the burst always lands on its beat, with the same number of sounds and impacts.
            #expect(c.cues.count == a.cues.count && c.haptics.count == a.haptics.count)
            let burst = c.timeline.resolve(.beat("burst", offset: 0))
            #expect(c.cues.contains { [.boom, .bang].contains($0.kind) && abs($0.time - burst) <= 0.01 + 1e-9 })
        }
        #expect(differ >= 20, "fresh seeds vary the sound")
    }

    @Test("out-of-bounds variation, unknown sounds and an over-budget haptic track are refused")
    func refused() throws {
        func fireworks(_ edit: (inout [String: Any]) -> Void) -> String { ExperienceBook.patched("grand_finale", edit) }
        func swap(_ key: String, _ old: Any, _ new: Any) -> String { fireworks { ExperienceBook.swap(&$0, key: key, from: old, to: new) } }
        let cases: [(String, String)] = [
            (fireworks { $0["schema"] = 2 }, "experience keys need schema 3"),
            (swap("pitch", [0.95, 1.05], [0.5, 1.5]), "pitch range too wide"),
            (swap("timingJitter", 0.01, 0.2), "timing jitter too wide"),
            (swap("sound", "launch", "kazoo"), "sound kazoo"),
            (swap("on", "drag", "shake"), "gesture shake"),
            (swap("style", "light", "feathery"), "style feathery"),
            (fireworks { $0["loop"] = "forever" }, "loop forever"),
            (fireworks { $0["requires"] = ["audio": "required"] }, "requires required"),
            (fireworks { recipe in
                recipe = ExperienceBook.mapDicts(recipe) { event in
                    event["kind"] as? String == "impact" && event["style"] as? String == "light"
                        ? ["t": event["t"] ?? 0, "kind": "rumble", "intensity": 1, "duration": 2] : event
                } as? [String: Any] ?? recipe
            }, "comfort budget"),
            (fireworks { recipe in
                var timeline = recipe["timeline"] as? [String: Any] ?? [:]
                timeline["remap"] = [[0, 0], [2, 1]]
                recipe["timeline"] = timeline
            }, "cannot be combined with a time remap"),
        ]
        for (json, expected) in cases {
            let recipe = try Self.recipe(json)
            #expect(recipe.problems.contains { $0.contains(expected) }, "expected '\(expected)' in \(recipe.problems)")
        }
    }

    @Test("optional haptic events are dropped first when the comfort budget runs out")
    func comfortBudget() throws {
        let json = ExperienceBook.patched("event_horizon") { recipe in
            recipe = ExperienceBook.mapDicts(recipe) { event in
                guard event["kind"] as? String == "rumble", event["optional"] as? Bool == true else { return event }
                var stronger = event
                stronger["intensity"] = 0.9
                stronger["duration"] = 1.2
                return stronger
            } as? [String: Any] ?? recipe
        }
        #expect(try Self.recipe(json).problems.isEmpty, "optional events don't count against validity")
        let script = try Self.compose(json)
        #expect(!script.haptics.contains { $0.kind == .pulse && $0.duration >= 1.2 }, "the optional rumble didn't fit and was dropped")
    }

    @Test("a haptic pattern tapers, and impact presets map to distinct feelings")
    func hapticShapes() throws {
        let script = try Self.compose(ExperienceBook.disintegration)
        let taps = script.haptics.filter { $0.kind == .tap }.sorted { $0.time < $1.time }
        #expect(taps.count == 7)
        #expect(zip(taps, taps.dropFirst()).allSatisfy { $1.intensity < $0.intensity })
        let presets = EffectRecipe.impactStyles
        #expect(presets["heavy"]?.kind == .thud && (presets["rigid"]?.sharpness ?? 0) > (presets["soft"]?.sharpness ?? 1))
    }

    // MARK: Interaction

    @Test("a gesture's response appears at the finger, scales with strength and is deterministic")
    func interaction() throws {
        let script = try Self.compose(ExperienceBook.fireworks)
        let tap = try #require(script.interactions.first { $0.gesture == .tap })
        let point = CGPoint(x: 120, y: 300)
        let soft = tap.respond(at: point, strength: 0.2, start: 1, index: 0, seed: script.seed, size: Self.phone, tier: .high)
        let hard = tap.respond(at: point, strength: 1, start: 1, index: 0, seed: script.seed, size: Self.phone, tier: .high)
        let again = tap.respond(at: point, strength: 1, start: 1, index: 0, seed: script.seed, size: Self.phone, tier: .high)
        let next = tap.respond(at: point, strength: 1, start: 1, index: 1, seed: script.seed, size: Self.phone, tier: .high)
        #expect(hard.script.light.count == 30 && soft.script.light.count < hard.script.light.count)
        #expect(hard.script.light.allSatisfy { abs($0.origin.x - point.x) < 1 && abs($0.origin.y - point.y) < 1 })
        #expect(Self.visualHash(hard.script) == Self.visualHash(again.script))
        #expect(Self.visualHash(hard.script) != Self.visualHash(next.script), "each response varies")
        #expect(hard.cue?.kind == .pop && (hard.haptic?.intensity ?? 0) > (soft.haptic?.intensity ?? 1))
    }

    // MARK: Reduce Motion

    @Test("Reduce Motion shows the identity moment without flashes or shakes, dissolving in and out")
    func reducedMotion() throws {
        let script = try Self.compose(ExperienceBook.blackHole)
        #expect(abs(ExperienceSession.posterTime(script) - 1.2) < 1e-9, "the recipe's poster: the infall")
        let explosion = try Self.compose(ExperienceBook.explosion)
        #expect(!explosion.flashes.isEmpty || !explosion.light.filter { $0.kind == .flash }.isEmpty)
        let still = ExperienceSession.still(explosion)
        #expect(still.flashes.isEmpty && still.shakes.isEmpty)
        #expect(ExperienceSession.stillOpacity(at: 0, duration: 3) == 0)
        #expect(ExperienceSession.stillOpacity(at: 1.5, duration: 3) == 1)
        #expect(ExperienceSession.stillOpacity(at: 3, duration: 3) == 0)
        #expect(ExperienceSession.stillOpacity(at: 0.2, duration: 3) < 1, "a dissolve, never a cut")
        // Without a poster, the still is when the most is on screen.
        let fireworks = try Self.compose(ExperienceBook.patched("grand_finale") { $0["quality"] = [String: Any]() })
        #expect(ExperienceSession.posterTime(fireworks) > 0.9, "after the burst")
    }

    // MARK: Session

    @Test("a session plays on one clock, pauses and resumes every modality together, and switches to Reduce Motion mid-show")
    @MainActor func sessionLifecycle() async throws {
        let session = ExperienceSession()
        let prefs = EffectSensoryPreferences(sound: false, haptics: false)
        // Pause the instant it starts, so a busy test machine can't let the show end first.
        session.onStart = { session.pause() }
        let task = Task { @MainActor in
            await session.run(effect: "fireworks", seed: 3, intensity: .normal, message: nil, size: Self.phone, preferences: prefs,
                              system: Self.normal, screenPasses: nil, library: .complete)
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
            await session.run(effect: "fireworks", seed: 3, intensity: .normal, message: nil, size: Self.phone,
                              preferences: EffectSensoryPreferences(), system: Self.normal, screenPasses: nil, library: .complete)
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
