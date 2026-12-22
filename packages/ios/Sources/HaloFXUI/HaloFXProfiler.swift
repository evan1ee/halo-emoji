import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXRuntime
import HaloFXVisual
import SwiftUI

/// Device profiling. Not app API: `@_spi(Profiling)`, used by the device harness app in `tools/device-harness`, which can
/// run on a physical iPhone (SwiftPM test bundles cannot).
@_spi(Profiling)
public enum HaloFXProfiler {
    public static let stage = CGSize(width: 390, height: 844)

    /// Which backend `EffectPlayer` starts `effect` on under `configuration`, where Metal is available: `compositor` or
    /// `canvas` (`EffectBackend`, the player's own choice).
    public static func backend(_ effect: String, library: EffectLibrary = .standard,
                               configuration: HaloFXConfiguration = .default) -> String {
        let script = EffectScript(effect: effect, seed: 42, size: stage, in: library)
        return EffectBackend.pick(script, passes: script.passes, allowsMetal: configuration.allowsMetal, compositorAvailable: true).rawValue
    }

    /// Whether `EffectPlayer` draws any of `effect` on Metal under `configuration`, where Metal is available.
    public static func drawsOnMetal(_ effect: String, library: EffectLibrary = .standard,
                                    configuration: HaloFXConfiguration = .default) -> Bool {
        backend(effect, library: library, configuration: configuration) != EffectBackend.canvas.rawValue
    }

    /// The length of `effect`'s show at the profiling stage, in seconds.
    public static func duration(_ effect: String, library: EffectLibrary = .standard) -> Double {
        EffectScript(effect: effect, seed: 42, size: stage, in: library).duration
    }
}

#if canImport(Metal)
/// On-screen check of the ADR-0039 fallback on a device: plays `effect` through the real compositor surface under the
/// default policy (`.automatic`, falling back over the GPU budget) for one show, and reports once whether the show kept Metal
/// or which reason declined it (`notCovered` for a show the compositor does not draw), with the GPU p95 it saw. Not app API: `@_spi(Profiling)`, used by `tools/device-harness`.
@_spi(Profiling)
public struct HaloFXMetalFallbackProbe: View {
    public struct Result: Sendable, Equatable {
        public let effect: String
        /// nil when the show kept Metal to the end.
        public let declined: String?
        public let declinedAt: Double?
        public let gpuP95: Double?
        public let frames: Int
    }

    private let effect: String
    private let script: EffectScript
    private let onResult: @MainActor (Result) -> Void
    @State private var start: Date?
    @State private var declined: (reason: String, at: Double)?
    @State private var reported = false
    @State private var probe = Probe()

    /// Holds the surface's presenter stats between frames (a reference, so reading it does not redraw).
    @MainActor private final class Probe {
        var stats: EffectFrameStats?
        var frames = 0
    }

    public init(effect: String, library: EffectLibrary, onResult: @escaping @MainActor (Result) -> Void) {
        self.effect = effect
        self.script = EffectScript(effect: effect, seed: 42, size: HaloFXProfiler.stage, in: library)
        self.onResult = onResult
    }

    public var body: some View {
        TimelineView(.animation) { timeline in
            let t = start.map { timeline.date.timeIntervalSince($0) } ?? 0
            if declined == nil, t < script.duration, EffectBackend.coversWholeFrame(script, passes: script.passes) {
                EffectCompositorSurface(script: script, time: t, fallsBackOverBudget: true,
                                        onStats: { stats in probe.stats = stats; probe.frames += 1 }) { reason in
                    declined = (reason.rawValue, t)
                }
            } else {
                Color.clear.onAppear { finish() }
            }
        }
        .onAppear { start = Date() }
    }

    private func finish() {
        guard !reported else { return }
        reported = true
        if !EffectBackend.coversWholeFrame(script, passes: script.passes) { declined = ("notCovered", 0) }
        onResult(Result(effect: effect, declined: declined?.reason, declinedAt: declined?.at, gpuP95: probe.stats?.p95,
                        frames: probe.frames))
    }
}
#endif
