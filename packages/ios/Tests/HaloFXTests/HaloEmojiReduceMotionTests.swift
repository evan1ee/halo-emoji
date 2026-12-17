import Foundation
import Testing
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime

/// Reader's choice for the Halo Emoji v1.0 catalogue (AGENTS.md rule 3, HALO_EMOJI_ACCEPTANCE "Performance & Accessibility"):
/// with Reduce Motion the reader sees one still that still says what the effect is, a native emoji on stage, never a frame
/// of anonymous debris after the emoji has gone; and Schema 5 `quality.poster`, `envelope` and `loop` reach the plan.
@Suite("Halo Emoji Reduce Motion and Schema 5 audio shape")
struct HaloEmojiReduceMotionTests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("the Reduce Motion still shows a native emoji, without flashes or shakes", arguments: HaloEmojiCatalogueBook.orderedIDs)
    func still(id: String) {
        let script = EffectScript(effect: id, seed: 42, size: Self.phone, in: .haloEmoji)
        let poster = ExperienceSession.posterTime(script)
        #expect(poster > 0 && poster < script.duration, "\(id) poster at \(poster)s of \(script.duration)s")
        let visible = script.characters.compactMap { $0.pose(at: poster) }.filter { $0.opacity > 0.5 }
        #expect(!visible.isEmpty, "\(id): no native emoji on stage in the Reduce Motion still at \(poster)s")
        let still = ExperienceSession.still(script)
        #expect(still.flashes.isEmpty && still.shakes.isEmpty)
    }

    static func recipe(_ extra: [String: Any]) throws -> EffectScript {
        var json: [String: Any] = [
            "format": "halo-emoji.recipe", "schema": 5, "id": "shape_probe",
            "characters": [["id": "a", "emoji": "🙂", "at": [0.5, 0.5], "duration": 2.0]],
        ]
        json.merge(extra) { $1 }
        let recipe = EffectRecipeV5.parse(json: json)
        var library = EffectLibrary.empty
        try library.register(.recipeV5(recipe, as: recipe.id))
        return EffectScript(effect: recipe.id, seed: 1, size: phone, in: library)
    }

    @Test("Schema 5 audio `envelope` and `loop.until` become the cue's shape; `quality.poster` the Reduce Motion still")
    func schemaFields() throws {
        let script = try Self.recipe([
            "audio": ["tracks": [["events": [
                ["t": 0.2, "sound": "whistle", "gain": 0.5, "loop": ["until": 0.9], "envelope": ["attack": 0.01, "release": 0.05]],
                ["t": 0.3, "sound": "pop"],
            ]]]],
            "quality": ["poster": 0.4],
        ])
        let whistle = try #require(script.cues.first { $0.kind == .whistle })
        #expect(whistle.shape == .init(attack: 0.01, release: 0.05, loopUntil: 0.9, crossfade: 0.02))
        #expect(script.cues.first { $0.kind == .pop }?.shape == nil, "an unshaped cue stays unshaped")
        #expect(script.posterTime == 0.4)
        #expect(try Self.recipe([:]).posterTime == nil, "no poster: the runtime picks the fullest moment")
    }
}
