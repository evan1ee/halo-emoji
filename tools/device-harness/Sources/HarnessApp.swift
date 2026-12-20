import SwiftUI
import Darwin
import HaloFX
@_spi(Profiling) import HaloFXUI
import HaloFXArchive

/// The M6 device harness. At launch it:
/// 1. runs the Metal timing (`HaloFXProfiler.metalTiming`), prints `HALO_METAL_TIMING {json}` (read it with
///    `xcrun devicectl device process launch --console`) and saves it in Documents (skipped with `-probe-only`);
/// 2. plays each of `probeEffects` on-screen through the real Metal surface under the default policy (ADR-0028), printing
///    one `HALO_METAL_FALLBACK {json}` line per show: whether it kept Metal or why it fell back to Canvas.
/// With `-governor` it instead plays `governorEffect` `governorShows` times through `EffectPlayer`, forced onto Metal
/// (`.metal`, no budget fallback; `-governor-canvas` draws on Canvas instead), with its own quality governor (ADR-0020),
/// printing `HALO_GOVERNOR {json}` after each show.
/// With `-release-sweep` it plays every release effect once through `EffectPlayer` under the default configuration (Metal
/// where it covers the show), each with a fresh governor, printing `HALO_SWEEP {json}` per effect: frames, peak p95 of
/// frame work, the rung it ended on and the renderer it used.
@main
struct HarnessApp: App {
    /// The iPhone 16 run's only over-budget effect first, then the heaviest effects that fit the budget.
    static let probeEffects = ["tornado_chaos", "rocket_launch", "firework_burst", "inferno_burst", "waterfall"]

    /// `-governor-effect <id>` picks the effect; `tornado_chaos` otherwise.
    static let governorEffect: String = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "-governor-effect"), i + 1 < args.count else { return "tornado_chaos" }
        return args[i + 1]
    }()
    static let governorShows = 4
    static let governorRenderer: HaloFXConfiguration.Renderer = CommandLine.arguments.contains("-governor-canvas") ? .canvas : .metal

    @State private var status = "Measuring… keep the screen on."
    @State private var governor = HaloFXQualityGovernor()
    @State private var governorShow: Int?
    @State private var probing: Int?
    @State private var sweep: Int?
    @State private var sweepGovernor = HaloFXQualityGovernor()
    static let sweepEffects = EffectLibrary.standard.ids
    @State private var haloEmojiSweep: Int?
    @State private var haloEmojiGovernor = HaloFXQualityGovernor()
    static let haloEmojiEffects: [String] = {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-halo-emoji-only"), i + 1 < args.count {
            return args[i + 1].split(separator: ",").map(String.init)
        }
        return EffectLibrary.haloEmoji.ids
    }()
    @State private var haloEmojiWarmupDone = false
    @State private var results: [String] = []

    // Phase 5 stress modes: -audio-haptics, -120fps, -concurrent, -endurance <seconds>
    static let enableAudioHaptics = CommandLine.arguments.contains("-audio-haptics")
    static let enable120FPS = CommandLine.arguments.contains("-120fps")
    static let sweepPreferences = EffectSensoryPreferences(sound: enableAudioHaptics, haptics: enableAudioHaptics)
    static let sweepConfig = HaloFXConfiguration(renderer: .automatic, highFrameRate: enable120FPS)

    static let concurrentPairs: [(String, String)] = [
        ("firecracker_burst", "fire_and_ice_fight"),
        ("inferno_burst", "meteor_impact"),
        ("bomb_explosion", "lightning_strike"),
    ]
    @State private var concurrentIndex: Int?
    @State private var concurrentGovA = HaloFXQualityGovernor()
    @State private var concurrentGovB = HaloFXQualityGovernor()
    @State private var concurrentDoneA = false
    @State private var concurrentDoneB = false

    static let enduranceEffects = [
        "firecracker_burst", "inferno_burst", "fire_and_ice_fight", "bomb_explosion",
        "lightning_strike", "tidal_wave", "rocket_launch", "meteor_impact", "victory_burst",
    ]
    static let enduranceSeconds: Double = {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "-endurance"), i + 1 < args.count, let v = Double(args[i + 1]) { return v }
        return 300
    }()
    @State private var enduranceIndex: Int?
    @State private var enduranceStart: Date?
    @State private var enduranceGovernor = HaloFXQualityGovernor()

    private static let isBenchmarkMode: Bool = {
        let flags: Set<String> = ["-probe-only", "-release-sweep", "-halo-emoji-sweep", "-concurrent", "-endurance", "-governor", "-governor-canvas", "-metal-timing"]
        return CommandLine.arguments.contains(where: flags.contains)
    }()

    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("-acceptance") {
                AcceptanceView()
            } else if CommandLine.arguments.contains("-mic-timing") {
                MicTimingView()
            } else if CommandLine.arguments.contains("-review") {
                ReviewView()
            } else if Self.isBenchmarkMode {
                ZStack {
                    Color.black.ignoresSafeArea()
                    if let index = probing, index < Self.probeEffects.count {
                        HaloFXMetalFallbackProbe(effect: Self.probeEffects[index], library: .complete) { result in
                            report(result)
                            probing = index + 1
                        }
                        .id(index)
                        .ignoresSafeArea()
                    }
                    if let show = governorShow, show < Self.governorShows {
                        EffectPlayer(effect: Self.governorEffect, seed: UInt64(show + 1), preferences: EffectSensoryPreferences(sound: false, haptics: false),
                                     library: .complete, configuration: HaloFXConfiguration(renderer: Self.governorRenderer), governor: governor) {
                            reportGovernor(show)
                            governorShow = show + 1
                        }
                        .id(show)
                        .ignoresSafeArea()
                    }
                    if let index = sweep, index < Self.sweepEffects.count {
                        EffectPlayer(effect: Self.sweepEffects[index], seed: 42, preferences: EffectSensoryPreferences(sound: false, haptics: false),
                                     governor: sweepGovernor) {
                            reportSweep(index)
                            sweepGovernor = HaloFXQualityGovernor()
                            sweep = index + 1
                        }
                        .id("sweep-\(index)")
                        .ignoresSafeArea()
                    }
                    if let index = haloEmojiSweep, index < Self.haloEmojiEffects.count {
                        let effectID = haloEmojiWarmupDone ? Self.haloEmojiEffects[index] : Self.haloEmojiEffects[0]
                        EffectPlayer(effect: effectID, seed: 42, preferences: Self.sweepPreferences,
                                     library: .haloEmoji, configuration: Self.sweepConfig, governor: haloEmojiGovernor) {
                            if !haloEmojiWarmupDone {
                                let state = haloEmojiGovernor.state
                                print("HALO_EMOJI_WARMUP {\"effect\":\"\(effectID)\",\"frames\":\(state.framesRecorded),\"peakP95\":\((state.peakP95 * 100).rounded() / 100),\"worstFrameMs\":\((state.worstFrame * 100).rounded() / 100),\"hitches\":\(state.hitches)}")
                                haloEmojiWarmupDone = true
                                haloEmojiGovernor = HaloFXQualityGovernor()
                            } else {
                                reportHaloEmojiSweep(index)
                                haloEmojiGovernor = HaloFXQualityGovernor()
                                haloEmojiSweep = index + 1
                            }
                        }
                        .id(haloEmojiWarmupDone ? "he-sweep-\(index)" : "he-warmup")
                        .ignoresSafeArea()
                    }
                    if let pairIdx = concurrentIndex, pairIdx < Self.concurrentPairs.count {
                        let pair = Self.concurrentPairs[pairIdx]
                        ZStack {
                            EffectPlayer(effect: pair.0, seed: 42, preferences: Self.sweepPreferences,
                                         library: .haloEmoji, configuration: Self.sweepConfig, governor: concurrentGovA) {
                                concurrentDoneA = true
                                finishConcurrentPairIfReady(pairIdx)
                            }
                            .id("conc-a-\(pairIdx)")
                            EffectPlayer(effect: pair.1, seed: 99, preferences: Self.sweepPreferences,
                                         library: .haloEmoji, configuration: Self.sweepConfig, governor: concurrentGovB) {
                                concurrentDoneB = true
                                finishConcurrentPairIfReady(pairIdx)
                            }
                            .id("conc-b-\(pairIdx)")
                        }
                        .ignoresSafeArea()
                    }
                    if let eIdx = enduranceIndex {
                        let effectID = Self.enduranceEffects[eIdx % Self.enduranceEffects.count]
                        EffectPlayer(effect: effectID, seed: UInt64(42 + eIdx), preferences: Self.sweepPreferences,
                                     library: .haloEmoji, configuration: Self.sweepConfig, governor: enduranceGovernor) {
                            reportEndurance(eIdx, effectID: effectID)
                            enduranceGovernor = HaloFXQualityGovernor()
                            let elapsed = enduranceStart.map { Date().timeIntervalSince($0) } ?? 0
                            if elapsed >= Self.enduranceSeconds {
                                enduranceIndex = nil
                                status = "Done."
                                print("HALO_ENDURANCE_DONE")
                            } else {
                                enduranceIndex = eIdx + 1
                            }
                        }
                        .id("endurance-\(eIdx)")
                        .ignoresSafeArea()
                    }
                    Text(status).foregroundStyle(.white).padding()
                }
                .task { await run() }
            } else {
                HaloEmojiPlaygroundView()
            }
        }
    }

    private func run() async {
        try? await Task.sleep(for: .seconds(2))  // let launch work settle before timing
        if CommandLine.arguments.contains("-halo-emoji-sweep") {
            status = "Halo Emoji v1.0 sweep…"
            haloEmojiSweep = 0
            return
        }
        if CommandLine.arguments.contains("-concurrent") {
            status = "2x concurrent stress…"
            concurrentIndex = 0
            return
        }
        if CommandLine.arguments.contains("-endurance") {
            status = "Thermal endurance (\(Int(Self.enduranceSeconds))s)…"
            enduranceStart = Date()
            enduranceIndex = 0
            return
        }
        if CommandLine.arguments.contains("-release-sweep") {
            status = "Release sweep…"
            sweep = 0
            return
        }
        if CommandLine.arguments.contains("-governor") || CommandLine.arguments.contains("-governor-canvas") {
            status = "Governor run…"
            governorShow = 0
            return
        }
        if !CommandLine.arguments.contains("-probe-only") {
            guard let data = HaloFXProfiler.metalTiming(library: .complete, release: .standard) else {
                status = "No Metal device."
                print("HALO_METAL_TIMING_FAILED no Metal device")
                return
            }
            print("HALO_METAL_TIMING " + String(decoding: data, as: UTF8.self))
            try? data.write(to: URL.documentsDirectory.appending(path: "metal_timing.json"))
        }
        status = "Playing fallback probes…"
        probing = 0
    }

    private func report(_ result: HaloFXMetalFallbackProbe.Result) {
        var line: [String: Any] = ["effect": result.effect, "frames": result.frames, "keptMetal": result.declined == nil]
        if let reason = result.declined { line["declined"] = reason }
        if let at = result.declinedAt { line["declinedAt"] = (at * 1000).rounded() / 1000 }
        if let p95 = result.gpuP95 { line["gpuP95"] = (p95 * 100).rounded() / 100 }
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_METAL_FALLBACK " + json)
        results.append(json)
        if results.count == Self.probeEffects.count {
            status = "Done."
            print("HALO_METAL_FALLBACK_DONE")
        }
    }

    private func reportGovernor(_ show: Int) {
        let state = governor.state
        let line: [String: Any] = ["show": show + 1, "effect": Self.governorEffect, "renderer": "\(Self.governorRenderer)", "rung": "\(state.rung)",
                                   "frameRate": state.settings.frameRate, "renderScale": state.settings.renderScale,
                                   "density": state.settings.density, "stepsDown": state.stepsDown, "stepsUp": state.stepsUp,
                                   "frames": state.framesRecorded, "peakP95": (state.peakP95 * 100).rounded() / 100,
                                   "thermal": state.thermal]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_GOVERNOR " + json)
        if show + 1 == Self.governorShows {
            status = "Done."
            print("HALO_GOVERNOR_DONE")
        }
    }

    private func reportSweep(_ index: Int) {
        let id = Self.sweepEffects[index]
        let state = sweepGovernor.state
        let line: [String: Any] = ["effect": id, "renderer": HaloFXProfiler.backend(id), "frames": state.framesRecorded,
                                   "peakP95": (state.peakP95 * 100).rounded() / 100, "rung": "\(state.rung)",
                                   "stepsDown": state.stepsDown, "duration": (HaloFXProfiler.duration(id) * 100).rounded() / 100]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_SWEEP " + json)
        if index + 1 == Self.sweepEffects.count {
            status = "Done."
            print("HALO_SWEEP_DONE")
        }
    }

    private func reportHaloEmojiSweep(_ index: Int) {
        let id = Self.haloEmojiEffects[index]
        let state = haloEmojiGovernor.state
        let memMB = Self.residentMemoryMB()
        let line: [String: Any] = [
            "effect": id,
            "renderer": HaloFXProfiler.backend(id, library: .haloEmoji),
            "frames": state.framesRecorded,
            "peakP95": (state.peakP95 * 100).rounded() / 100,
            "worstFrameMs": (state.worstFrame * 100).rounded() / 100,
            "hitches": state.hitches,
            "rung": "\(state.rung)",
            "stepsDown": state.stepsDown,
            "thermal": state.thermal,
            "memoryMB": (memMB * 10).rounded() / 10,
        ]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_EMOJI_SWEEP " + json)
        if index + 1 == Self.haloEmojiEffects.count {
            status = "Done."
            print("HALO_EMOJI_SWEEP_DONE")
        }
    }

    private func finishConcurrentPairIfReady(_ pairIdx: Int) {
        guard concurrentDoneA, concurrentDoneB else { return }
        let pair = Self.concurrentPairs[pairIdx]
        let a = concurrentGovA.state, b = concurrentGovB.state
        let memMB = Self.residentMemoryMB()
        let line: [String: Any] = [
            "pair": "\(pair.0)+\(pair.1)",
            "audioHaptics": Self.enableAudioHaptics,
            "peakP95A": (a.peakP95 * 100).rounded() / 100,
            "peakP95B": (b.peakP95 * 100).rounded() / 100,
            "worstFrameMs": (max(a.worstFrame, b.worstFrame) * 100).rounded() / 100,
            "hitches": a.hitches + b.hitches,
            "rungA": "\(a.rung)", "rungB": "\(b.rung)",
            "thermal": max(a.thermal, b.thermal),
            "memoryMB": (memMB * 10).rounded() / 10,
        ]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_CONCURRENT " + json)
        concurrentDoneA = false
        concurrentDoneB = false
        concurrentGovA = HaloFXQualityGovernor()
        concurrentGovB = HaloFXQualityGovernor()
        if pairIdx + 1 == Self.concurrentPairs.count {
            concurrentIndex = nil
            status = "Done."
            print("HALO_CONCURRENT_DONE")
        } else {
            concurrentIndex = pairIdx + 1
        }
    }

    private func reportEndurance(_ index: Int, effectID: String) {
        let state = enduranceGovernor.state
        let elapsed = enduranceStart.map { Date().timeIntervalSince($0) } ?? 0
        let memMB = Self.residentMemoryMB()
        let line: [String: Any] = [
            "run": index + 1,
            "elapsedSec": (elapsed * 10).rounded() / 10,
            "effect": effectID,
            "audioHaptics": Self.enableAudioHaptics,
            "frames": state.framesRecorded,
            "peakP95": (state.peakP95 * 100).rounded() / 100,
            "worstFrameMs": (state.worstFrame * 100).rounded() / 100,
            "hitches": state.hitches,
            "rung": "\(state.rung)",
            "thermal": state.thermal,
            "memoryMB": (memMB * 10).rounded() / 10,
        ]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_ENDURANCE " + json)
    }

    static func residentMemoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / (1024 * 1024)
    }
}
