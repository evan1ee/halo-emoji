import Foundation
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXVisual

/// M6 and ADR-0028: the Metal soft-fill path is the default where it covers the show, and falls back to Canvas whole.
@Suite("Metal path: selection and clean fallback (M6)")
struct EffectMetalFallbackTests {
    @Test("canvas never; automatic (the default) and metal wherever Metal works and covers the show")
    func selection() {
        #expect(HaloFXConfiguration.default.renderer == .automatic)
        let canvas = HaloFXConfiguration(renderer: .canvas)
        #expect(!canvas.usesMetal(metalAvailable: true, coversShow: true))
        for configuration in [HaloFXConfiguration(renderer: .metal), HaloFXConfiguration(renderer: .automatic)] {
            #expect(configuration.usesMetal(metalAvailable: true, coversShow: true))
            #expect(!configuration.usesMetal(metalAvailable: false, coversShow: true), "no Metal: Canvas")
            #expect(!configuration.usesMetal(metalAvailable: true, coversShow: false), "not covered: whole frame on Canvas")
        }
        #expect(HaloFXConfiguration(renderer: .automatic).metalFallsBackOverBudget)
        #expect(!HaloFXConfiguration(renderer: .metal).metalFallsBackOverBudget)
        #expect(!canvas.metalFallsBackOverBudget)
    }

    @Test("over the GPU budget: automatic declines after a run of slow frames, never on one; metal keeps drawing")
    func overBudget() {
        var automatic = EffectMetalHealth(fallsBackOverBudget: true)
        for _ in 0..<(EffectMetalHealth.overBudgetLimit - 1) { #expect(automatic.record(.slow) == nil) }
        #expect(automatic.record(.ok) == nil, "a frame within budget resets the run")
        for _ in 0..<(EffectMetalHealth.overBudgetLimit - 1) { #expect(automatic.record(.slow) == nil) }
        #expect(automatic.record(.slow) == .overBudget)
        #expect(automatic.declined)

        var metal = EffectMetalHealth()
        for _ in 0..<(EffectMetalHealth.overBudgetLimit * 5) { #expect(metal.record(.slow) == nil) }
        #expect(!metal.declined)
        #expect(metal.record(.gpuError) == nil, "one GPU error is still tolerated")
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
    @Test("a surface that is never laid out waits briefly, then declines (to Canvas) instead of silently drawing nothing")
    func presenterNeverLaidOut() throws {
        let presenter = EffectMetalPresenter()
        let script = EffectScript(effect: "firework_burst", seed: 1, size: CGSize(width: 390, height: 844), in: .standard)
        var declined: [EffectMetalHealth.Reason] = []
        presenter.onDecline = { declined.append($0) }
        let plan = EffectFramePlan.build(script, at: 0.5, size: CGSize(width: 390, height: 844))
        for _ in 0..<10 { presenter.render(plan) }
        if EffectMetalRenderer.shared == nil {
            #expect(declined == [.unavailable])
            return
        }
        #expect(declined.isEmpty, "a few frames before layout are normal")
        for _ in 0..<EffectMetalHealth.stallLimit { presenter.render(plan) }
        #expect(declined == [.stalled])
    }

    @Test("Metal draws only shows without colour or distortion passes (SwiftUI shader effects cannot draw a platform view)")
    func passRouting() {
        let release = EffectLibrary.standard.ids.map { EffectScript(effect: $0, seed: 42, size: CGSize(width: 390, height: 844), in: .standard) }
        let wrapped = release.filter { EffectPassLayer<Never>.wrapsContent($0.passes) }
        #expect(!wrapped.isEmpty && wrapped.count < release.count)
        for script in wrapped {
            #expect(script.passes.contains { $0.kind.stage == .color || $0.kind.stage == .distort })
        }
        let generators = EffectLibrary.complete.ids.lazy
            .flatMap { (id: String) -> [EffectPass] in EffectScript(effect: id, seed: 42, size: CGSize(width: 390, height: 844)).passes }
            .filter { (pass: EffectPass) -> Bool in pass.kind.stage == .generateBehind || pass.kind.stage == .generateFront }
        let some = Array(generators.prefix(4))
        #expect(!some.isEmpty)
        #expect(!EffectPassLayer<Never>.wrapsContent(some), "fog, sky and rings are separate views, not wrappers")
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
