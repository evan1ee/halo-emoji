import Foundation
import HaloFXCore
import Testing

/// Registry revision 19: what a character's keyed look, jelly, dissolve, smooth path, afterimages, shadow, extended eases and a
/// glyph layer's own emoji compile to.
@Suite("Emoji look and motion controls (registry 19)")
struct EmojiLookTests {
    private static let size = CGSize(width: 390, height: 844)

    private func script(_ characters: String, layers: String = "[]") throws -> EffectScript {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.look", "meta": { "name": "Look", "origin": "ai" },
          "characters": \(characters), "visual": { "layers": \(layers) } }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let recipe = try EffectRecipeReader.readV5(json: object).get()
        var stage = EffectStage(seed: 9, size: Self.size)
        recipe.compile(into: &stage)
        return stage.script
    }

    @Test("look keys interpolate and hold, like the transform")
    func lookKeys() throws {
        let show = try script("""
        [ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3, "keyframes": [
            { "t": 1, "glow": 1, "glowColor": "#ff0000", "skewX": 0.4, "ease": "linear" },
            { "t": 2, "melt": 0.8, "tint": "#0000ff", "tintAmount": 0.5, "ease": "linear" } ] } ]
        """)
        let track = try #require(show.characters.first)
        #expect(track.pose(at: 0)?.look.isPlain == true)
        let mid = try #require(track.pose(at: 0.5)?.look)
        #expect(abs(mid.glow - 0.5) < 0.01 && abs(mid.skewX - 0.2) < 0.01)
        #expect(mid.glowColor.red > 0.99 && mid.glowColor.green < 0.01, "a fading-in aura keeps its colour")
        let late = try #require(track.pose(at: 2.5)?.look)
        #expect(abs(late.glow - 1) < 0.01 && abs(late.melt - 0.8) < 0.01 && abs(late.tintAmount - 0.5) < 0.01, "holds after the last key")
    }

    @Test("a key that sets only the look or a jelly impulse leaves the motion as it was")
    func lookOnlyKeys() throws {
        let path = #"{ "t": 2, "at": [0.9, 0.5], "ease": "linear" }"#
        let plain = try script(#"[ { "id": "a", "emoji": "😀", "at": [0.1, 0.5], "start": 0, "duration": 3, "keyframes": [ \#(path) ] } ]"#)
        let looked = try script(#"[ { "id": "a", "emoji": "😀", "at": [0.1, 0.5], "start": 0, "duration": 3, "keyframes": [ { "t": 1, "glow": 1, "wobble": 0.5 }, \#(path) ] } ]"#)
        for t in [0.5, 1.0, 1.5] {
            let a = try #require(plain.characters.first?.pose(at: t)), b = try #require(looked.characters.first?.pose(at: t))
            #expect(abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9)
        }
    }

    @Test("a jelly impulse squashes and stretches about the glyph's area and rings out")
    func wobble() throws {
        let show = try script("""
        [ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3, "keyframes": [ { "t": 0.5, "wobble": 1 } ] } ]
        """)
        let track = try #require(show.characters.first)
        let shaken = (0..<40).compactMap { track.pose(at: 0.5 + Double($0) * 0.01) }
        #expect(shaken.contains { abs($0.scaleX - $0.scaleY) > 0.1 }, "visible squash")
        for pose in shaken { #expect(abs(pose.scaleX * pose.scaleY - 1) < 0.02, "area kept") }
        let rest = try #require(track.pose(at: 2.4))
        #expect(abs(rest.scaleX - rest.scaleY) < 0.01, "rung out")
    }

    @Test("a `swap: blend` key dissolves from the previous emoji across its segment; a plain swap still cuts")
    func glyphBlend() throws {
        let show = try script("""
        [ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3, "keyframes": [
            { "t": 1, "scale": 1 }, { "t": 2, "emoji": "😍", "swap": "blend" }, { "t": 2.5, "emoji": "😎" } ] } ]
        """)
        let track = try #require(show.characters.first)
        let mid = try #require(track.pose(at: 1.5))
        #expect(mid.emoji == "😍" && mid.blendFrom == "😀" && abs(mid.blend - 0.5) < 0.05)
        let cut = try #require(track.pose(at: 2.3))
        #expect(cut.blendFrom == nil)
    }

    @Test("`path: smooth` curves through the keyed positions")
    func smoothPath() throws {
        let keys = #"[ { "t": 1, "at": [0.5, 0.2], "ease": "linear" }, { "t": 2, "at": [0.8, 0.5], "ease": "linear" } ]"#
        let straight = try script(#"[ { "id": "a", "emoji": "😀", "at": [0.2, 0.5], "start": 0, "duration": 3, "keyframes": \#(keys) } ]"#)
        let curved = try script(#"[ { "id": "a", "emoji": "😀", "at": [0.2, 0.5], "start": 0, "duration": 3, "path": "smooth", "keyframes": \#(keys) } ]"#)
        let a = try #require(straight.characters.first?.pose(at: 1.5)), b = try #require(curved.characters.first?.pose(at: 1.5))
        #expect(abs(a.x - b.x) + abs(a.y - b.y) > 0.01, "the curve leaves the straight segment")
        let atKey = try #require(curved.characters.first?.pose(at: 1))
        #expect(abs(atKey.x - 0.5) < 0.001 && abs(atKey.y - 0.2) < 0.001, "and still passes through each key")
    }

    @Test("extended eases start at 0 and land at 1", arguments: [CharacterEase.elastic, .bounce, .anticipate, .outExpo, .inOutBack])
    func eases(ease: CharacterEase) {
        #expect(abs(ease.evaluate(0)) < 0.001 && abs(ease.evaluate(1) - 1) < 0.001)
    }

    @Test("afterimages and the contact shadow reach the track; the shadow fades as the character rises")
    func ghostAndShadow() throws {
        let show = try script("""
        [ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "start": 0, "duration": 3,
            "ghost": { "count": 5, "spacing": 0.04, "opacity": 0.5, "tint": "#00ccff" }, "shadow": { "ground": 0.7, "opacity": 0.4 } } ]
        """)
        let track = try #require(show.characters.first)
        #expect(track.ghost?.count == 5 && track.ghost?.tint != nil)
        let shadow = try #require(track.shadow)
        #expect(shadow.placement(feet: 0.7).alpha > shadow.placement(feet: 0.5).alpha)
        #expect(shadow.placement(feet: 0.2).alpha == 0)
    }

    @Test("a glyph layer's own emoji are added to the glyph table and each particle picks one, the same on every run")
    func layerGlyphs() throws {
        let layer = """
        [ { "shape": "glyph", "layer": "front", "count": 24, "fixedCount": true, "colors": ["#ffffff"],
            "emitter": { "type": "point", "at": [0.5, 0.5] }, "velocity": { "speed": 60, "angle": [0, 6.28] },
            "timing": { "delay": 0, "life": 1 }, "size": 30, "glyphs": ["💖", "🍀", "✨"] } ]
        """
        let chars = #"[ { "id": "a", "emoji": "😀", "at": [0.5, 0.5] } ]"#
        let show = try script(chars, layers: layer), again = try script(chars, layers: layer)
        #expect(show.glyphs == ["💖", "🍀", "✨"])
        let picks = Set(show.front.map { Int($0.trail) })
        #expect(picks.isSubset(of: [0, 1, 2]) && picks.count == 3)
        #expect(show.front.map(\.trail) == again.front.map(\.trail))
    }
}
