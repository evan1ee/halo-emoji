import Foundation
@testable import HaloFXCore
import Testing

@Suite("Halo Emoji Phase 4 FX Library")
struct FXLibraryTests {
    @Test("Every registered FXKind compiles deterministically and exposes required primitives")
    func allFXKindsCompileDeterministically() {
        for kind in FXKind.allCases {
            #expect(!kind.requiredPrimitives.isEmpty)
            var stageA = EffectStage(seed: 777, size: CGSize(width: 390, height: 844))
            var stageB = EffectStage(seed: 777, size: CGSize(width: 390, height: 844))
            let cue = FXCue(kind: kind, at: .point(x: 0.5, y: 0.5), start: 0.2, duration: 1.0, intensity: 0.9, seed: 99)
            FXLibrary.compile(cue, into: &stageA)
            FXLibrary.compile(cue, into: &stageB)

            let countA = stageA.script.particleCount + stageA.script.flashes.count
            let countB = stageB.script.particleCount + stageB.script.flashes.count
            #expect(countA > 0, "Expected \(kind.rawValue) to emit visual output")
            #expect(countA == countB)
            #expect(stageA.script.particleCount <= EffectBudget.standard.peakParticles)
        }
    }

    @Test("Bomb multi-FX composition resolves moving character anchors and stays within particle budget")
    func bombCompositionWithMovingAnchor() {
        let recipe = EffectRecipeV5(
            id: "test.bomb_compose",
            characters: [
                .init(
                    id: "bomb",
                    emoji: "💣",
                    at: [0.3, 0.5],
                    duration: 1.0,
                    keyframes: [.init(t: 0.8, at: [0.7, 0.5], ease: .linear)]
                ),
            ],
            fx: [
                .init(id: "fuse", fx: FXKind.impactSparks.rawValue, at: .character(id: "bomb", offsetX: 0.05, offsetY: -0.05), start: 0.0, duration: 0.8),
                .init(id: "flash", fx: FXKind.impactFlash.rawValue, at: .character(id: "bomb", offsetX: 0, offsetY: 0), start: 0.8, duration: 0.25),
                .init(id: "blast", fx: FXKind.impactExplosion.rawValue, at: .character(id: "bomb", offsetX: 0, offsetY: 0), start: 0.8, duration: 1.1),
                .init(id: "wave", fx: FXKind.impactShockwave.rawValue, at: .character(id: "bomb", offsetX: 0, offsetY: 0), start: 0.8, duration: 0.7),
                .init(id: "smoke", fx: FXKind.fireSmoke.rawValue, at: .character(id: "bomb", offsetX: 0, offsetY: 0), start: 0.85, duration: 1.4),
            ]
        )
        #expect(recipe.problems.isEmpty)

        var stage = EffectStage(seed: 42, size: CGSize(width: 390, height: 844))
        recipe.compile(into: &stage)
        #expect(!stage.script.light.isEmpty)
        #expect(!stage.script.front.isEmpty)
        #expect(!stage.script.back.isEmpty)
        #expect(!stage.script.flashes.isEmpty)
        #expect(stage.script.particleCount <= EffectBudget.standard.peakParticles)
        // Verify fuse sparks moved along the character's x trajectory (0.3 -> 0.7).
        let sparkXs = stage.script.light.filter { $0.kind == .spark && $0.delay < 0.75 }.map(\.origin.x)
        #expect((sparkXs.max() ?? 0) - (sparkXs.min() ?? 0) > 60)
    }
}
