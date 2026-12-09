import Foundation
import Testing
@_spi(Profiling) @testable import HaloFXUI
@testable import HaloFXArchive
@testable import HaloFXLibrary

/// The M6 device timing harness as a test (`HaloFXProfiler.metalTiming`). Runs only when `HALO_METAL_TIMING=1` (pass
/// `TEST_RUNNER_HALO_METAL_TIMING=1` to `xcodebuild`); prints one `HALO_METAL_TIMING {json}` line and attaches the same JSON.
/// Runs on the iOS Simulator (not counted) and on a Mac (`HALO_METAL_TIMING=1 swift test --filter EffectMetalTimingTests`).
/// A physical iPhone needs a host app: use `tools/device-harness` (SwiftPM test bundles are tool-hosted and Xcode cannot
/// run them on a device). `node tools/spec-check/bin/metal-gate.mjs` evaluates the recorded runs.
@Suite("Metal device timing harness (M6 gate)")
struct EffectMetalTimingTests {
    @MainActor
    @Test("measure Metal against Canvas on this device, when asked")
    func measure() throws {
        guard ProcessInfo.processInfo.environment["HALO_METAL_TIMING"] == "1" else { return }
        let data = try #require(HaloFXProfiler.metalTiming(library: .complete, release: .standard), "no Metal device")
        print("HALO_METAL_TIMING " + String(decoding: data, as: UTF8.self))
        Attachment.record(data, named: "metal_timing.json")
    }
}
