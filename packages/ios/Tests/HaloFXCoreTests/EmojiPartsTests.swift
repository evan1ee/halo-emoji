import Foundation
import HaloFXCore
import Testing

/// Registry revision 29 (ADR-0047): places on an emoji's own artwork.
@Suite("Places on an emoji (registry 29)")
struct EmojiPartsTests {
    private static let size = CGSize(width: 390, height: 844)

    private func script(_ character: String, _ visual: String) throws -> EffectScript {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.parts", "meta": { "name": "Parts", "origin": "ai" },
          "characters": [ { "id": "a", "at": [0.5, 0.5], "start": 0, "duration": 3, "enter": { "style": "none" }, \(character) } ], "visual": \(visual) }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage = EffectStage(seed: 9, size: Self.size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage)
        return stage.script
    }

    private func reach(_ part: EmojiPart, _ character: String) throws -> SIMD2<Double> {
        try #require(try script(character, "{}").characters.first?.pose(at: 1)).reach(to: part, on: Self.size)
    }

    @Test("a face's own features, whatever its skin tone, and a stated fallback for the rest")
    func table() {
        let face = EmojiLandmarks.of("😀")
        #expect(face.eyeLeft == SIMD2(0.39, 0.40) && face.eyeRight == SIMD2(0.60, 0.40) && face.mouth == SIMD2(0.5, 0.65))
        #expect(EmojiLandmarks.of("👶🏽") == EmojiLandmarks.of("👶") && EmojiLandmarks.of("☺") == EmojiLandmarks.of("☺️"))
        #expect(EmojiLandmarks.of("🙃").mouth.y < EmojiLandmarks.of("🙃").eyeLeft.y, "upside down")
        for emoji in ["🚗", "🏆", "not an emoji"] {
            let other = EmojiLandmarks.of(emoji)
            #expect(other.left < other.eyeLeft.x && other.eyeLeft.x < other.eyeRight.x && other.eyeRight.x < other.right)
            #expect(other.top < other.eyeLeft.y && other.eyeLeft.y < other.mouth.y && other.mouth.y < other.bottom)
        }
    }

    @Test("a place turns, grows, mirrors, squashes and bends with the glyph")
    func poses() throws {
        let still = try reach(.mouth, #""emoji": "😮", "scale": 1"#)
        #expect(abs(still.x) < 1e-9 && abs(still.y - (EmojiLandmarks.of("😮").mouth.y - 0.5) * 96) < 1e-9)
        let turned = try reach(.mouth, #""emoji": "😮", "scale": 2, "rotation": 1.5707963"#)
        #expect(abs(turned.x + still.y * 2) < 1e-4 && abs(turned.y) < 1e-4)
        let left = try reach(.eyeLeft, #""emoji": "😮""#), mirrored = try reach(.eyeLeft, #""emoji": "😮", "keyframes": [ { "t": 0, "flipX": true } ]"#)
        #expect(left.x < 0 && abs(mirrored.x + left.x) < 1e-9)
        let flat = try reach(.top, #""emoji": "😮", "keyframes": [ { "t": 0, "squash": 1 } ]"#), top = try reach(.top, #""emoji": "😮""#)
        #expect(abs(flat.y - top.y * exp(-0.7)) < 1e-6)
        let bent = try reach(.top, #""emoji": "😮", "keyframes": [ { "t": 0, "bend": 1 } ]"#), foot = try reach(.feet, #""emoji": "😮", "keyframes": [ { "t": 0, "bend": 1 } ]"#)
        #expect(bent.x > 25 && abs(foot.x) < 2, "the top leans over, the feet stay")
    }

    @Test("layers, lights and chains stand at the place, and follow a change of face")
    func anchors() throws {
        let show = try script(#""emoji": "😀", "keyframes": [ { "t": 1, "emoji": "🙃" }, { "t": 2, "rotation": 0.5 } ]"#, """
        { "layers": [ { "shape": "glow", "layer": "front", "count": 1, "colors": ["#ffffff"], "emitter": { "type": "point", "at": { "character": "a", "part": "mouth" } },
              "velocity": { "speed": 0, "angle": 0 }, "timing": { "delay": 0.5, "life": 1 }, "size": 10 } ],
          "lights": [ { "at": { "character": "a", "part": "mouth" }, "color": "#ffffff", "intensity": 1, "radius": 100, "start": 0, "end": 3 } ],
          "chains": [ { "look": "tail", "at": { "character": "a", "part": "feet" }, "length": 80, "angle": 1.5 } ] }
        """)
        let pose = try #require(show.characters.first?.pose(at: 0.5)), mouth = pose.reach(to: .mouth, on: Self.size)
        let born = try #require(show.front.first { $0.kind == .glow }).origin
        #expect(abs(born.x - 195 - mouth.x) < 1 && abs(born.y - 422 - mouth.y) < 1)
        #expect(show.pointLights.first?.anchorPart == .mouth)
        #expect(try #require(show.characters.first?.pose(at: 1.5)).reach(to: .mouth, on: Self.size).y < 0, "the other face is upside down")
        let chain = try #require((show.back + show.front).first { $0.chain != nil }?.chain), feet = pose.reach(to: .feet, on: Self.size)
        #expect(abs(Double(chain.points[0].x) - 195 - feet.x) < 1 && abs(Double(chain.points[0].y) - 422 - feet.y) < 1)
    }
}
