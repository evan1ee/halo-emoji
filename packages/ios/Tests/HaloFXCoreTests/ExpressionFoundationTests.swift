import Foundation
@testable import HaloFXCore
import Testing

@Suite("Halo Emoji Phase 3 Expression Foundation")
struct ExpressionFoundationTests {
    @Test("All 26 registered ExpressionKind presets stay within safe squash/stretch bounds and never emit NaN")
    func allPresetsStayBounded() {
        for kind in ExpressionKind.allCases {
            let layer = ExpressionLayer(kind: kind, start: 0.0, duration: 1.5, intensity: 1.0, seed: 42)
            for step in 0...30 {
                let t = Double(step) * 0.05
                if let delta = layer.evaluate(at: t) {
                    #expect(delta.dx.isFinite && delta.dy.isFinite && delta.dRotation.isFinite)
                    #expect(delta.scaleXMul >= ExpressionLibrary.minScaleFactor && delta.scaleXMul <= ExpressionLibrary.maxScaleFactor)
                    #expect(delta.scaleYMul >= ExpressionLibrary.minScaleFactor && delta.scaleYMul <= ExpressionLibrary.maxScaleFactor)
                }
            }
        }
    }

    @Test("CharacterTrack composes expression glyphSwap, overlayEmoji and deterministic replay")
    func expressionCompositionAndDeterminism() {
        let recipe = EffectRecipeV5(
            id: "test.angry_expr",
            characters: [
                .init(id: "lead", emoji: "😠", at: [0.5, 0.5], scale: 1.2, duration: 2.0),
            ],
            expressions: [
                .init(
                    id: "rage",
                    character: "lead",
                    expression: ExpressionKind.angryFurious.rawValue,
                    start: 0.4,
                    duration: 1.2,
                    intensity: 1.0,
                    glyphSwap: "😡",
                    overlayEmoji: "💢"
                ),
            ]
        )
        #expect(recipe.problems.isEmpty)

        var stageA = EffectStage(seed: 1234, size: CGSize(width: 390, height: 844))
        var stageB = EffectStage(seed: 1234, size: CGSize(width: 390, height: 844))
        recipe.compile(into: &stageA)
        recipe.compile(into: &stageB)

        let before = stageA.script.characters[0].pose(at: 0.25)
        let duringA = stageA.script.characters[0].pose(at: 0.9)
        let duringB = stageB.script.characters[0].pose(at: 0.9)

        #expect(before?.emoji == "😠")
        #expect(before?.overlays.isEmpty == true)
        #expect(duringA?.emoji == "😡")
        #expect(duringA?.overlays.first?.emoji == "💢")
        #expect(duringA == duringB)
    }

    @Test("EffectRecipeV5 rejects unknown expression ids and unknown character references (S19)")
    func expressionValidation() {
        let recipe = EffectRecipeV5(
            id: "test.invalid_expr",
            characters: [.init(id: "lead", emoji: "😀", at: [0.5, 0.5])],
            expressions: [
                .init(character: "missing", expression: "expression.happy.nonexistent", start: 0.0, duration: 1.0),
            ]
        )
        #expect(recipe.problems.count == 2)
    }
}
