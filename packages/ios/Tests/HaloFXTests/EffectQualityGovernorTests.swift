import Foundation
import Testing
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXVisual

/// ADR-0020: the quality governor as a pure state machine (no device). Times are seconds; one sample per 60 FPS frame.
@Suite("Quality governor (ADR-0020)")
struct EffectQualityGovernorTests {
    /// Feeds `seconds` of frames costing `ms` from `start`; returns the time reached.
    @discardableResult
    static func play(_ g: inout EffectQualityGovernor, ms: Double, from start: Double, seconds: Double, fps: Double = 60) -> Double {
        var t = start
        while t < start + seconds {
            g.record(frameMilliseconds: ms, at: t)
            t += 1 / fps
        }
        return t
    }

    @Test("the ladder: 30 FPS and optional passes off at L1, thinning from L2, half-resolution Metal at L3")
    func ladder() {
        #expect(EffectQualityGovernor.Rung.l0.settings == .full)
        #expect(EffectQualityGovernor.Rung.high.settings.frameRate == 120)
        let l1 = EffectQualityGovernor.Rung.l1.settings, l2 = EffectQualityGovernor.Rung.l2.settings
        let l3 = EffectQualityGovernor.Rung.l3.settings
        #expect(l1.frameRate == 30 && !l1.optionalPasses && l1.renderScale == 0.75 && l1.density == 1)
        #expect(l2.density == 0.7 && l3.density == 0.5 && l3.renderScale == 0.5)
    }

    @Test("a sustained overload steps down after 2 s; spikes and short overloads never do")
    func overload() {
        var g = EffectQualityGovernor()
        var t = 0.0
        for _ in 0..<600 {  // ten seconds with an isolated slow frame every 40: p95 stays under budget
            g.record(frameMilliseconds: Int((t * 60).rounded()) % 40 == 0 ? 30 : 4, at: t)
            t += 1 / 60
        }
        #expect(g.rung == .l0)
        t = Self.play(&g, ms: 12, from: t, seconds: 1.5)
        t = Self.play(&g, ms: 4, from: t, seconds: 1)
        #expect(g.rung == .l0, "1.5 s of overload is not sustained")
        t = Self.play(&g, ms: 12, from: t, seconds: 2.6)
        #expect(g.rung == .l1)
        #expect(g.settings.frameRate == 30)
        // At 30 FPS the budget is 16 ms: 12 ms frames are fine now.
        t = Self.play(&g, ms: 12, from: t, seconds: 5, fps: 30)
        #expect(g.rung == .l1)
        Self.play(&g, ms: 40, from: t, seconds: 2.6, fps: 30)
        #expect(g.rung == .l2 && g.stepsDown == 2)
    }

    @Test("one stall is counted as a hitch and kept as the worst frame; one refresh is not a hitch")
    func hitches() {
        var g = EffectQualityGovernor()
        var t = 0.0
        for frame in 0..<120 {
            g.record(frameMilliseconds: frame == 5 ? 44 : (frame == 60 ? 16.6 : 4), at: t)  // within one refresh: not a hitch
            t += 1 / 60
        }
        #expect(g.worstFrame == 44)
        #expect(g.hitches == 1)
        #expect(g.rung == .l0)
    }

    @Test("a 120 FPS show that overloads drops to 60 before 30")
    func highRate() {
        var g = EffectQualityGovernor(highFrameRate: true)
        #expect(g.rung == .high && g.settings.frameRate == 120)
        Self.play(&g, ms: 6, from: 0, seconds: 2.6, fps: 120)
        #expect(g.rung == .l0)
    }

    @Test("serious thermal state applies L2 at once; recovery waits for nominal or fair")
    func thermal() {
        var g = EffectQualityGovernor()
        let r1 = g.thermal(2, at: 0)
        #expect(r1)
        #expect(g.rung == .l2)
        g.showEnded(at: 1)
        let r2 = g.showStarted(at: 30)
        #expect(!r2, "still serious")
        g.thermal(1, at: 31)
        g.showEnded(at: 31)
        let r3 = g.showStarted(at: 35)
        #expect(!r3)
        let r4 = g.showStarted(at: 41.5)
        #expect(r4)
        #expect(g.rung == .l1)
    }

    @Test("recovery: one rung per 10 s of stable conditions, only at a show start, never mid-show")
    func recovery() {
        var g = EffectQualityGovernor()
        var t = Self.play(&g, ms: 12, from: 0, seconds: 2.6)
        #expect(g.rung == .l1)
        t = Self.play(&g, ms: 3, from: t, seconds: 12, fps: 30)
        #expect(g.rung == .l1, "never improves mid-show")
        g.showEnded(at: t)
        let r5 = g.showStarted(at: t + 0.5)
        #expect(r5)
        #expect(g.rung == .l0 && g.stepsUp == 1)
        let r6 = g.showStarted(at: t + 1)
        #expect(!r6, "already at the top")
    }

    @Test("idle time counts as stable; an overload within 30 s of a recovery doubles the next window")
    func relapse() {
        var g = EffectQualityGovernor()
        var t = Self.play(&g, ms: 12, from: 0, seconds: 2.6)
        g.showEnded(at: t)
        t += 10
        let r7 = g.showStarted(at: t)
        #expect(r7, "ten idle seconds")
        t = Self.play(&g, ms: 12, from: t, seconds: 2.6)  // relapse within 30 s
        #expect(g.rung == .l1)
        g.showEnded(at: t)
        let r8 = g.showStarted(at: t + 10)
        #expect(!r8, "the window doubled to 20 s")
        let r9 = g.showStarted(at: t + 20.5)
        #expect(r9)
    }

    /// A show of `ms` frames: starts, plays three seconds, ends. Returns when it ended.
    static func show(_ g: inout EffectQualityGovernor, ms: Double, at t: Double) -> Double {
        g.showStarted(at: t)
        let end = play(&g, ms: ms, from: t, seconds: 3)
        g.showEnded(at: end)
        return end
    }

    @Test("full resolution is earned by a show with room for 2.25 times its work, from the next show on")
    func sharp() {
        var g = EffectQualityGovernor()
        var t = Self.show(&g, ms: 2.4, at: 0)
        #expect(!g.sharp && g.settings == .full, "never on the first show, and never mid-show")
        let changed = g.showStarted(at: t + 1)
        #expect(changed && g.sharp && g.settings.renderScale == 1.5 && g.settings.frameRate == 60)
        t = Self.play(&g, ms: 5.4, from: t + 1, seconds: 3)
        g.showEnded(at: t)
        let again = g.showStarted(at: t + 1)
        #expect(!again && g.sharp, "it stays while it fits")

        var busy = EffectQualityGovernor()
        t = Self.show(&busy, ms: 2.6, at: 0)
        busy.showStarted(at: t + 1)
        #expect(!busy.sharp, "2.6 ms leaves no room")
    }

    @Test("an overload at full resolution gives that up first, and it is not tried again for a minute")
    func sharpOverload() {
        var g = EffectQualityGovernor()
        var t = Self.show(&g, ms: 2, at: 0)
        t = Self.show(&g, ms: 12, at: t + 1)
        #expect(!g.sharp && g.rung == .l0 && g.stepsDown == 1)
        t = Self.show(&g, ms: 2, at: t + 1)
        g.showStarted(at: t + 1)
        #expect(!g.sharp)
        g.showEnded(at: t + 1)
        t = Self.show(&g, ms: 2, at: t + 60)
        g.showStarted(at: t + 1)
        #expect(g.sharp)
    }

    @Test("full resolution needs a cool phone, and is off below the top of the ladder")
    func sharpThermal() {
        var g = EffectQualityGovernor()
        var t = Self.show(&g, ms: 2, at: 0)
        g.thermal(1, at: t)
        g.showStarted(at: t + 1)
        #expect(!g.sharp, "a warm phone does not start it")
        g.showEnded(at: t + 1)
        g.thermal(0, at: t)
        t = Self.show(&g, ms: 2, at: t + 2)
        g.showStarted(at: t + 1)
        #expect(g.sharp)
        g.thermal(2, at: t + 2)
        #expect(!g.sharp && g.rung == .l2 && g.settings.renderScale == 0.75)
    }

    @Test("the layer never has more pixels than the screen")
    func layerScale() {
        #expect(EffectBackend.scale(screen: 3, renderScale: 1) == 2 && EffectBackend.scale(screen: 3, renderScale: 1.5) == 3)
        #expect(EffectBackend.scale(screen: 2, renderScale: 1.5) == 2 && EffectBackend.scale(screen: 1, renderScale: 1.5) == 1)
        #expect(EffectBackend.scale(screen: 3, renderScale: 0.75) == 1.5 && EffectBackend.scale(screen: 1, renderScale: 0.5) == 0.5)
    }

    @Test("the floor is L3")
    func floor() {
        var g = EffectQualityGovernor()
        var t = 0.0
        for _ in 0..<6 { t = Self.play(&g, ms: 50, from: t, seconds: 2.6, fps: 30) }
        #expect(g.rung == .l3 && g.stepsDown == 3)
    }
}


/// ADR-0020 point 6: reductions are render-time functions of (plan, level), with the Low Power index hash.
@Suite("Quality reductions at render time")
struct EffectQualityRenderTests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("render-time thinning keeps exactly the particles Low Power Mode keeps, and full density skips nothing")
    func thinningMatchesLowPower() {
        for id in EffectLibrary.standard.ids {
            let full = EffectScript(effect: id, seed: 42, size: Self.phone, in: .standard)
            let lowPower = EffectScript(effect: id, seed: 42, size: Self.phone, density: 0.55, in: .standard)
            for (all, low) in [(full.back, lowPower.back), (full.light, lowPower.light), (full.front, lowPower.front)] {
                let kept = all.enumerated().filter { EffectScript.keeps($0.element.kind, index: $0.offset, density: 0.55) }
                #expect(kept.map(\.element.delay) == low.map(\.delay), "\(id)")
                #expect(all.enumerated().allSatisfy { EffectScript.keeps($0.element.kind, index: $0.offset, density: 1) }, "\(id)")
            }
        }
    }

    @Test("non-thinnable kinds always stay; thinnable ones keep about the requested share")
    func keeps() {
        #expect((0..<1000).allSatisfy { EffectScript.keeps(.heart, index: $0, density: 0.1) })
        #expect((0..<1000).allSatisfy { EffectScript.keeps(.spark, index: $0, density: 1) })
        let kept = (0..<10_000).filter { EffectScript.keeps(.spark, index: $0, density: 0.7) }.count
        #expect(abs(Double(kept) / 10_000 - 0.7) < 0.03)
    }
}
