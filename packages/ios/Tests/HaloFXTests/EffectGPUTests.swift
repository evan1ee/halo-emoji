import Foundation
import Metal
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// GPU step 1 ([GPU Implementation Plan](docs/effects/gpu/HALO_GPU_IMPLEMENTATION_PLAN.md)): the shared context, its pools
/// and the frame statistics behave, and nothing leaks.
@Suite("Effect GPU core")
struct EffectGPUTests {
    final class Fake {
        let size: Int
        init(_ size: Int) { self.size = size }
    }

    @Test("buffers come in power-of-two buckets from 4 KB")
    func buckets() {
        #expect(EffectGPU.bucket(forLength: 1) == 4096)
        #expect(EffectGPU.bucket(forLength: 4096) == 4096)
        #expect(EffectGPU.bucket(forLength: 4097) == 8192)
        #expect(EffectGPU.bucket(forLength: 500_000) == 524_288)
        #expect(EffectGPU.bucket(forLength: 524_288) == 524_288)
    }

    @Test("a pool reuses what it is given back and tracks what is out")
    func poolReuse() {
        let pool = EffectResourcePool<Int, Fake>(make: { Fake($0) }, bytes: { $0.size })
        let a = pool.acquire(64), b = pool.acquire(64)
        #expect(pool.outstanding == 2 && pool.made == 2)
        if let a { pool.release(a, as: 64) }
        #expect(pool.outstanding == 1 && pool.idleBytes == 64)
        let c = pool.acquire(64)
        #expect(c === a, "an idle resource of the same key is reused")
        #expect(pool.made == 2)
        let d = pool.acquire(128)
        #expect(d !== a && pool.made == 3, "a different key never gets another key's resource")
        for (resource, key) in [(b, 64), (c, 64), (d, 128)] { if let resource { pool.release(resource, as: key) } }
        #expect(pool.outstanding == 0)
        pool.purge()
        #expect(pool.idleBytes == 0)
        #expect(pool.acquire(64) !== a, "purged resources are gone")
    }

    @Test("a show's worth of frames leaks nothing and allocates once per key")
    func noLeaks() {
        let pool = EffectResourcePool<Int, Fake>(make: { Fake($0) }, bytes: { $0.size })
        for _ in 0..<300 {
            let frame = [pool.acquire(4096), pool.acquire(4096), pool.acquire(8192)]
            for case let resource? in frame { pool.release(resource, as: resource.size) }
        }
        #expect(pool.outstanding == 0)
        #expect(pool.made == 3)
    }

    @Test("a context of its own, where Metal exists, hands out bucketed buffers and private textures")
    func sharedContext() throws {
        // Not `shared`: other suites draw with that at the same time, and what they hold would be counted.
        guard let gpu = EffectGPU() else { return }  // No Metal device: callers keep Canvas, nothing to test.
        #expect((6...9).contains(gpu.gpuFamily) || gpu.gpuFamily == 0)
        let buffer = try #require(gpu.buffer(length: 5000))
        #expect(buffer.length == 8192)
        gpu.recycle(buffer)
        let again = try #require(gpu.buffer(length: 6000))
        #expect(again === buffer)
        gpu.recycle(again)
        let texture = try #require(gpu.texture(width: 64, height: 32, format: .rgba16Float, usage: [.renderTarget, .shaderRead]))
        #expect(texture.storageMode == .private && texture.width == 64)
        gpu.recycle(texture)
        #expect(gpu.buffers.outstanding == 0 && gpu.textures.outstanding == 0)
        gpu.purge()
        #expect(gpu.buffers.idleBytes == 0)
    }

    @Test("frame stats report percentiles over a rolling window and the over-budget streak")
    func frameStats() {
        var stats = EffectFrameStats(capacity: 10, budget: 8)
        #expect(stats.p95 == nil)
        for ms in 1...10 { stats.record(Double(ms)) }
        #expect(stats.p50 == 5 && stats.p95 == 10)
        #expect(stats.overBudgetStreak == 2)
        for _ in 0..<10 { stats.record(3) }
        #expect(stats.p95 == 3, "old samples roll out")
        #expect(stats.overBudgetStreak == 0)
        for _ in 0..<6 { stats.record(12) }
        #expect(stats.sustainedOverBudget())
        stats.record(.nan)
        stats.record(-1)
        #expect(stats.samples.count == 10, "invalid samples are ignored")
        stats.reset()
        #expect(stats.samples.isEmpty && stats.overBudgetStreak == 0)
    }

    @Test("the tier still comes from the GPU family, now read from the shared context")
    func tierFromSharedContext() {
        let facts = EffectDeviceFacts.current
        #expect(facts.gpuFamily == (EffectGPU.shared?.gpuFamily ?? 0))
    }
}
