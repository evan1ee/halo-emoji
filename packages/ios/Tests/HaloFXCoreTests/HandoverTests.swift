import Foundation
import HaloFXCore
import Testing

/// `absorb`, `merge`, `split`, `shield`, `carry`, `throw` (registry 22). Whether people tell them apart is a blind review;
/// these tests hold the facts each one promises.
@Suite("Hand-over interactions")
struct HandoverTests {
    static let names = ["absorb", "merge", "split", "shield", "carry", "throw"]
    static let casts = [
        "absorb": #""actor": "a", "target": "b""#, "merge": #""actors": ["a", "b"], "target": "c""#, "split": #""actor": "a", "actors": ["b", "c"]"#,
        "shield": #""actor": "a", "target": "b", "from": "c""#, "carry": #""actor": "a", "target": "b", "to": [0.3, 0.8]"#, "throw": #""actor": "a", "target": "b", "to": [0.8, 0.3]"#,
    ]

    private static func read(_ action: String) throws -> Result<EffectRecipeV5, EffectRecipeReader.Refusal> {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.hands", "meta": { "name": "Hands", "origin": "ai" },
          "characters": [ { "id": "a", "emoji": "🦊", "at": [0.3, 0.6], "start": 0, "duration": 4, "enter": { "style": "none" }, "exit": { "style": "none" } },
                          { "id": "b", "emoji": "🐻", "at": [0.7, 0.6], "start": 0, "duration": 4, "enter": { "style": "none" }, "exit": { "style": "none" } },
                          { "id": "c", "emoji": "🐲", "at": [0.5, 0.3], "start": 0, "duration": 4, "enter": { "style": "none" }, "exit": { "style": "none" } } ],
          "actions": [ { "id": "go", \(action) } ] }
        """
        return EffectRecipeReader.readV5(json: try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]))
    }

    private static func play(_ name: String, _ extra: String = "", seed: UInt64 = 2) throws -> EffectScript {
        var stage = EffectStage(seed: seed, size: SceneAnchorTests.size)
        try read(#""kind": "interaction.action.\#(name)", \#(casts[name]!), "start": 0.5, "duration": 1.6 \#(extra)"#).get().compile(into: &stage)
        return stage.script
    }

    private static func pose(_ script: EffectScript, _ id: String, _ t: Double) throws -> CharacterPose {
        try #require(script.characters.first { $0.id == id }?.pose(at: t))
    }

    @Test("each does what its name says, with the turn at `.peak`")
    func facts() throws {
        func at(_ p: CharacterPose, _ x: Double, _ y: Double, _ within: Double = 0.01) -> Bool { abs(p.x - x) < within && abs(p.y - y) < within }
        let peak = 1.3, end = 2.15

        let absorb = try Self.play("absorb")
        #expect(absorb.timeline.events["go.peak"] == peak)
        #expect(try Self.pose(absorb, "b", peak - 0.1).opacity > 0.9 && Self.pose(absorb, "b", peak + 0.05).opacity == 0 && Self.pose(absorb, "b", 3.5).opacity == 0)
        #expect(try Self.pose(absorb, "a", end).scaleX > 1.1, "and grew")

        let merge = try Self.play("merge")
        #expect(try Self.pose(merge, "c", 0.2).opacity == 0 && Self.pose(merge, "c", peak - 0.05).opacity == 0 && Self.pose(merge, "c", peak + 0.1).opacity > 0.9)
        for id in ["a", "b"] { #expect(try Self.pose(merge, id, 0.2).opacity > 0.9 && Self.pose(merge, id, peak + 0.05).opacity == 0) }

        let split = try Self.play("split")
        #expect(try Self.pose(split, "a", peak + 0.05).opacity == 0)
        for (id, x, y) in [("b", 0.7, 0.6), ("c", 0.5, 0.3)] {
            #expect(try Self.pose(split, id, peak - 0.05).opacity == 0 && Self.pose(split, id, peak + 0.1).opacity > 0.9)
            #expect(try at(Self.pose(split, id, peak + 0.04), 0.3, 0.6, 0.16) && at(Self.pose(split, id, end), x, y))
        }

        // Between the guarded and the threat, then home again.
        let guarding = try Self.pose(try Self.play("shield"), "a", peak - 0.05)
        #expect(hypot(guarding.x - 0.7, guarding.y - 0.6) + hypot(guarding.x - 0.5, guarding.y - 0.3) < hypot(0.2, 0.3) + 0.01)
        #expect(try at(Self.pose(try Self.play("shield"), "a", end), 0.3, 0.6) && at(Self.pose(try Self.play("shield", #", "persist": true"#), "a", 3), guarding.x, guarding.y, 0.06))

        let carry = try Self.play("carry"), held = try Self.pose(carry, "b", 1.7), porter = try Self.pose(carry, "a", 1.7)
        #expect(abs(held.x - porter.x) < 0.01 && held.y < porter.y - 0.04, "on its head")
        #expect(try at(Self.pose(carry, "b", end), 0.3, 0.8) && at(Self.pose(carry, "b", 1.2), 0.7, 0.6))

        let thrown = try Self.play("throw")
        #expect(try Self.pose(thrown, "b", 1.75).y < 0.3, "over the top")
        #expect(try at(Self.pose(thrown, "b", end), 0.8, 0.3) && at(Self.pose(thrown, "b", 3.5), 0.8, 0.3))
    }

    @Test("nobody who can be seen jumps", arguments: names)
    func continuous(_ name: String) throws {
        let script = try Self.play(name)
        for track in script.characters {
            var last: CharacterPose?
            for k in 0...480 {
                let t = Double(k) / 120, now = try #require(track.pose(at: t))
                if let last, last.opacity > 0.5, now.opacity > 0.5 {
                    #expect(hypot(now.x - last.x, now.y - last.y) < 0.045, "\(track.id) at \(t)")
                }
                last = now
            }
        }
    }

    @Test("the light of a hand-over changes with the seed, the motion never does", arguments: names)
    func seeds(_ name: String) throws {
        let a = try Self.play(name), b = try Self.play(name, seed: 3)
        #expect(a.characters.map(\.keyframes) == b.characters.map(\.keyframes))
        if name != "carry" { #expect(!a.light.isEmpty) }
        #expect(a.light.map(\.velocity) == (try Self.play(name)).light.map(\.velocity))
    }

    @Test("without the characters it needs it is refused", arguments: names)
    func cast(_ name: String) throws {
        for cast in [#""actor": "a""#, #""actor": "a", "target": "a", "to": [0.5, 0.5]"#, #""actors": ["a", "b"]"#, #""actor": "a", "actors": ["a", "b"]"#, #""actors": ["a", "b"], "target": "b""#] {
            guard case let .failure(refusal) = try Self.read(#""kind": "interaction.action.\#(name)", \#(cast), "start": 0.5, "duration": 1"#) else { Issue.record("\(name) played with \(cast)"); continue }
            #expect(refusal.problems.contains { $0.contains("(S19)") })
        }
    }
}
