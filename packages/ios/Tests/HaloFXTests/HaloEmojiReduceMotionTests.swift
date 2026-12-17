import Foundation
import Testing
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime

/// Reader's choice for the Halo Emoji v1.0 catalogue (AGENTS.md rule 3, HALO_EMOJI_ACCEPTANCE "Performance & Accessibility"):
/// with Reduce Motion the reader sees one still that still says what the effect is, a native emoji on stage, never a frame
/// of anonymous debris after the emoji has gone; and Schema 5 `quality.poster`, `envelope`, `loop`, `variants`, pitch ranges,
/// `gainJitter` and `timingJitter` reach the plan, drawn from the audio stream so one seed always plays the same cues.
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

    static func recipe(_ extra: [String: Any], seed: UInt64 = 1) throws -> EffectScript {
        var json: [String: Any] = [
            "format": "halo-emoji.recipe", "schema": 5, "id": "shape_probe",
            "characters": [["id": "a", "emoji": "🙂", "at": [0.5, 0.5], "duration": 2.0]],
        ]
        json.merge(extra) { $1 }
        let recipe = EffectRecipeV5.parse(json: json)
        var library = EffectLibrary.empty
        try library.register(.recipeV5(recipe, as: recipe.id))
        return EffectScript(effect: recipe.id, seed: seed, size: phone, in: library)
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

    static func track(_ events: [[String: Any]]) -> [String: Any] {
        ["audio": ["tracks": [["events": events]]], "fx": [["fx": "fx.magic.sparkles", "at": [0.5, 0.5], "start": 0.1, "duration": 1.0]]]
    }

    static let seeds: [UInt64] = Array(1...64)

    @Test("a Schema 5 pitch range is drawn per seed inside [low, high]; a fixed pitch never varies")
    func pitchRange() throws {
        var pitches: Set<Double> = []
        for seed in Self.seeds {
            let script = try Self.recipe(Self.track([["t": 0.2, "sound": "pop", "pitch": [0.9, 1.1]], ["t": 0.4, "sound": "chime", "pitch": 1.2]]), seed: seed)
            let pop = try #require(script.cues.first { $0.kind == .pop })
            #expect(pop.pitch >= 0.9 && pop.pitch <= 1.1)
            #expect(script.cues.first { $0.kind == .chime }?.pitch == 1.2)
            pitches.insert(pop.pitch)
        }
        #expect(pitches.count > Self.seeds.count / 2, "the pitch range varies across seeds (\(pitches.count) distinct)")
        #expect((pitches.min() ?? 1) < 0.95 && (pitches.max() ?? 1) > 1.05, "draws cover the range")
    }

    @Test("Schema 5 `variants` pick a voice per seed by weight; a zero weight never plays")
    func variantWeights() throws {
        var counts: [EffectScript.Cue.Kind: Int] = [:]
        for seed in Self.seeds {
            let script = try Self.recipe(Self.track([["t": 0.2, "sound": "boom", "variants": [
                ["sound": "pop", "weight": 1], ["sound": "clap", "weight": 3], ["sound": "gong", "weight": 0],
            ]]]), seed: seed)
            #expect(script.cues.count == 1)
            if let kind = script.cues.first?.kind { counts[kind, default: 0] += 1 }
        }
        #expect(counts[.gong] == nil && counts[.boom] == nil, "zero weight and `sound` beside `variants` never play: \(counts)")
        #expect((counts[.pop] ?? 0) > 4 && (counts[.clap] ?? 0) > (counts[.pop] ?? 0), "weights shape the pick: \(counts)")
    }

    @Test("Schema 5 `gainJitter` and `timingJitter` vary each seed within their bounds; Schema 3/4 limits cap larger asks")
    func jitter() throws {
        var times: Set<Double> = [], levels: Set<Double> = []
        for seed in Self.seeds {
            let script = try Self.recipe(Self.track([
                ["t": 0.5, "sound": "pop", "gain": 0.6, "gainJitter": 0.2, "timingJitter": 0.02],
                ["t": 1.0, "sound": "clap", "gain": 0.6, "gainJitter": 5, "timingJitter": 2],
            ]), seed: seed)
            let pop = try #require(script.cues.first { $0.kind == .pop })
            let clap = try #require(script.cues.first { $0.kind == .clap })
            #expect(abs(pop.time - 0.5) <= 0.02 + 1e-9)
            #expect(abs(clap.time - 1.0) <= EffectRecipe.maxTimingJitter + 1e-9, "timing jitter is capped (\(clap.time))")
            let loud = Self.loudness
            #expect(pop.intensity >= 0.6 * 0.8 * loud - 1e-9 && pop.intensity <= 0.6 * 1.2 * loud + 1e-9)
            #expect(clap.intensity >= 0.6 * (1 - EffectRecipe.maxGainJitter) * loud - 1e-9
                    && clap.intensity <= 0.6 * (1 + EffectRecipe.maxGainJitter) * loud + 1e-9, "gain jitter is capped")
            times.insert(pop.time)
            levels.insert(pop.intensity)
        }
        #expect(times.count > Self.seeds.count / 2 && levels.count > Self.seeds.count / 2)
        let plain = try Self.recipe(Self.track([["t": 0.5, "sound": "pop", "gain": 0.6]]), seed: 9)
        #expect(plain.cues.first?.time == 0.5 && plain.cues.first?.intensity == 0.6 * Self.loudness, "no jitter, no drift")
    }

    static var loudness: Double { EffectStage(seed: 0, size: phone).intensity.loudness }

    @Test("Schema 5 sound variation is deterministic per seed and never moves the picture")
    func soundVariationIsDeterministicAndIsolated() throws {
        let varied = Self.track([
            ["t": 0.2, "variants": [["sound": "pop"], ["sound": "clap"]], "pitch": [0.9, 1.1], "gainJitter": 0.2, "timingJitter": 0.02],
            ["t": 0.6, "sound": "chime", "pitch": [0.95, 1.05]],
        ])
        let fixed = Self.track([["t": 0.2, "sound": "pop"], ["t": 0.6, "sound": "chime"]])
        for seed: UInt64 in [3, 11, 42] {
            let a = try Self.recipe(varied, seed: seed), b = try Self.recipe(varied, seed: seed), plain = try Self.recipe(fixed, seed: seed)
            #expect(a.cues == b.cues, "same seed, same cues")
            let particles: (EffectScript) -> [Double] = { s in (s.back + s.light + s.front).flatMap { [$0.origin.x, $0.origin.y, $0.delay, $0.size] } }
            #expect(!particles(a).isEmpty && particles(a) == particles(plain), "sound draws come from their own stream")
            #expect(a.cues.map(\.variation) == plain.cues.map(\.variation))
        }
    }
}
