#if os(macOS)
import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXVisual
import Testing

/// The image measures move with the fault they name, and with nothing else.
@Suite("Image quality measures")
struct EffectImageQualityTests {
    typealias Quality = EffectImageQuality
    static let size = CGSize(width: 390, height: 844)

    /// A 64 x 64 grey picture from a function of the pixel.
    static func picture(_ level: (Int, Int) -> Double) -> Quality.Pixels {
        var rgba: [UInt8] = []
        for y in 0..<64 { for x in 0..<64 { let v = UInt8(min(255, max(0, level(x, y)))); rgba += [v, v, v, 255] } }
        return .init(width: 64, height: 64, rgba: rgba)
    }

    /// A dark-to-light edge `width` pixels wide.
    static func edge(_ width: Double, from low: Double = 20, to high: Double = 220) -> Quality.Pixels {
        picture { x, _ in low + (high - low) * min(1, max(0, (Double(x) - 30) / width)) }
    }

    @Test("an edge is as wide as it was drawn, whatever its contrast; a flat picture has none")
    func edges() throws {
        for width in [1.0, 2, 4, 8] {
            let strong = try #require(Quality.edgeWidth(Self.edge(width))), faint = try #require(Quality.edgeWidth(Self.edge(width, from: 60, to: 140)))
            #expect(abs(strong - width) < 0.15 * width && abs(faint - width) < 0.2 * width, "\(width): \(strong), \(faint)")
        }
        #expect(Quality.edgeWidth(Self.picture { _, _ in 120 }) == nil)
    }

    @Test("burned light is the effect's white, not the artwork's")
    func burned() {
        let half = Self.picture { x, _ in x < 32 ? 255 : 90 }, dark = Self.picture { _, _ in 0 }
        #expect(Quality.burned(half, artwork: dark) == 0.5)
        #expect(Quality.burned(half, artwork: half) == 0, "a white emoji is not burned")
        #expect(Quality.burned(Self.picture { _, _ in 240 }, artwork: dark) == 0)
    }

    static func script(_ keys: [CharacterKeyframe]) -> EffectScript {
        var script = EffectScript()
        script.duration = 1
        script.characters = [CharacterTrack(id: "a", start: 0, end: 1, enterStyle: .none, exitStyle: .none, keyframes: keys)]
        return script
    }

    static func key(_ t: Double, x: Double, opacity: Double = 1) -> CharacterKeyframe {
        CharacterKeyframe(time: t, x: x, y: 0.5, scaleX: 1, scaleY: 1, rotation: 0, opacity: opacity, flipX: false, emoji: "😀", ease: .linear)
    }

    @Test("steps are the distance on screen between two frames that no streak fills, seen through the camera, of what can be seen")
    func steps() throws {
        // Half a stage width at once, every frame: jumps, which leave no streak.
        func hopping(_ opacity: Double = 1) -> EffectScript {
            Self.script((0..<30).flatMap { i -> [CharacterKeyframe] in
                let t = 0.2 + Double(i) / 60, sides = i.isMultiple(of: 2) ? (0.25, 0.75) : (0.75, 0.25)
                return [Self.key(t, x: sides.0, opacity: opacity), Self.key(t + 0.001, x: sides.1, opacity: opacity)]
            })
        }
        let found = Quality.steps(hopping(), size: Self.size, least: 8)
        #expect(found.count >= 28 && found.allSatisfy { $0.character == "a" && abs($0.points - 195) < 0.01 })
        #expect(Quality.steps(hopping(), size: Self.size, least: 196).isEmpty)
        var near = hopping()
        near.camera = .init(zoom: .constant(1.5))
        let first = try #require(Quality.steps(near, size: Self.size, least: 8).first)
        #expect(abs(first.points - 292.5) < 0.01)
        #expect(Quality.steps(hopping(0), size: Self.size, least: 8).isEmpty)
        var shaken = Self.script([Self.key(0, x: 0.5), Self.key(1, x: 0.5)])
        shaken.shakes = EffectScript(effect: "bomb_explosion", seed: 1, size: Self.size, in: .haloEmoji).shakes
        shaken.shakes[0].time = 0.1
        #expect(Quality.steps(shaken, size: Self.size, least: 8).isEmpty, "a shake is meant to jolt")
    }

    #if canImport(Metal)
    @MainActor
    @Test("an emoji four times as large as its artwork keeps its crisp edges, which Canvas does not",
          .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
    func enlarged() throws {
        let stage = CGSize(width: 390, height: 390), scale = Quality.artworkBox / 3 / 96 * 4
        var script = Self.script([Self.key(0, x: 0.5), Self.key(1, x: 0.5)])
        for i in script.characters[0].keyframes.indices { (script.characters[0].keyframes[i].scaleX, script.characters[0].keyframes[i].scaleY) = (scale, scale) }
        func edge(_ pixels: Double, _ backend: EffectBackend) throws -> Double {
            let image = try #require(EffectFrameImage.render(script, at: 0.5, size: stage, scale: pixels, lightMode: false, backend: backend))
            let picture = try #require(Quality.Pixels(image))
            return try #require(Quality.edgeWidth(picture))
        }
        let own = try edge(Quality.artworkBox / (96 * scale), .canvas)
        let metal = Quality.softness(drawn: try edge(2, .compositor), scale: 2, own: own)
        let canvas = Quality.softness(drawn: try edge(2, .canvas), scale: 2, own: own)
        #expect(metal < 1.7 && metal < 0.6 * canvas, "\(metal), Canvas \(canvas)")
    }

    @MainActor
    @Test("a blurred emoji fades out evenly, with no outline of the reads that blur it",
          .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"), arguments: [0.25, 0.6, 1])
    func blurred(amount: Double) throws {
        var script = Self.script([Self.key(0, x: 0.5), Self.key(1, x: 0.5)])
        for i in script.characters[0].keyframes.indices { (script.characters[0].keyframes[i].scaleX, script.characters[0].keyframes[i].scaleY) = (3, 3) }
        var look = CharacterLook()
        look.blur = amount
        script.characters[0].looks = [.init(time: 0, look: look)]
        let image = try #require(EffectFrameImage.render(script, at: 0.5, size: CGSize(width: 390, height: 390), scale: 2, lightMode: false, backend: .compositor))
        let picture = try #require(Quality.Pixels(image))
        // Along the middle row, from outside to the first full brightness: the largest step between two pixels.
        let row = (0..<picture.width / 2).map { Double(picture.rgba[(picture.height / 2 * picture.width + $0) * 4]) }
        let top = try #require(row.max()), end = try #require(row.firstIndex { $0 > 0.9 * top })
        let step = zip(row[..<end], row[1...]).map { abs($1 - $0) }.max() ?? 0
        #expect(step < 0.1 * top, "\(step / top)")
    }

    @Test("the pictures emoji are drawn from are bounded, and the ones in use stay", .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
    func pictures() throws {
        let cache = try #require(EffectGPU.shared.flatMap(EffectMetalCompositor.init(gpu:))).emojiTextures
        let first = try #require(cache.texture(for: "😀"))
        for scalar in 0x1F400..<(0x1F400 + EmojiTextureCache.limit + 6) {
            _ = cache.texture(for: String(try #require(Unicode.Scalar(UInt32(scalar)))))
            #expect(cache.texture(for: "😀") === first)
        }
        #expect(cache.count == EmojiTextureCache.limit)
    }
    #endif

    @Test("the artwork alone keeps poses and camera, and drops every effect and light")
    func artwork() {
        var script = Self.script([Self.key(0, x: 0.2), Self.key(1, x: 0.8)])
        var look = CharacterLook()
        (look.glow, look.blur, look.tintAmount, look.skewX) = (1, 1, 1, 0.3)
        script.characters[0].looks = [.init(time: 0, look: look)]
        script.camera = .init(zoom: .constant(1.4), chromaticAberration: .constant(1))
        script.flashes = [.init(time: 0.2, color: .init(red: 1, green: 1, blue: 1), strength: 0.2, life: 0.1)]
        script.backdrop = 0.6
        let bare = Quality.artwork(script)
        #expect(bare.flashes.isEmpty && bare.backdrop == 0 && bare.camera?.zoom == script.camera?.zoom)
        #expect(bare.camera?.chromaticAberration.value(at: 0) == 0)
        #expect(bare.characters[0].keyframes == script.characters[0].keyframes)
        let left = bare.characters[0].looks[0].look
        #expect(left.glow == 0 && left.blur == 0 && left.tintAmount == 0 && left.skewX == 0.3)
    }
}
#endif
