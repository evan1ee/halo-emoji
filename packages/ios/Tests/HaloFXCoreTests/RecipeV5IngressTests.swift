import Foundation
@testable import HaloFXCore
import HaloFXTestSupport
import Testing

@Suite("Halo Emoji Phase 6 Recipe Integration (End-to-End JSON Ingress)")
struct RecipeV5IngressTests {
    static let root = GoldenPlans.url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let showcaseFiles = [
        "recipes/examples/angry-reaction.v5.json",
        "recipes/examples/bomb-explosion.v5.json",
        "recipes/examples/celebration.v5.json",
        "recipes/examples/electric-power.v5.json",
        "recipes/examples/emoji-fight.v5.json",
        "recipes/examples/firecracker.v5.json",
        "recipes/examples/laughing-reaction.v5.json",
        "recipes/examples/love.v5.json",
        "recipes/examples/red-envelope-rain.v5.json",
        "recipes/examples/rose-presentation.v5.json",
    ]

    @Test("All 10 showcase v5 JSON files load via EffectRecipeReader.readAny and compile deterministically")
    func allShowcaseRecipesLoadAndCompile() throws {
        for rel in Self.showcaseFiles {
            let url = Self.root.appendingPathComponent(rel)
            let data = try Data(contentsOf: url)
            let result = EffectRecipeReader.readAny(data)
            guard case let .success(definition) = result else {
                Issue.record("\(rel) refused: \(result)")
                continue
            }

            var library = EffectLibrary.empty
            try library.register(definition)

            let size = CGSize(width: 390, height: 844)
            let scriptA = EffectScript(effect: definition.id, seed: 42, size: size, in: library)
            let scriptB = EffectScript(effect: definition.id, seed: 42, size: size, in: library)

            #expect(!scriptA.characters.isEmpty, "\(rel) should compose at least one emoji character")
            #expect(scriptA.duration > 0.5 && scriptA.duration <= EffectLimits.maximumDuration, "\(rel) duration \(scriptA.duration)")
            #expect(scriptA.particleCount <= EffectBudget.standard.peakParticles, "\(rel) exceeded particle budget")
            #expect(scriptA.characters == scriptB.characters, "\(rel) character tracks must be deterministic")
            #expect(scriptA.cues == scriptB.cues, "\(rel) audio cues must be deterministic")
            #expect(scriptA.haptics == scriptB.haptics, "\(rel) haptics must be deterministic")
        }
    }

    @Test("EffectRecipeReader.readAny refuses invalid v5 JSON with declared fallback intact")
    func invalidV5RefusalPreservesFallback() {
        let badJSON = """
        {
          "format": "halo-emoji.recipe",
          "schema": 5,
          "id": "test.bad",
          "meta": { "name": "Bad" },
          "requires": { "registry": 14, "capabilities": ["emoji.character"], "fallback": "confetti" },
          "characters": [{ "id": "c1", "emoji": "not-an-emoji", "at": [0.5, 0.5] }]
        }
        """
        let result = EffectRecipeReader.readAny(Data(badJSON.utf8))
        guard case let .failure(refusal) = result else {
            Issue.record("Expected invalid v5 recipe to be refused")
            return
        }
        #expect(refusal.fallback == "confetti")
        #expect(!refusal.problems.isEmpty)
    }
}
