import Foundation
@testable import HaloFXCore
import HaloFXTestSupport
import Testing

@Suite("Characters that touch (registry 35)")
struct EmojiContactTests {
    private static let size = CGSize(width: 390, height: 844)

    private func cast(_ a: String, _ b: String, actions: String = "[]", size: CGSize = Self.size) throws -> (tracks: [String: CharacterTrack], events: [String: InteractionEvent]) {
        func one(_ id: String, _ x: Double, _ more: String) -> String {
            #"{ "id": "\#(id)", "emoji": "😀", "at": [\#(x), 0.5], "scale": 1.5, "start": 0, "duration": 3, "enter": { "style": "none" }, "exit": { "style": "none" }\#(more) }"#
        }
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.contact", "meta": { "name": "Contact", "origin": "ai" },
          "characters": [ \(one("a", 0.25, a)), \(one("b", 0.75, b)) ], "actions": \(actions) }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage = EffectStage(seed: 3, size: size)
        let events = try EffectRecipeReader.readV5(json: object).get().compile(into: &stage)
        return (Dictionary(uniqueKeysWithValues: stage.script.characters.map { ($0.id, $0) }), events)
    }

    /// Points by which two outlines overlap; below 0, the gap between them.
    private func overlap(_ a: CharacterPose, _ b: CharacterPose, on size: CGSize = Self.size) -> Double {
        let p = CharacterPress.Outline(a, on: size), q = CharacterPress.Outline(b, on: size), d = q.middle - p.middle
        let squared: SIMD2<Double> = d * d
        let length: Double = squared.sum().squareRoot()
        let n: SIMD2<Double> = d / length
        let reach: Double = p.extent(n) + q.extent(n)
        return reach - length
    }

    /// `b` walks into `a` and out again.
    private let into = #", "keyframes": [ { "t": 1, "at": [0.4, 0.5] }, { "t": 2, "at": [0.75, 0.5] } ]"#

    @Test("only two that both have `contact`, and do meet, are changed")
    func optIn() throws {
        let plain = try cast("", into).tracks, alone = try cast(#", "contact": 1"#, into).tracks
        #expect(alone == plain)
        let apart = try cast(#", "contact": 1"#, #", "contact": 1"#).tracks
        #expect(apart == (try cast("", "").tracks))
        let track = try #require(plain["a"])
        for child in Mirror(reflecting: track).children where child.label == "press" { #expect(PlanHash.isOmitted(label: "press", value: child.value)) }
    }

    /// How far two of `softness` stay sunk into each other.
    private func sunk(_ a: CharacterPose, _ b: CharacterPose, _ softness: Double, on size: CGSize = Self.size) -> Double {
        let p = CharacterPress.Outline(a, on: size), q = CharacterPress.Outline(b, on: size), d = q.middle - p.middle
        let squared: SIMD2<Double> = d * d
        let n: SIMD2<Double> = d / squared.sum().squareRoot()
        let reach: Double = p.extent(n) + q.extent(n)
        return reach * CharacterPress.sink * softness
    }

    @Test("they meet at their outlines, the soft ones a little sunk in, and are left alone before and after", arguments: [0, 0.5, 1.0])
    func outlines(softness: Double) throws {
        let c = #", "contact": \#(softness)"#
        let plain = try cast("", into).tracks, solid = try cast(c, c + into).tracks
        let before = overlap(try #require(plain["a"]?.pose(at: 1)), try #require(plain["b"]?.pose(at: 1)))
        #expect(before > 40)
        let a = try #require(solid["a"]?.pose(at: 1)), b = try #require(solid["b"]?.pose(at: 1))
        let off: Double = overlap(a, b) - sunk(a, b, softness)
        #expect(abs(off) < 2)
        #expect(solid["b"]?.pose(at: 0.2) == plain["b"]?.pose(at: 0.2))
        #expect(solid["b"]?.pose(at: 2.8) == plain["b"]?.pose(at: 2.8))
        // Hard ones keep their shape and give way; soft ones stay and are flattened between them.
        let was = try #require(plain["a"]?.pose(at: 1))
        if softness == 0 {
            #expect(a.scaleX == was.scaleX && a.x < was.x - 0.03)
        } else {
            #expect(a.scaleX < was.scaleX && a.scaleY > was.scaleY)
        }
    }

    @Test("a turned or mirrored face is flattened along the line between them all the same")
    func turned() throws {
        let c = #", "contact": 1"#
        for turn in [0.7, -1.2, 1.5708, 3.0] {
            for flip in ["right", "left"] {
                let tracks = try cast(c + #", "rotation": \#(turn), "facing": "\#(flip)""#, c + into).tracks
                let a = try #require(tracks["a"]?.pose(at: 1)), b = try #require(tracks["b"]?.pose(at: 1))
                let off: Double = overlap(a, b) - sunk(a, b, 1)
                #expect(abs(off) < 4, "turned \(turn), facing \(flip): \(off)")
            }
        }
    }

    @Test("nothing jumps: a touch begins and ends as smoothly as the move that makes it")
    func smooth() throws {
        let c = #", "contact": 0.5"#
        let plain = try #require(try cast("", into).tracks["b"]), solid = try #require(try cast(c, c + into).tracks["b"])
        func largest(_ track: CharacterTrack) -> Double {
            let step: Double = 1.0 / 60
            var most: Double = 0
            for time in stride(from: 0.0, to: 2.9, by: step) {
                let now: Double = track.pose(at: time)?.x ?? 0
                let next: Double = track.pose(at: time + step)?.x ?? 0
                most = max(most, abs(next - now))
            }
            return most
        }
        #expect(largest(solid) <= largest(plain) * 1.2)
    }

    @Test("a blow lands where the outlines meet, and pushes the one it hits")
    func blow() throws {
        let attack = #"[ { "kind": "interaction.action.attack", "actor": "a", "target": "b", "start": 0.5, "duration": 1, "emits": "hit" } ]"#
        let c = #", "contact": 0.4"#
        let plain = try cast("", "", actions: attack), solid = try cast(c, c, actions: attack)
        let hit = try #require(solid.events["hit"]), a = try #require(solid.tracks["a"]?.pose(at: hit.time)), b = try #require(solid.tracks["b"]?.pose(at: hit.time))
        let edge = CharacterPress.Outline(b, on: Self.size)
        let left: Double = edge.middle.x - edge.extent(SIMD2<Double>(-1, 0))
        let off: Double = hit.x * 390 - left
        #expect(abs(off) < 8)
        #expect(a.x < hit.x && hit.x < b.x)
        #expect(b.x > (try #require(plain.tracks["b"]?.pose(at: hit.time))).x)
        #expect(plain.events["hit"]?.time == hit.time)
    }

    @Test("two on the same spot part, and a wide stage changes nothing about it")
    func sameSpot() throws {
        let wide = CGSize(width: 1024, height: 768), c = #", "contact": 0.5"#
        let over = #", "keyframes": [ { "t": 1, "at": [0.25, 0.5] } ]"#
        let tracks = try cast(c, c + over, size: wide).tracks
        let a = try #require(tracks["a"]?.pose(at: 2)), b = try #require(tracks["b"]?.pose(at: 2))
        let off: Double = overlap(a, b, on: wide) - sunk(a, b, 0.5, on: wide)
        #expect(abs(off) < 3)
        #expect(a.x.isFinite && b.x.isFinite)
        #expect(a.x != b.x)
    }
}
