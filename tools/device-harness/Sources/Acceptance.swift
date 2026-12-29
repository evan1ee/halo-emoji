import Accelerate
import AVFoundation
import CoreHaptics
import CoreMotion
import HaloFX
@_spi(Profiling) import HaloFXUI
import SwiftUI

/// Records what the phone itself does: movement of its body (the Taptic Engine shakes the accelerometer) and the gaps
/// between display frames, both on the host clock the shows are scheduled on.
@MainActor
final class Recorder: NSObject {
    private let motion = CMMotionManager()
    private var link: CADisplayLink?
    private(set) var frames: [Double] = []
    nonisolated(unsafe) private var samples: [[Double]] = []
    private let queue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 1; return q }()
    private var cpuStart = 0.0

    func start() {
        samples = []; frames = []; cpuStart = Self.cpu()
        motion.accelerometerUpdateInterval = 0.0025
        motion.startAccelerometerUpdates(to: queue) { @Sendable [weak self] data, _ in
            guard let self, let data else { return }
            self.samples.append([data.timestamp, data.acceleration.x, data.acceleration.y, data.acceleration.z])
        }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) { frames.append(link.timestamp) }

    func stop() async -> (motion: [[Double]], frames: [Double], cpu: Double) {
        motion.stopAccelerometerUpdates()
        link?.invalidate()
        await withCheckedContinuation { c in queue.addBarrierBlock { @Sendable in c.resume() } }
        return (samples, frames, Self.cpu() - cpuStart)
    }

    /// CPU seconds this process has used.
    static func cpu() -> Double { Double(clock()) / Double(CLOCKS_PER_SEC) }
}

/// `-acceptance <suite>`: `sweep` (with `-mode both|sound|haptics|none`), `swell`, `toggle`, `replay`, `frames`,
/// `gpu`, `anchors` (layers attached to a character, against fixed ones), `scenes` (a scene for
/// each capability since registry 22), `feel` (the same touch with a curve, without, and silence), `senses` (scenes with sound and touch),
/// `touches` (every kind, style and curve of touch against silence, for the capability catalog), `output` (sound against its plan, digitally), `speaker` (sound against its plan, physically; needs a loud phone), `v070` (P4–P6: earned 3x sharp, GPU mode compare, Canvas fallback, focus & loop endurance).
/// `-only <ids>` restricts recipes. Raw data goes to Documents/acceptance, one line per result to the console.
struct AcceptanceView: View {
    static func arg(_ name: String) -> String? {
        let a = CommandLine.arguments
        return a.firstIndex(of: name).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil }
    }
    static let suite = arg("-acceptance") ?? "sweep"
    /// The shipped recipes, and for `anchors`, `scenes`, and `v070` the probe/showcase recipes that only those suites play.
    private static let library: EffectLibrary = suite == "anchors" ? anchorLibrary() : suite == "touches" ? touchLibrary() : suite == "v070" ? v070Library() : ["scenes", "feel", "senses"].contains(suite) ? sceneLibrary() : .haloEmoji
    static let mode = arg("-mode") ?? "both"
    static let ids = arg("-only")?.split(separator: ",").map(String.init) ?? EffectLibrary.haloEmoji.ids

    private struct Show { let id: String; let round: Int; var sound: Bool; var haptics: Bool; var configuration: HaloFXConfiguration = .default }
    @State private var show: Show?
    @State private var governor = HaloFXQualityGovernor()
    @State private var done: CheckedContinuation<Void, Never>?
    @State private var status = "Device acceptance. Leave the phone still."
    private let recorder = Recorder()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let show {
                EffectPlayer(effect: show.id, seed: 42, preferences: EffectSensoryPreferences(sound: show.sound, haptics: show.haptics),
                             library: Self.library, configuration: show.configuration, governor: governor) { done?.resume(); done = nil }
                    .id("\(show.id)-\(show.round)").ignoresSafeArea()
            }
            VStack { Spacer(); Text(status).font(.caption).foregroundStyle(.gray) }
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            try? await Task.sleep(for: .seconds(2))
            Self.emit("DEVICE", [
                "os": UIDevice.current.systemVersion, "lowPower": ProcessInfo.processInfo.isLowPowerModeEnabled,
                "thermal": ProcessInfo.processInfo.thermalState.rawValue, "haptics": CHHapticEngine.capabilitiesForHardware().supportsHaptics,
                "volume": AVAudioSession.sharedInstance().outputVolume, "outputLatency": AVAudioSession.sharedInstance().outputLatency,
                "route": AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType.rawValue ?? "none",
                "otherAudio": AVAudioSession.sharedInstance().isOtherAudioPlaying, "reduceMotion": UIAccessibility.isReduceMotionEnabled,
                "maxFPS": UIScreen.main.maximumFramesPerSecond, "batchedAccelerometer": CMBatchedSensorManager.isAccelerometerSupported,
            ])
            switch Self.suite {
            case "swell": await swell()
            case "speaker": await speaker()
            case "output": await output()
            case "lead": await lead()
            case "toggle": await toggle()
            case "v070": await v070()
            case "anchors": await probes(Self.anchorProbes)
            case "scenes": await probes(Self.arg("-only") == nil ? Self.sceneProbes : Self.ids)
            case "feel": await feel()
            case "touches":
                // Interleaved rounds, so warmth and a nudge of the phone fall on every touch alike.
                await play(Self.touches[0].id, round: -1, sound: false, haptics: true, name: "warmup")
                for round in 0..<(Self.arg("-rounds").flatMap(Int.init) ?? 6) { for touch in Self.touches { await play(touch.id, round: round, sound: false, haptics: true, name: "touches\(round)") } }
            case "senses":
                for round in 0..<3 { for id in Self.arg("-only") == nil ? ["flyby", "splash", "rain", "rebirth"] : Self.ids { await play(id, round: round, sound: true, haptics: true, name: "senses\(round)") } }
            case "replay": for round in 0..<3 { for id in Self.ids { await play(id, round: round, sound: false, haptics: true, name: "replay\(round)") } }
            case "frames": await frames()
            case "gpu":
                for id in Self.ids {
                    status = id
                    if let r = HaloFXProfiler.gpuParts(id, library: Self.library) { Self.emit("GPU", ["effect": id, "time": r.time, "parts": r.parts]) }
                    await Task.yield()
                }
            default:
                // One throwaway play, so the first result is not a cold start.
                await play(Self.ids[0], round: -1, sound: Self.mode != "haptics" && Self.mode != "none", haptics: Self.mode != "sound" && Self.mode != "none", name: "warmup")
                for id in Self.ids {
                    await play(id, round: 0, sound: Self.mode == "both" || Self.mode == "sound",
                               haptics: Self.mode == "both" || Self.mode == "haptics", name: Self.mode)
                }
            }
            status = "Done."
            print("HALO_ACCEPT_DONE")
        }
    }

    @discardableResult
    private func play(_ id: String, round: Int, sound: Bool, haptics: Bool, name: String, offAt: Double? = nil,
                      off: (sound: Bool, haptics: Bool) = (false, false),
                      configuration: HaloFXConfiguration = .default, resetGovernor: Bool = true) async -> [String: Any] {
        if resetGovernor { governor = HaloFXQualityGovernor() }
        var origin = 0.0, made = (false, false)
        HaloFXProfiler.observeStarts { origin = $0; made = ($1, $2) }
        status = "\(id) · \(name)"
        recorder.start()
        let asked = CACurrentMediaTime()
        if let offAt {
            Task { @MainActor in
                while origin == 0 { try? await Task.sleep(for: .milliseconds(10)) }
                try? await Task.sleep(for: .seconds(max(0, origin + offAt - CACurrentMediaTime())))
                if off.sound { show?.sound = false }
                if off.haptics { show?.haptics = false }
            }
        }
        await withCheckedContinuation { c in done = c; show = Show(id: id, round: round, sound: sound, haptics: haptics, configuration: configuration) }
        let ended = CACurrentMediaTime()
        show = nil
        try? await Task.sleep(for: .milliseconds(700))  // let the sound ring out and the phone settle
        let data = await recorder.stop()
        let state = governor.state
        let shown = data.frames.filter { $0 >= origin && $0 <= ended }
        let gaps = zip(shown.dropFirst(), shown).map { ($0 - $1) * 1000 }.sorted()
        let line: [String: Any] = [
            "effect": id, "name": name, "madeSound": made.0, "madeTouch": made.1, "startDelayMs": (origin - asked) * 1000,
            "seconds": ended - origin, "frames": state.framesRecorded, "peakP95": state.peakP95, "worstFrameMs": state.worstFrame,
            "hitches": state.hitches, "rung": "\(state.rung)", "stepsDown": state.stepsDown,
            "renderScale": state.settings.renderScale, "sharp": state.sharp,
            "screenFPS": Double(gaps.count) / max(0.001, (shown.last ?? 0) - (shown.first ?? 0)),
            "worstGapMs": gaps.last ?? 0, "lateFrames": gaps.filter { $0 > 25 }.count, "cpuSeconds": data.cpu,
            "thermal": ProcessInfo.processInfo.thermalState.rawValue, "memoryMB": HarnessApp.residentMemoryMB(),
            "volume": AVAudioSession.sharedInstance().outputVolume,
        ]
        Self.emit("SHOW", line)
        let touch = HaloFXProfiler.touch(id, library: Self.library)
        var file = line
        file["motion"] = data.motion.map { [($0[0] - origin), $0[1], $0[2], $0[3]] }
        file["authored"] = touch.authored
        file["cues"] = touch.cues
        file["events"] = touch.events.map { e in
            ["t": e.relativeTime, "transient": e.type == .hapticTransient, "duration": e.duration,
             "intensity": Double(e.eventParameters.first { $0.parameterID == .hapticIntensity }?.value ?? 0)] as [String: Any] }
        Self.save("\(name)_\(id)", file)
        return line
    }

    /// Does the intensity curve of a swell change touches outside it? The same taps with no swell, with a swell that has the
    /// engine's curve, and with a swell that has none.
    private func swell() async {
        guard let engine = try? CHHapticEngine() else { return }
        engine.playsHapticsOnly = true
        try? await engine.start()
        func tap(_ t: Double, _ type: CHHapticEvent.EventType = .hapticTransient, _ duration: Double = 0) -> CHHapticEvent {
            CHHapticEvent(eventType: type, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.5)],
                          relativeTime: t, duration: duration)
        }
        let taps = [0.3, 1.5, 2.1].map { tap($0) }
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.18), .init(relativeTime: 0.36, value: 1), .init(relativeTime: 0.5, value: 0.08)], relativeTime: 0.7)
        let cases: [(String, [CHHapticEvent], [CHHapticParameterCurve])] = [
            ("none", taps, []), ("swell_plain", taps + [tap(0.7, .hapticContinuous, 0.5)], []),
            ("swell_curve", taps + [tap(0.7, .hapticContinuous, 0.5)], [curve])]
        for round in 0..<4 {
            for (name, events, curves) in cases {
                await record("swell_\(name)_\(round)", engine: engine, events: events, curves: curves, seconds: 2.8)
            }
        }
    }

    /// Does a curved touch rise and fall? The rumble of `flyby` at full strength as the engine plays it, the same touch
    /// without its curve, and nothing.
    private func feel() async {
        guard let engine = try? CHHapticEngine(), let curved = HaloFXProfiler.curvedTouch("flyby", scale: 2, library: Self.library).first else { return }
        engine.playsHapticsOnly = true
        try? await engine.start()
        let plain = CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.4)],
                                  relativeTime: 0, duration: 1.8)
        let quiet = CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0)], relativeTime: 0, duration: 1.8)
        guard let plain = try? CHHapticPattern(events: [plain], parameters: []), let quiet = try? CHHapticPattern(events: [quiet], parameters: []) else { return }
        // Core Haptics makes a player for a pattern it then refuses to start, so ask: as many at once as the engine allows.
        var refused: [String] = []
        let players = (0..<8).compactMap { _ in try? engine.makeAdvancedPlayer(with: curved) }
        for player in players { do { try player.start(atTime: engine.currentTime + 0.05) } catch { refused.append("\((error as NSError).code)") } }
        Self.emit("CURVES", ["players": players.count, "refused": refused])
        try? await Task.sleep(for: .milliseconds(300))
        for player in players { try? player.stop(atTime: CHHapticTimeImmediate) }
        for round in 0..<5 {
            for (name, pattern) in [("none", quiet), ("plain", plain), ("curve", curved)] {
                await record("curved_\(name)_\(round)", engine: engine, pattern: pattern, seconds: 2.4)
            }
        }
    }

    private func record(_ name: String, engine: CHHapticEngine, events: [CHHapticEvent], curves: [CHHapticParameterCurve], seconds: Double) async {
        guard let pattern = try? CHHapticPattern(events: events, parameterCurves: curves) else { return }
        await record(name, engine: engine, pattern: pattern, seconds: seconds)
    }

    private func record(_ name: String, engine: CHHapticEngine, pattern: CHHapticPattern, seconds: Double) async {
        guard let player = try? engine.makePlayer(with: pattern) else { return }
        status = name
        recorder.start()
        try? await Task.sleep(for: .milliseconds(500))
        let origin = CACurrentMediaTime() + 0.1
        try? player.start(atTime: engine.currentTime + 0.1)
        try? await Task.sleep(for: .seconds(seconds))
        let data = await recorder.stop()
        Self.save(name, ["motion": data.motion.map { [$0[0] - origin, $0[1], $0[2], $0[3]] }])
        Self.emit("RECORD", ["name": name, "samples": data.motion.count])
    }

    /// `visual.layerAnchors` against the same show at fixed places: as written (`aura`), and filled to about 480 live particles.
    private static let anchorProbes = ["aura_fixed", "aura", "aura_full_fixed", "aura_full"]

    private static func anchorLibrary() -> EffectLibrary {
        guard let url = Bundle.main.url(forResource: "aura", withExtension: "json", subdirectory: "concepts"),
              let source = try? Data(contentsOf: url) else { fatalError("the aura probe is not in the app") }
        let recipes = anchorProbes.map { id -> Data in
            var recipe = try! JSONSerialization.jsonObject(with: source) as! [String: Any], visual = recipe["visual"] as! [String: Any]
            recipe["id"] = id
            visual["layers"] = (visual["layers"] as! [[String: Any]]).map { original in
                var layer = original, emitter = layer["emitter"] as! [String: Any]
                if id.contains("full"), layer["fixedCount"] == nil {
                    layer["count"] = 160; layer["fixedCount"] = true; layer["timing"] = ["delay": [0.4, 0.8], "life": [2, 2.2]]
                }
                if id.hasSuffix("fixed") {
                    if emitter["at"] is [String: Any] { emitter["at"] = [0.2, 0.66]; emitter["follow"] = nil }
                    if var motion = layer["motion"] as? [String: Any], motion["to"] != nil { motion["to"] = [0.2, 0.66]; layer["motion"] = motion }
                }
                layer["emitter"] = emitter
                return layer
            }
            recipe["visual"] = visual
            return try! JSONSerialization.data(withJSONObject: recipe)
        }
        return try! HaloFXProfiler.library(.haloEmoji, adding: recipes)
    }

    /// The executed probes of touch (`spec/conformance/expressive/probes.json`), one recipe for each, and `silence`.
    /// A hit lasts a few milliseconds and the accelerometer looks every ten, so short touches are struck eight times in a show.
    private static let touches: [(id: String, recipe: [String: Any])] = {
        guard let url = Bundle.main.url(forResource: "probes", withExtension: "json"), let data = try? Data(contentsOf: url),
              let book = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let contexts = book["contexts"] as? [String: [String: Any]],
              let probes = book["capabilities"] as? [[String: Any]] else { fatalError("the probes are not in the app") }
        var out: [(id: String, recipe: [String: Any])] = [("silence", contexts["base"]!)]
        for probe in probes {
            guard let id = probe["id"] as? String, id.hasPrefix("haptic"), let path = probe["path"] as? String else { continue }
            var recipe = contexts[probe["context"] as! String]!
            if path == "/haptics" { recipe["haptics"] = probe["b"] } else {
                // `/haptics/tracks/0/events/0/<key>`. A curve is also played without, to compare with.
                if id == "haptics.curves" { out.append(("haptics.curves.without", recipe)) }
                var haptics = recipe["haptics"] as! [String: Any], tracks = haptics["tracks"] as! [[String: Any]], events = tracks[0]["events"] as! [[String: Any]]
                events[0][String(path.split(separator: "/").last!)] = probe["b"]
                tracks[0]["events"] = events; haptics["tracks"] = tracks; recipe["haptics"] = haptics
            }
            if id.hasPrefix("haptic.style.") || ["haptic.tap", "haptic.thud", "haptic.impact"].contains(id) {
                var haptics = recipe["haptics"] as! [String: Any], tracks = haptics["tracks"] as! [[String: Any]], event = (tracks[0]["events"] as! [[String: Any]])[0]
                tracks[0]["events"] = (0..<8).map { i in event["t"] = 0.4 + 0.22 * Double(i); return event }
                haptics["tracks"] = tracks; recipe["haptics"] = haptics
            }
            out.append((id, recipe))
        }
        return out
    }()

    private static func touchLibrary() -> EffectLibrary {
        try! HaloFXProfiler.library(.haloEmoji, adding: touches.map { id, recipe in
            var recipe = recipe
            recipe["id"] = id
            return try! JSONSerialization.data(withJSONObject: recipe)
        })
    }

    /// The concept scenes: one for each capability added since registry 22, and `lagoon`, which uses several at once.
    private static let sceneProbes = ["lens", "capture", "generations", "events", "repeat", "handover", "bloom", "wings", "fan", "frost", "lotus",
        "splash", "rain", "rebirth", "portal", "flyin", "campfire", "flyby", "lagoon",
        "balloon", "pinata", "kite", "leash", "tail", "angler"]

    private static func sceneLibrary() -> EffectLibrary {
        try! HaloFXProfiler.library(.haloEmoji, adding: sceneProbes.map { id -> Data in
            let url = Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "concepts")!
            var recipe = try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
            recipe["id"] = id
            return try! JSONSerialization.data(withJSONObject: recipe)
        })
    }

    /// Library for `-acceptance v070`: catalogue + `showcase.lantern_focus_loop` + sharp control + `lagoon` + `lagoon_focus`.
    private static func v070Library() -> EffectLibrary {
        let lanternURL = Bundle.main.url(forResource: "lantern-focus-loop", withExtension: "v5.json", subdirectory: "examples")
            ?? Bundle.main.url(forResource: "lantern-focus-loop.v5", withExtension: "json", subdirectory: "examples")!
        let lanternData = try! Data(contentsOf: lanternURL)
        var lanternSharp = try! JSONSerialization.jsonObject(with: lanternData) as! [String: Any]
        lanternSharp["id"] = "lantern_focus_loop_sharp"
        var lStage = lanternSharp["stage"] as! [String: Any]
        var lCam = lStage["camera"] as! [String: Any]
        lCam["aperture"] = 0
        lStage["camera"] = lCam
        lanternSharp["stage"] = lStage

        let lagoonURL = Bundle.main.url(forResource: "lagoon", withExtension: "json", subdirectory: "concepts")!
        var lagoon = try! JSONSerialization.jsonObject(with: Data(contentsOf: lagoonURL)) as! [String: Any]
        lagoon["id"] = "lagoon"
        var lagoonFocus = lagoon
        lagoonFocus["id"] = "lagoon_focus"
        var gStage = lagoonFocus["stage"] as! [String: Any]
        var gCam = gStage["camera"] as! [String: Any]
        gCam["focus"] = 0.55
        gCam["aperture"] = 0.65
        gStage["camera"] = gCam
        lagoonFocus["stage"] = gStage
        if var req = lagoonFocus["requires"] as? [String: Any] {
            req["registry"] = max(req["registry"] as? Int ?? 0, 31)
            var caps = req["capabilities"] as? [String] ?? []
            if !caps.contains("stage.focus") { caps.append("stage.focus") }
            req["capabilities"] = caps
            lagoonFocus["requires"] = req
        }

        let extras: [Data] = [
            lanternData,
            try! JSONSerialization.data(withJSONObject: lanternSharp),
            try! JSONSerialization.data(withJSONObject: lagoon),
            try! JSONSerialization.data(withJSONObject: lagoonFocus),
        ]
        return try! HaloFXProfiler.library(.haloEmoji, adding: extras)
    }

    /// `-acceptance v070`: measures P4–P6 features added since 2026-12-19 on the real phone:
    /// 1) ADR-0043 cold/warm and earned 3x (`sharp`) persistent governor sequence.
    /// 2) ADR-0043/0045/0048/0050 peak-frame Metal GPU time across 2x full, 2x simple, and 3x full.
    /// 3) ADR-0045 live Canvas fallback sweep (with shutter streaks on characters, glyphs, and fragments).
    /// 4) ADR-0050 (`stage.focus`) & ADR-0051 (`stage.loop`) determinism, paired comparison, and 120s loop endurance.
    private func v070() async {
        // 1. ADR-0043 cold vs warm & earned 3x sharp governor sequence.
        governor = HaloFXQualityGovernor()
        let sharpSeq = ["rose_gift", "rose_gift", "heart_explosion", "laugh_explosion", "emoji_fight", "lightning_strike", "bomb_explosion"]
        var step = 0
        var sawSharp = false
        for id in sharpSeq {
            let line = await play(id, round: 100 + step, sound: false, haptics: false, name: "sharp\(step)", resetGovernor: false)
            if (line["sharp"] as? Bool) == true { sawSharp = true }
            Self.emit("V070_SHARP", [
                "step": step, "effect": id, "renderScale": line["renderScale"] ?? 1, "sharp": line["sharp"] ?? false,
                "rung": line["rung"] ?? "l0", "stepsDown": line["stepsDown"] ?? 0,
                "peakP95": line["peakP95"] ?? 0, "worstFrameMs": line["worstFrameMs"] ?? 0,
                "hitches": line["hitches"] ?? 0, "lateFrames": line["lateFrames"] ?? 0,
                "screenFPS": line["screenFPS"] ?? 0, "memoryMB": line["memoryMB"] ?? 0, "thermal": line["thermal"] ?? 0,
            ])
            step += 1
        }
        // If rose_gift didn't have enough headroom for 3x, run one lighter show to observe the 2x→3x transition.
        if !sawSharp {
            for id in ["crying_rain", "crying_rain", "heart_explosion"] {
                let line = await play(id, round: 100 + step, sound: false, haptics: false, name: "sharp\(step)", resetGovernor: false)
                Self.emit("V070_SHARP", [
                    "step": step, "effect": id, "renderScale": line["renderScale"] ?? 1, "sharp": line["sharp"] ?? false,
                    "rung": line["rung"] ?? "l0", "stepsDown": line["stepsDown"] ?? 0,
                    "peakP95": line["peakP95"] ?? 0, "worstFrameMs": line["worstFrameMs"] ?? 0,
                    "hitches": line["hitches"] ?? 0, "lateFrames": line["lateFrames"] ?? 0,
                    "screenFPS": line["screenFPS"] ?? 0, "memoryMB": line["memoryMB"] ?? 0, "thermal": line["thermal"] ?? 0,
                ])
                step += 1
            }
        }

        // 2. ADR-0043/0045/0048/0050 peak-frame Metal GPU mode comparison.
        let gpuEffects = [
            "bomb_explosion", "meteor_impact", "fire_and_ice_fight", "mind_blown", "rage_burst",
            "emoji_fight", "lightning_strike", "rocket_launch", "heartbreak", "laugh_explosion", "heart_explosion", "warm_hug",
            "showcase.lantern_focus_loop", "lantern_focus_loop_sharp", "lagoon", "lagoon_focus",
        ]
        for id in gpuEffects {
            status = "\(id) · gpuCompare"
            if let r = HaloFXProfiler.gpuCompare(id, library: Self.library) {
                Self.emit("V070_GPU", [
                    "effect": id, "time": r.time,
                    "scale2Full": r.scale2Full, "scale2Simple": r.scale2Simple, "scale3Full": r.scale3Full,
                ])
            }
            await Task.yield()
        }

        // 3. ADR-0045 Canvas fallback sweep (warmup + measured per effect).
        let canvasEffects = [
            "emoji_fight", "lightning_strike", "rocket_launch", "heartbreak",
            "laugh_explosion", "bomb_explosion", "warm_hug", "showcase.lantern_focus_loop",
        ]
        let canvasConfig = HaloFXConfiguration(renderer: .canvas)
        for id in canvasEffects {
            _ = await play(id, round: 200, sound: false, haptics: false, name: "canvasWarm", configuration: canvasConfig)
            _ = await play(id, round: 201, sound: false, haptics: false, name: "canvas", configuration: canvasConfig)
        }

        // 4. ADR-0050 (stage.focus) & ADR-0051 (stage.loop) determinism, paired runs, and 120s loop endurance.
        let focusLoopIDs = ["showcase.lantern_focus_loop", "lantern_focus_loop_sharp", "lagoon", "lagoon_focus"]
        for id in focusLoopIDs {
            let duration = HaloFXProfiler.duration(id, library: Self.library)
            let times = (0..<8).map { (Double($0) + 0.5) / 8 * duration }
            let inOrder = HaloFXProfiler.frameHashes(id, times: times, library: Self.library)
            let reversed = HaloFXProfiler.frameHashes(id, times: times.reversed(), library: Self.library)
            Self.emit("V070_FRAMES", ["effect": id, "same": inOrder == reversed.reversed(), "drawn": inOrder.filter { $0 != 0 }.count, "distinct": Set(inOrder).count])
            await Task.yield()
        }
        for round in 0..<3 {
            for id in focusLoopIDs {
                let sensory = id.contains("lantern")
                _ = await play(id, round: 300 + round, sound: sensory, haptics: sensory, name: "focusLoop\(round)")
            }
        }
        let loopStart = CACurrentMediaTime()
        var loopRound = 0
        while CACurrentMediaTime() - loopStart < 120 {
            _ = await play("showcase.lantern_focus_loop", round: 400 + loopRound, sound: true, haptics: true, name: "loopEndurance")
            loopRound += 1
        }
    }

    /// Cost and repeatability of probe recipes; `-rounds` repeats the plays (a long run shows memory and heat).
    private func probes(_ ids: [String]) async {
        await play(ids[0], round: -1, sound: false, haptics: false, name: "warmup")
        for id in ids + ["firecracker_burst", "tornado_chaos"] {
            let build = HaloFXProfiler.build(id, library: Self.library)
            let times = (0..<8).map { 0.3 + Double($0) * 0.4 }
            let inOrder = HaloFXProfiler.frameHashes(id, times: times, library: Self.library)
            let reversed = HaloFXProfiler.frameHashes(id, times: times.reversed(), library: Self.library)
            Self.emit("ANCHOR", ["effect": id, "buildMs": build.ms, "particles": build.particles, "trackSamples": build.trackSamples,
                                  "anyOrder": inOrder == reversed.reversed(), "distinct": Set(inOrder).count])
        }
        for round in 0..<(Self.arg("-rounds").flatMap(Int.init) ?? 4) {
            for id in ids { await play(id, round: round, sound: false, haptics: false, name: "\(Self.suite)\(round)") }
        }
    }

    /// Each sense switched off on its own halfway through a show.
    private func toggle() async {
        for id in Self.ids {
            let half = HaloFXProfiler.duration(id, library: Self.library) * 0.45
            await play(id, round: 10, sound: true, haptics: true, name: "hapticsOffMid", offAt: half, off: (false, true))
            await play(id, round: 11, sound: true, haptics: true, name: "soundOffMid", offAt: half, off: (true, false))
        }
    }

    /// The same frames in order, shuffled, and after a rebuild.
    private func frames() async {
        for id in Self.ids {
            let duration = HaloFXProfiler.duration(id, library: Self.library)
            let times = (0..<8).map { (Double($0) + 0.5) / 8 * duration }
            let order = [5, 1, 7, 0, 3, 6, 2, 4]
            let a = HaloFXProfiler.frameHashes(id, times: times, library: Self.library)
            let b = HaloFXProfiler.frameHashes(id, times: order.map { times[$0] }, library: Self.library)
            let same = order.enumerated().allSatisfy { a[$0.element] == b[$0.offset] }
            Self.emit("FRAMES", ["effect": id, "same": same, "drawn": a.filter { $0 != 0 }.count, "distinct": Set(a).count,
                                  "hashes": a.map { String(UInt(bitPattern: $0), radix: 16) }])
            await Task.yield()
        }
    }

    /// When does a scheduled sound really move the phone? Short loud tones at scattered times, played the way the sound engine plays
    /// a show (start time minus the reported output latency), with the accelerometer running. Two controls: silent bursts, and
    /// bursts played a known 60 ms late. `-tones` gives the pitches, `-bursts` the number of each.
    private func speaker() async {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers]); try? session.setActive(true)
        let tones = (Self.arg("-tones") ?? "130,170,230,270,330,430,630,930").split(separator: ",").compactMap { Double($0) }
        let count = Self.arg("-bursts").flatMap(Int.init) ?? 12
        let rate = 48_000.0, format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        var seed: UInt64 = 7
        func random() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) }
        var plan: [(t: Double, tone: Double, late: Double)] = [], t = 0.6
        for _ in 0..<count {
            for tone in tones {
                plan.append((t, tone, 0)); t += 0.3 + random() * 0.05
                plan.append((t, tone, 0.06)); t += 0.3 + random() * 0.05
                plan.append((t, 0, 0)); t += 0.3 + random() * 0.05
            }
        }
        let frames = Int((t + 0.5) * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)), let out = buffer.floatChannelData else { return }
        buffer.frameLength = AVAudioFrameCount(frames)
        for c in 0..<2 { out[c].update(repeating: 0, count: frames) }
        for burst in plan where burst.tone > 0 {
            let first = Int((burst.t + burst.late) * rate)
            for i in 0..<Int(0.12 * rate) {
                let fade = min(1, Double(i) / 48, (0.12 * rate - Double(i)) / 480)
                let v = Float(0.9 * fade * sin(2 * .pi * burst.tone * Double(i) / rate))
                out[0][first + i] = v; out[1][first + i] = v
            }
        }
        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: format)
        await player.scheduleBufferNow(buffer)
        guard (try? engine.start()) != nil else { return }
        status = "Speaker timing. Leave the phone still."
        recorder.start()
        let origin = CACurrentMediaTime() + 0.5
        player.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: origin - session.outputLatency)))
        try? await Task.sleep(for: .seconds(t + 1.2))
        let latency = session.outputLatency
        let data = await recorder.stop()
        engine.stop()
        Self.save("speaker", ["motion": data.motion.map { [$0[0] - origin, $0[1], $0[2], $0[3]] }, "bursts": plan.map { [$0.t, $0.tone, $0.late] },
                              "outputLatency": latency, "volume": session.outputVolume])
        Self.emit("SPEAKER", ["bursts": plan.count, "samples": data.motion.count, "volume": session.outputVolume, "outputLatency": latency])
    }

    /// Checks the `output` measurement itself, and how much notice the sound engine needs: the same noise through the same graph,
    /// started with different leads (seconds between asking and the planned moment), and once with a known 30 ms added.
    private func lead() async {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        let rate = 44_100.0, format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        var seed: UInt64 = 3
        let noise: [Float] = (0..<Int(rate)).map { _ in seed = seed &* 6364136223846793005 &+ 1442695040888963407; return (Float(seed >> 40) / Float(1 << 24) - 0.5) * 0.05 }
        for round in 0..<8 {
            for (notice, added) in [(0.5, 0.0), (0.5, 0.03), (0.2, 0), (0.1, 0), (0.075, 0), (0.05, 0)] {
                let engine = AVAudioEngine(), player = AVAudioPlayerNode(), tap = OutputTap()
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(noise.count)), let out = buffer.floatChannelData else { return }
                buffer.frameLength = AVAudioFrameCount(noise.count)
                for c in 0..<2 { out[c].update(from: noise, count: noise.count) }
                engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: format)
                engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { @Sendable in tap.add($0, $1) }
                await player.scheduleBufferNow(buffer)
                guard (try? engine.start()) != nil else { return }
                try? await Task.sleep(for: .milliseconds(60 + round * 7))
                let latency = session.outputLatency, start = CACurrentMediaTime() + notice
                player.play(at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: start + added - latency)))
                try? await Task.sleep(for: .seconds(notice + 1.3))
                engine.stop()
                var line = tap.compare(with: noise, rate: rate, start: start - latency)
                line["notice"] = notice; line["added"] = added; line["outputLatencyMs"] = latency * 1000; line["ioBufferMs"] = session.ioBufferDuration * 1000
                Self.emit("LEAD", line)
            }
        }
    }

    /// Each recipe's real output, tapped digitally, against its own synthesised sound on the show's clock.
    private func output() async {
        for id in Self.ids {
            let tap = OutputTap()
            var origin = 0.0
            HaloFXProfiler.observeOutput { buffer, time in tap.add(buffer, time) }
            HaloFXProfiler.observeStarts { start, _, _ in origin = start }
            governor = HaloFXQualityGovernor()
            status = "\(id) · output"
            await withCheckedContinuation { c in done = c; show = Show(id: id, round: 20, sound: true, haptics: true) }
            show = nil
            HaloFXProfiler.observeOutput(nil)
            let source = await HaloFXProfiler.synthesised(id, library: Self.library)
            let latency = AVAudioSession.sharedInstance().outputLatency
            var line = tap.compare(with: source.left, rate: source.rate, start: origin - latency)
            line["effect"] = id; line["outputLatencyMs"] = latency * 1000
            Self.emit("OUTPUT", line)
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    static func emit(_ tag: String, _ value: [String: Any]) {
        let data = (try? JSONSerialization.data(withJSONObject: value, options: .sortedKeys)) ?? Data()
        print("HALO_ACCEPT_\(tag) " + String(decoding: data, as: UTF8.self))
    }

    static func save(_ name: String, _ value: [String: Any]) {
        let folder = URL.documentsDirectory.appending(path: "acceptance")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONSerialization.data(withJSONObject: value).write(to: folder.appending(path: "\(name).json"))
    }
}

extension AVAudioPlayerNode {
    /// Queues without waiting for the buffer to finish (the async overload would).
    @MainActor func scheduleBufferNow(_ buffer: AVAudioPCMBuffer) async { scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil) }
}

/// Collects a show's output on the audio thread and finds how far it is shifted from what should have played.
final class OutputTap: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = [], rate = 0.0, firstHost = 0.0, nextSample: AVAudioFramePosition?, gaps = 0, buffers = 0

    func add(_ buffer: AVAudioPCMBuffer, _ time: AVAudioTime) {
        guard let data = buffer.floatChannelData, time.isHostTimeValid, time.isSampleTimeValid else { return }
        lock.withLock {
            if buffers == 0 { rate = buffer.format.sampleRate; firstHost = AVAudioTime.seconds(forHostTime: time.hostTime) }
            if let nextSample, nextSample != time.sampleTime { gaps += 1 }
            nextSample = time.sampleTime + AVAudioFramePosition(buffer.frameLength)
            samples += UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)); buffers += 1
        }
    }

    /// Best lag of the output behind `expected` within ±200 ms, where `expected` should begin at host time `start`.
    func compare(with expected: [Float], rate expectedRate: Double, start: Double) -> [String: Any] {
        lock.withLock {
            guard buffers > 0, !expected.isEmpty else { return ["buffers": buffers] }
            // `expected` at the output's sample rate.
            let n = Int(Double(expected.count - 1) / expectedRate * rate)
            let want: [Float] = (0..<n).map { i in
                let x = Double(i) / rate * expectedRate, k = Int(x), f = Float(x - Double(k))
                return expected[k] * (1 - f) + expected[min(k + 1, expected.count - 1)] * f
            }
            let reach = Int(0.2 * rate), base = Int(((start - firstHost) * rate).rounded())
            let from = max(0, -(base - reach)), to = min(n, samples.count - base - reach)
            guard to - from > Int(rate / 2) else { return ["buffers": buffers, "overlap": to - from] }
            let length = vDSP_Length(to - from)
            var best: (lag: Int, r: Float) = (0, -2)
            want.withUnsafeBufferPointer { w in samples.withUnsafeBufferPointer { s in
                var ww: Float = 0; vDSP_svesq(w.baseAddress! + from, 1, &ww, length)
                for lag in -reach...reach {
                    var sw: Float = 0, ss: Float = 0
                    let p = s.baseAddress! + base + from + lag
                    vDSP_dotpr(w.baseAddress! + from, 1, p, 1, &sw, length); vDSP_svesq(p, 1, &ss, length)
                    let r = sw / max((ww * ss).squareRoot(), 1e-9)
                    if r > best.r { best = (lag, r) }
                }
            } }
            return ["lagMs": Double(best.lag) / rate * 1000, "match": best.r, "gaps": gaps, "buffers": buffers, "rate": rate, "seconds": Double(to - from) / rate]
        }
    }
}
