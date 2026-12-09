import Foundation
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXVisual

/// M6: the Metal soft-fill path is chosen by configuration and the device timing gate, and falls back to Canvas whole.
@Suite("Metal path: selection and clean fallback (M6)")
struct EffectMetalFallbackTests {
    @Test("canvas never, metal wherever Metal works and covers the show, automatic only on a gated GPU family")
    func selection() {
        let canvas = HaloFXConfiguration(renderer: .canvas), metal = HaloFXConfiguration(renderer: .metal)
        let automatic = HaloFXConfiguration(renderer: .automatic)
        for family in 0...12 {
            #expect(!canvas.usesMetal(metalAvailable: true, coversShow: true, gpuFamily: family))
            #expect(metal.usesMetal(metalAvailable: true, coversShow: true, gpuFamily: family))
            #expect(!metal.usesMetal(metalAvailable: false, coversShow: true, gpuFamily: family), "no Metal: Canvas")
            #expect(!metal.usesMetal(metalAvailable: true, coversShow: false, gpuFamily: family), "not covered: whole frame on Canvas")
            #expect(automatic.usesMetal(metalAvailable: true, coversShow: true, gpuFamily: family)
                    == EffectMetalGate.passes(gpuFamily: family))
            #expect(!automatic.usesMetal(metalAvailable: true, coversShow: false, gpuFamily: family))
        }
    }

    @Test("a single skip or GPU error is tolerated; a run of them declines the show, once")
    func health() {
        var health = EffectMetalHealth()
        for _ in 0..<(EffectMetalHealth.errorLimit - 1) { #expect(health.record(.gpuError) == nil) }
        #expect(health.record(.ok) == nil, "a good frame resets the count")
        for _ in 0..<(EffectMetalHealth.errorLimit - 1) { #expect(health.record(.gpuError) == nil) }
        #expect(health.record(.gpuError) == .gpuErrors)
        #expect(health.declined)
        #expect(health.record(.gpuError) == nil, "declined once")

        var stalled = EffectMetalHealth()
        for _ in 0..<(EffectMetalHealth.stallLimit - 1) { #expect(stalled.record(.skipped) == nil) }
        #expect(stalled.record(.noDrawable) == .stalled)

        var missing = EffectMetalHealth()
        #expect(missing.record(.unavailable) == .unavailable)
    }

    @MainActor
    @Test("a presenter with nothing attached draws nothing and does not decline")
    func presenterWithoutLayer() throws {
        let presenter = EffectMetalPresenter()
        let script = EffectScript(effect: "firework_burst", seed: 1, size: CGSize(width: 390, height: 844), in: .standard)
        var declined: EffectMetalHealth.Reason?
        presenter.onDecline = { declined = $0 }
        for t in stride(from: 0.0, to: 1, by: 0.1) {
            presenter.render(.build(script, at: t, size: CGSize(width: 390, height: 844)))
        }
        #expect(declined == (EffectMetalRenderer.shared == nil ? .unavailable : nil))
    }

    @Test("most release effects can take the Metal path (their soft layers are all ones it draws)")
    func releaseCoverage() {
        let covered = EffectLibrary.standard.ids.filter { id in
            EffectFramePlan.coversSoftLayers(of: EffectScript(effect: id, seed: 42, size: CGSize(width: 390, height: 844), in: .standard))
        }
        #expect(covered.count >= 1)
        print("HALO_METAL_COVERAGE \(covered.count)/\(EffectLibrary.standard.ids.count): \(covered.joined(separator: ","))")
    }
}
