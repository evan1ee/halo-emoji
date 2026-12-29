import Foundation
import Testing
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXVisual

/// M6 and ADR-0039: the Metal compositor is the default where it covers the show, and falls back to Canvas whole.
@Suite("Metal path: selection and clean fallback (M6)")
struct EffectMetalFallbackTests {
    @Test("canvas never uses Metal; automatic (the default) and metal do, and only automatic falls back over budget")
    func selection() {
        #expect(HaloFXConfiguration.default.renderer == .automatic)
        let canvas = HaloFXConfiguration(renderer: .canvas)
        #expect(!canvas.allowsMetal && !canvas.metalFallsBackOverBudget)
        #expect(HaloFXConfiguration(renderer: .metal).allowsMetal)
        #expect(HaloFXConfiguration(renderer: .automatic).metalFallsBackOverBudget)
        #expect(!HaloFXConfiguration(renderer: .metal).metalFallsBackOverBudget)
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
        let presenter = EffectCompositorPresenter()
        let script = EffectScript(effect: "firework_burst", seed: 1, size: CGSize(width: 390, height: 844), in: .standard)
        var declined: [EffectMetalHealth.Reason] = []
        presenter.onDecline = { declined.append($0) }
        func render() { presenter.render(script, at: 0.5, lightMode: false, density: 1, optionalPasses: true) }
        for _ in 0..<10 { render() }
        if EffectMetalCompositor.shared == nil {
            #expect(declined == [.unavailable])
            return
        }
        #expect(declined.isEmpty, "a few frames before layout are normal")
        for _ in 0..<EffectMetalHealth.stallLimit { render() }
        #expect(declined == [.stalled])
    }

    @Test("the frame gate skips a frame instead of queueing past the limit")
    func gate() {
        var gate = EffectFrameGate()
        for _ in 0..<EffectFrameGate.limit {
            let started = gate.begin()
            #expect(started)
        }
        #expect(!gate.begin() && gate.skipped == 1 && gate.inFlight == EffectFrameGate.limit)
        gate.end()
        #expect(gate.begin() && gate.inFlight == EffectFrameGate.limit)
        for _ in 0..<5 { gate.end() }
        #expect(gate.inFlight == 0)
    }

    @Test("colour and distortion passes wrap the content; generator passes do not")
    func passRouting() {
        let release = EffectLibrary.standard.ids.map { EffectScript(effect: $0, seed: 42, size: CGSize(width: 390, height: 844), in: .standard) }
        let wrapped = release.filter { EffectPassLayer<Never>.wrapsContent($0.passes) }
        #expect(!wrapped.isEmpty && wrapped.count < release.count)
        for script in wrapped {
            #expect(script.passes.contains { $0.kind.stage == .color || $0.kind.stage == .distort })
        }
        let generators = EffectLibrary.standard.ids.lazy
            .flatMap { (id: String) -> [EffectPass] in EffectScript(effect: id, seed: 42, size: CGSize(width: 390, height: 844)).passes }
            .filter { (pass: EffectPass) -> Bool in pass.kind.stage == .generateBehind || pass.kind.stage == .generateFront }
        let some = Array(generators.prefix(4))
        #expect(!some.isEmpty)
        #expect(!EffectPassLayer<Never>.wrapsContent(some), "fog, sky and rings are separate views, not wrappers")
    }
}
