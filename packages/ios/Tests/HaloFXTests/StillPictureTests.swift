import CoreGraphics
import Testing
@testable import HaloFXCore
@testable import HaloFXDraw
@testable import HaloFXLibrary

/// The rules the web player takes from the engine for Reduce Motion and density (web renderer plan, step 4).
@Suite("Still picture and density")
struct StillPictureTests {
    private func show(density: Double = 1) -> EffectScript {
        EffectScript(effect: "lightning_strike", seed: 42, size: CGSize(width: 390, height: 844), density: density, in: .haloEmoji)
    }

    @Test("The still has no flashes or shakes and keeps the particles")
    func still() {
        let script = show()
        #expect(!script.flashes.isEmpty && !script.shakes.isEmpty)
        #expect(script.stilled.flashes.isEmpty && script.stilled.shakes.isEmpty)
        #expect(script.stilled.front.count == script.front.count)
    }

    @Test("The still is the recipe's own moment, inside the show")
    func stillTime() {
        let script = show()
        #expect(script.stillTime == script.posterTime)
        #expect(script.stillTime > 0 && script.stillTime < script.duration)
    }

    @Test("The still dissolves in and out")
    func opacity() {
        #expect(EffectScript.stillOpacity(at: 0, duration: 3) == 0)
        #expect(EffectScript.stillOpacity(at: 0.225, duration: 3) == 0.5)
        #expect(EffectScript.stillOpacity(at: 1.5, duration: 3) == 1)
        #expect(EffectScript.stillOpacity(at: 3, duration: 3) == 0)
    }

    @Test("A lower visual level draws fewer particles and keeps the timing")
    func density() {
        func count(_ s: EffectScript) -> Int { s.back.count + s.light.count + s.front.count }
        let full = show(), subtle = show(density: 0.45)
        #expect(count(subtle) < count(full))
        #expect(subtle.duration == full.duration)
    }
}
