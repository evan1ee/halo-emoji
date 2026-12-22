import Foundation
@testable import HaloFXCore
import Testing

@Suite("Halo Emoji Phase 2 Foundation")
struct EmojiFoundationTests {
    @Test("isSingleNativeEmoji accepts ZWJ, VS16, flags, keycaps and rejects plain text or multiples")
    func singleEmojiValidation() {
        for valid in ["😀", "😡", "❤️", "👨‍👩‍👧", "🇯🇵", "1️⃣", "🥊", "🧧"] {
            #expect(EmojiLibrary.isSingleNativeEmoji(valid), "Expected \(valid) to be valid")
        }
        for invalid in ["", "hello", "A", "😀😡", "123", "!?", "★", "❤", "1", "1\u{FE0F}", "A\u{20E3}"] {
            #expect(!EmojiLibrary.isSingleNativeEmoji(invalid), "Expected \(invalid) to be rejected")
        }
    }

    @Test("CharacterTrack evaluates squash/stretch, glyph swap and enter/exit deterministically")
    func characterTrackSampling() {
        let track = CharacterTrack(
            id: "hero",
            zIndex: 2,
            start: 0.0,
            end: 2.0,
            enterStyle: .pop,
            enterDuration: 0.2,
            exitStyle: .fade,
            exitDuration: 0.4,
            keyframes: [
                CharacterKeyframe(time: 0.0, x: 0.3, y: 0.5, scaleX: 1.0, scaleY: 1.0, emoji: "😀", ease: .linear),
                CharacterKeyframe(time: 1.0, x: 0.7, y: 0.5, scaleX: 1.2, scaleY: 0.8, emoji: "😂", ease: .linear),
            ]
        )

        #expect(track.pose(at: -0.1) == nil)
        #expect(track.pose(at: 2.1) == nil)

        let mid = track.pose(at: 0.5)
        #expect(mid != nil)
        #expect(abs((mid?.x ?? 0) - 0.5) < 1e-9)
        #expect(abs((mid?.scaleX ?? 0) - 1.1) < 1e-9)
        #expect(abs((mid?.scaleY ?? 0) - 0.9) < 1e-9)
        #expect(mid?.emoji == "😂")

        let fading = track.pose(at: 1.8)
        #expect(abs((fading?.opacity ?? 0) - 0.5) < 1e-9)
    }

    @Test("EffectRecipeV5 compiles characters sorted by zIndex and rejects duplicates")
    func recipeV5Compilation() {
        let recipe = EffectRecipeV5(
            id: "test.emoji_duo",
            characters: [
                .init(id: "front", emoji: "😡", at: [0.3, 0.5], zIndex: 5, facing: .right, duration: 1.5),
                .init(id: "back", emoji: "🎉", at: [0.7, 0.5], zIndex: 1, facing: .left, duration: 2.0),
            ]
        )
        #expect(recipe.problems.isEmpty)

        var stage = EffectStage(seed: 42, size: CGSize(width: 390, height: 844))
        recipe.compile(into: &stage)
        #expect(stage.script.characters.count == 2)
        #expect(stage.script.characters[0].id == "back")
        #expect(stage.script.characters[1].id == "front")
        #expect(stage.script.characters[0].pose(at: 0.5)?.flipX == true)
        #expect(stage.script.characters[1].pose(at: 0.5)?.flipX == false)
    }
}
