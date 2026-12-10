import SwiftUI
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
    @State private var results: [String] = []

    var body: some Scene {
        WindowGroup {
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
                Text(status).foregroundStyle(.white).padding()
            }
            .task { await run() }
        }
    }

    private func run() async {
        try? await Task.sleep(for: .seconds(2))  // let launch work settle before timing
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
        let metal = HaloFXProfiler.drawsOnMetal(id)
        let line: [String: Any] = ["effect": id, "renderer": metal ? "metal" : "canvas", "frames": state.framesRecorded,
                                   "peakP95": (state.peakP95 * 100).rounded() / 100, "rung": "\(state.rung)",
                                   "stepsDown": state.stepsDown, "duration": (HaloFXProfiler.duration(id) * 100).rounded() / 100]
        let json = (try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        print("HALO_SWEEP " + json)
        if index + 1 == Self.sweepEffects.count {
            status = "Done."
            print("HALO_SWEEP_DONE")
        }
    }
}
