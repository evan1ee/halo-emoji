import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXRuntime
import HaloFXVisual
import SwiftUI
#if canImport(Metal)
import Metal
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Device profiling for the M6 Metal gate (docs/rendering/METAL_RENDERING.md). Not app API: `@_spi(Profiling)`, used by
/// `EffectMetalTimingTests` and by the device harness app in `tools/device-harness`, which can run on a physical iPhone
/// (SwiftPM test bundles cannot).
///
/// For the `effectCount` heaviest soft-fill effects of `library` that the Metal path covers (those in `release` first), at
/// `samples` times through each show, it measures: `canvas`, rasterising the whole frame with `EffectRenderer` offscreen
/// at the device scale (the audit's method); `canvasAbove`, only what Canvas still draws when Metal takes the soft layers;
/// `encode`, building and encoding the frame plan (CPU); and `gpu`, the command buffer's GPU time. An effect passes when
/// p95(canvasAbove + encode) ≤ p95(canvas) and p95(gpu) ≤ 8 ms (60 FPS).
@_spi(Profiling)
public enum HaloFXProfiler {
    public static let stage = CGSize(width: 390, height: 844)

    /// Which backend `EffectPlayer` starts `effect` on under `configuration`, where Metal is available: `compositor`,
    /// `softFill` or `canvas` (`EffectBackend`, the player's own choice).
    public static func backend(_ effect: String, library: EffectLibrary = .standard,
                               configuration: HaloFXConfiguration = .default) -> String {
        let script = EffectScript(effect: effect, seed: 42, size: stage, in: library)
        return EffectBackend.pick(script, passes: script.passes, allowsMetal: configuration.allowsMetal, compositorAvailable: true,
                                  softFillAvailable: true).rawValue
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

    /// The run as JSON (`docs/performance/evidence/metal_timing.json` holds a list of these), nil without Metal. It times the
    /// soft-fill split only; a show the compositor draws is timed live, by the governor's sweep.
    @MainActor
    public static func metalTiming(library: EffectLibrary, release: EffectLibrary, effectCount: Int = 20, samples: Int = 30) -> Data? {
        #if canImport(Metal)
        guard let renderer = EffectMetalRenderer.shared else { return nil }
        #if canImport(UIKit)
        let scale = Double(UIScreen.main.scale)
        let model = UIDevice.current.model
        #else
        let scale = 2.0
        let model = "Mac"
        #endif
        var machine = utsname()
        uname(&machine)
        let hardware = withUnsafeBytes(of: &machine.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        let width = Int(stage.width * scale), height = Int(stage.height * scale)
        guard let target = renderer.gpu.texture(width: width, height: height, format: EffectMetalRenderer.pixelFormat,
                                                usage: [.renderTarget, .shaderRead]) else { return nil }
        defer { renderer.gpu.recycle(target) }

        let candidates = library.ids.compactMap { id -> (String, Double, Bool)? in
            let script = EffectScript(effect: id, seed: 42, size: stage, in: library)
            guard EffectFramePlan.coversSoftLayers(of: script) else { return nil }
            return (id, EffectCost.measure(script, screen: stage).peakSoftFill, release.contains(id))
        }
        .sorted { ($0.2 ? 1 : 0, $0.1) > ($1.2 ? 1 : 0, $1.1) }
        .prefix(effectCount).map(\.0)

        func raster(_ script: EffectScript, at t: Double, part: EffectRenderer.Part) -> Double {
            let view = Canvas { context, size in
                EffectRenderer.draw(script, at: t, in: &context, size: size, part: part)
            }.frame(width: stage.width, height: stage.height)
            let image = ImageRenderer(content: view)
            image.scale = scale
            let start = DispatchTime.now().uptimeNanoseconds
            _ = image.cgImage
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        }

        var rows: [[String: Any]] = []
        for id in candidates {
            let script = EffectScript(effect: id, seed: 42, size: stage, in: library)
            var canvas: [Double] = [], above: [Double] = [], encode: [Double] = [], gpu: [Double] = []
            for k in 0..<samples {
                let t = (Double(k) + 0.5) / Double(samples) * script.duration
                canvas.append(raster(script, at: t, part: .all))
                above.append(raster(script, at: t, part: .above))
                let start = DispatchTime.now().uptimeNanoseconds
                let plan = EffectFramePlan.build(script, at: t, size: stage)
                guard let commandBuffer = renderer.gpu.queue.makeCommandBuffer() else { return nil }
                let borrowed = renderer.encode(plan, scale: scale, into: target, commandBuffer: commandBuffer)
                commandBuffer.commit()
                encode.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                commandBuffer.waitUntilCompleted()
                borrowed.forEach(renderer.gpu.recycle)
                gpu.append((commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) * 1000)
            }
            let hybrid = zip(above, encode).map(+)
            rows.append([
                "id": id, "release": release.contains(id),
                "canvasP95": p95(canvas), "canvasAboveP95": p95(above), "encodeP95": p95(encode),
                "gpuP95": p95(gpu), "hybridP95": p95(hybrid),
                "passes": p95(hybrid) <= p95(canvas) && p95(gpu) <= 8,
            ])
        }
        let run: [String: Any] = [
            "platform": Self.platform, "hardware": hardware, "model": model, "gpuFamily": renderer.gpu.gpuFamily,
            "simulator": simulator, "scale": scale, "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "samples": samples, "effects": rows,
        ]
        return try? JSONSerialization.data(withJSONObject: run, options: [.sortedKeys])
        #else
        return nil
        #endif
    }

    static func p95(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, max(0, Int((0.95 * Double(sorted.count)).rounded(.up)) - 1))]
    }

    private static var platform: String {
        #if os(macOS)
        "macos"
        #else
        "ios"
        #endif
    }
}

#if canImport(Metal)
/// On-screen check of the ADR-0028 fallback on a device: plays `effect` through the real Metal surface under the default
/// policy (`.automatic`, falling back over the GPU budget) for one show, and reports once whether the show kept Metal or
/// which reason declined it, with the GPU p95 it saw. Not app API: `@_spi(Profiling)`, used by `tools/device-harness`.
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
            GeometryReader { proxy in
                if declined == nil, t < script.duration {
                    if EffectBackend.coversWholeFrame(script, passes: script.passes) {
                        EffectCompositorSurface(script: script, time: t, fallsBackOverBudget: true,
                                                onStats: { stats in probe.stats = stats; probe.frames += 1 }) { reason in
                            declined = (reason.rawValue, t)
                        }
                    } else {
                        EffectMetalSurface(plan: .build(script, at: t, size: proxy.size), fallsBackOverBudget: true,
                                           onStats: { stats in probe.stats = stats; probe.frames += 1 }) { reason in
                            declined = (reason.rawValue, t)
                        }
                    }
                } else {
                    Color.clear.onAppear { finish() }
                }
            }
        }
        .onAppear { start = Date() }
    }

    private func finish() {
        guard !reported else { return }
        reported = true
        onResult(Result(effect: effect, declined: declined?.reason, declinedAt: declined?.at, gpuP95: probe.stats?.p95,
                        frames: probe.frames))
    }
}
#endif
