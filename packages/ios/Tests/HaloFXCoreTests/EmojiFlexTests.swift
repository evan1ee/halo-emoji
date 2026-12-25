import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// Registry revision 28 (ADR-0046): bending, puffing and squashing a character's glyph, and a body that follows its feet loosely.
@Suite("Emoji flex and jiggle (registry 28)")
struct EmojiFlexTests {
    private static let size = CGSize(width: 390, height: 844)

    private func script(_ character: String, size: CGSize = Self.size) throws -> EffectScript {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.flex", "meta": { "name": "Flex", "origin": "ai" },
          "characters": [ { "id": "a", "emoji": "😀", "start": 0, "duration": 3, "enter": { "style": "none" }, \(character) } ] }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage = EffectStage(seed: 9, size: size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage)
        return stage.script
    }

    private func track(_ character: String, size: CGSize = Self.size) throws -> CharacterTrack {
        try #require(try script(character, size: size).characters.first)
    }

    private static let hop = """
    "at": [0.2, 0.6], "keyframes": [ { "t": 0, "at": [0.2, 0.6] }, { "t": 0.4, "at": [0.8, 0.6], "ease": "linear" } ]
    """

    @Test("flex keys interpolate and hold, and leave the motion alone")
    func keys() throws {
        let a = try track("""
        "at": [0.5, 0.5], "keyframes": [ { "t": 1, "bend": 0.8, "bulge": -0.4, "ease": "linear" }, { "t": 2, "bend": -0.2, "ease": "linear" } ]
        """)
        #expect(a.pose(at: 0)?.flex == CharacterFlex())
        let mid = try #require(a.pose(at: 0.5)), late = try #require(a.pose(at: 2.5))
        #expect(abs(mid.flex.bend - 0.4) < 1e-9 && abs(mid.flex.bulge + 0.2) < 1e-9)
        #expect(abs(late.flex.bend + 0.2) < 1e-9 && abs(late.flex.bulge + 0.4) < 1e-9, "a key keeps what it does not set")
        #expect(mid.x == 0.5 && mid.scaleX == 1 && a.keyframes.count == 1, "no motion key is added")
    }

    @Test("a squash keeps the area, along any direction", arguments: [0.0, 0.5, 0.9, 1.5708, 2.4])
    func squash(angle: Double) throws {
        for amount in [-1.0, -0.4, 0.5, 1.0] {
            let pose = try #require(try track("""
            "at": [0.5, 0.5], "keyframes": [ { "t": 0, "squash": \(amount), "squashAngle": \(angle) } ]
            """).pose(at: 1))
            // scale · shear, as the renderers apply them.
            let l = pose.look, area = pose.scaleX * pose.scaleY * (1 - l.skewX * l.skewY)
            #expect(abs(area - 1) < 1e-9)
            let along = SIMD2(pose.scaleX * (cos(angle) + l.skewX * sin(angle)), pose.scaleY * (l.skewY * cos(angle) + sin(angle)))
            #expect(abs((along * along).sum().squareRoot() - exp(-0.7 * amount)) < 1e-9, "shorter along the direction")
            #expect(abs(along.x * sin(angle) - along.y * cos(angle)) < 1e-9, "and still pointing that way")
        }
    }

    @Test("a loose body trails its feet, swings past and settles")
    func jiggle() throws {
        let loose = try track(Self.hop + #", "jiggle": 1"#), stiff = try track(Self.hop)
        #expect(stiff.sway == nil)
        let bend = { (t: Double) in loose.pose(at: t)?.flex.bend ?? .nan }
        #expect(bend(0) == 0)
        #expect(bend(0.07) < -0.2, "moving right, its top is still on the left")
        let after: [Double] = (40...70).map { bend(Double($0) / 100) }
        #expect((after.max() ?? 0) > 0.15, "stopped, it swings on to the right")
        #expect(abs(bend(2.9)) < 0.02, "and comes to rest")
        for t in [0.12, 0.4, 0.7] { #expect(loose.pose(at: t)?.x == stiff.pose(at: t)?.x, "the feet are where the recipe put them") }
    }

    @Test("looseness scales with `jiggle`, a mirrored character swings the same way on stage, and a cut does not throw the body")
    func jiggleRules() throws {
        let full = try #require(try track(Self.hop + #", "jiggle": 1"#).sway), half = try #require(try track(Self.hop + #", "jiggle": 0.5"#).sway)
        #expect(zip(full.offsets, half.offsets).allSatisfy { abs($0.x * 0.5 - $1.x) < 1e-5 })
        let right = try track(Self.hop + #", "jiggle": 1"#)
        let mirrored = try track(#""at": [0.2, 0.6], "jiggle": 1, "keyframes": [ { "t": 0, "at": [0.2, 0.6], "flipX": true }, { "t": 0.4, "at": [0.8, 0.6], "ease": "linear" } ]"#)
        #expect(abs((right.pose(at: 0.12)?.flex.bend ?? 0) + (mirrored.pose(at: 0.12)?.flex.bend ?? 0)) < 1e-6)
        let cut = try #require(try track(#""at": [0.2, 0.6], "jiggle": 1, "keyframes": [ { "t": 0.5, "at": [0.2, 0.6] }, { "t": 0.501, "at": [0.8, 0.2] } ]"#).sway)
        #expect(cut.offsets.allSatisfy { abs($0.x) < 0.1 && abs($0.y) < 0.1 })
        let grown = try #require(try track(#""at": [0.5, 0.6], "scale": 0.5, "jiggle": 1, "keyframes": [ { "t": 0.4, "scale": 2.5 } ]"#).sway)
        #expect(grown.offsets.allSatisfy { $0 == .zero }, "growing on the spot is not a move")
    }

    @Test("a phone and a tablet bend alike, and a plan without either is what it was")
    func plans() throws {
        let phone = try track(Self.hop + #", "jiggle": 1"#), large = try track(Self.hop + #", "jiggle": 1"#, size: CGSize(width: 780, height: 1688))
        for t in stride(from: 0.0, to: 1.5, by: 0.1) {
            #expect(abs((phone.pose(at: t)?.flex.bend ?? 0) - (large.pose(at: t)?.flex.bend ?? 1)) < 1e-3)
        }
        let plain = try track(Self.hop)
        for child in Mirror(reflecting: plain).children where ["flexes", "sway"].contains(child.label) {
            #expect(PlanHash.isOmitted(label: child.label, value: child.value))
        }
    }
}
