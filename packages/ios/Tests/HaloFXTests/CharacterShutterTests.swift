#if os(macOS)
import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXDraw
import HaloFXVisual
import Testing

/// Fast emoji leave a streak on the frame, and nothing else changes (ADR-0045).
@Suite("Motion blur on characters")
struct CharacterShutterTests {
    typealias Quality = EffectImageQuality
    static let size = CGSize(width: 390, height: 844)

    static func script(_ keys: [CharacterKeyframe]) -> EffectScript { EffectImageQualityTests.script(keys) }
    static func key(_ t: Double, x: Double = 0.5, turn: Double = 0) -> CharacterKeyframe {
        CharacterKeyframe(time: t, x: x, y: 0.5, scaleX: 1, scaleY: 1, rotation: turn, opacity: 1, flipX: false, emoji: "😀", ease: .linear)
    }

    /// `points` a frame to the right for half a second, from the middle of the left half.
    static func moving(_ points: Double) -> EffectScript {
        script([key(0, x: 0.1), key(0.5, x: 0.1 + points * 30 / 390), key(1, x: 0.1 + points * 30 / 390)])
    }

    static func streak(_ script: EffectScript, at time: Double = 0.25) -> Double {
        CharacterShutter.streak(script.characters[0], in: script, at: time, size: size)
    }

    @Test("the streak is as long as the way of one frame, seen through the camera; what the eye can follow has none")
    func length() {
        #expect(abs(Self.streak(Self.moving(10)) - 10) < 0.01)
        #expect(Self.streak(Self.moving(2.9)) == 0)
        #expect(Self.streak(Self.moving(10), at: 0.8) == 0, "it has stopped")
        var near = Self.moving(10)
        near.camera = .init(zoom: .constant(2))
        #expect(abs(Self.streak(near) - 20) < 0.01)
        // The camera goes with it: on screen it stands still.
        var tracked = Self.moving(10)
        var pan = EffectCurve.constant(0), there = pan.keys[0]
        (there.t, there.value) = (0.5, 300 / 390.0)
        pan.keys.append(there)
        tracked.camera = .init(panX: pan)
        #expect(Self.streak(tracked) < 0.01)
    }

    @Test("a jump is a cut, not a streak, and is still counted as strobing")
    func cuts() {
        // To the other side and back, each within a millisecond.
        let hops = (0..<20).flatMap { i in
            let t = 0.2 + Double(i) / 60, sides = i.isMultiple(of: 2) ? (0.3, 0.7) : (0.7, 0.3)
            return [Self.key(t, x: sides.0), Self.key(t + 0.001, x: sides.1)]
        }
        let jumping = Self.script(hops)
        #expect((0..<20).allSatisfy { Self.streak(jumping, at: 0.2 + Double($0) / 60) == 0 })
        #expect(Quality.steps(jumping, size: Self.size, least: 12).count >= 18)
        #expect(Quality.steps(Self.moving(10), size: Self.size, least: 1).allSatisfy { $0.time < 0.03 || $0.time > 0.48 }, "streaks meet")
    }

    #if canImport(Metal)
    /// Pixels the edges of the drawn emoji take from nothing to solid along the row and the column through its middle, both ends together,
    /// and all of its opacity.
    private func edges(_ script: EffectScript, at time: Double, optional: Bool = true) throws -> (across: Int, down: Int, ink: Double) {
        let w = 780, h = 1688
        let bytes = try #require(EffectMetalCompositor.shared?.renderPixels(script, at: time, width: w, height: h, scale: 2, optionalPasses: optional))
        func alpha(_ x: Int, _ y: Int) -> Int { Int(bytes[(y * w + x) * 4 + 3]) }
        let pose = try #require(script.characters[0].pose(at: time)), x = Int(pose.x * 780), y = Int(pose.y * 1688)
        func soft(_ line: [Int]) -> Int { line.filter { $0 > 4 && $0 < 250 }.count }
        let ink = stride(from: 3, to: bytes.count, by: 4).reduce(0) { $0 + Int(bytes[$1]) }
        return (soft((0..<w).map { alpha($0, y) }), soft((0..<h).map { alpha(x, $0) }), Double(ink) / 255)
    }

    @MainActor
    @Test("the picture is spread along the way and hardly elsewhere, and none of it is lost", .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
    func spread() throws {
        let fast = Self.moving(10), still = try edges(fast, at: 0.8), moving = try edges(fast, at: 0.25)
        #expect(still.across <= 4 && still.down <= 4, "\(still)")
        // Twenty pixels at each of two ends.
        #expect((36...46).contains(moving.across), "\(moving)")
        #expect(moving.down <= 16, "\(moving)")
        #expect(abs(moving.ink / still.ink - 1) < 0.01, "\(moving) from \(still)")
        #expect(try edges(fast, at: 0.25, optional: false).across <= 4, "a phone short of time, and reduced motion, do without")
    }

    @MainActor
    @Test("a slow emoji is drawn exactly as without a shutter", .enabled(if: EffectMetalCompositor.shared != nil, "needs a GPU"))
    func slow() throws {
        let compositor = try #require(EffectMetalCompositor.shared)
        func drawn(_ shutter: Bool) -> [UInt8]? {
            compositor.renderPixels(Self.moving(2.5), at: 0.25, width: 390, height: 844, scale: 1, optionalPasses: shutter)
        }
        #expect(drawn(true) != nil && drawn(true) == drawn(false))
    }
    #endif

    @Test("a spin streaks at the rim and not at the hub")
    func spin() throws {
        let script = Self.script([Self.key(0), Self.key(1, turn: 20)])
        let sprite = try #require(FrameList(script, at: 0.5, size: Self.size, viewport: SIMD2(390, 844), scale: 1).characters.first).uniforms
        func way(_ u: Float, _ v: Float) -> Float {
            let d = SIMD2(sprite.smear0.x, sprite.smear0.y) + SIMD2(sprite.smear0.z, sprite.smear0.w) * u + SIMD2(sprite.smear1.x, sprite.smear1.y) * v
            return (d.x * d.x + d.y * d.y).squareRoot()
        }
        #expect(way(0.5, 0.5) < 0.001 && way(0.95, 0.5) > 0.1, "\(sprite.smear0) \(sprite.smear1)")
    }

    @Test("fast glyph particles and emoji fragments leave a streak, slow ones and reduced motion do not")
    func particlesAndFragments() throws {
        var fastGlyph = EffectScript()
        fastGlyph.glyphs = ["🔥"]
        fastGlyph.front = [EffectScript.Particle(
            kind: .glyph, color: .white, origin: CGPoint(x: 100, y: 400),
            velocity: EffectVector(dx: 720, dy: 0), delay: 0, life: 1, size: 40
        )]
        var slowGlyph = EffectScript()
        slowGlyph.glyphs = ["🔥"]
        slowGlyph.front = [EffectScript.Particle(
            kind: .glyph, color: .white, origin: CGPoint(x: 100, y: 400),
            velocity: EffectVector(dx: 120, dy: 0), delay: 0, life: 1, size: 40
        )]
        let vp = SIMD2<Float>(390, 844)
        let fastOn = try #require(FrameList(fastGlyph, at: 0.25, size: Self.size, viewport: vp, scale: 1, optionalPasses: true).glyphs.first)
        let fastOff = try #require(FrameList(fastGlyph, at: 0.25, size: Self.size, viewport: vp, scale: 1, optionalPasses: false).glyphs.first)
        let slowOn = try #require(FrameList(slowGlyph, at: 0.25, size: Self.size, viewport: vp, scale: 1, optionalPasses: true).glyphs.first)
        #expect(fastOn.smear1.z > 9, "fast glyph should streak: \(fastOn.smear1.z)")
        #expect(fastOff.smear1.z == 0, "optionalPasses false disables glyph streak")
        #expect(slowOn.smear1.z == 0, "slow glyph should stay crisp")

        var fragScript = EffectScript()
        fragScript.emojiFragments = [EffectScript.EmojiFragment(
            emoji: "😀", uvMin: SIMD2(0, 0), uvMax: SIMD2(0.5, 0.5),
            origin: CGPoint(x: 150, y: 400), velocity: EffectVector(dx: 720, dy: 0),
            gravity: 0, drag: 0, delay: 0, life: 1, size: 40, spin: 0
        )]
        let fragOn = try #require(FrameList(fragScript, at: 0.25, size: Self.size, viewport: vp, scale: 1, optionalPasses: true).characters.first)
        let fragOff = try #require(FrameList(fragScript, at: 0.25, size: Self.size, viewport: vp, scale: 1, optionalPasses: false).characters.first)
        #expect(fragOn.uniforms.smear1.z > 9, "fast fragment should streak: \(fragOn.uniforms.smear1.z)")
        #expect(fragOff.uniforms.smear1.z == 0, "optionalPasses false disables fragment streak")
    }

    #if canImport(Metal)
    @MainActor
    private func canvasAlphaSpanX(_ script: EffectScript, at time: Double, optionalPasses: Bool = true) throws -> Int {
        let img = try #require(EffectFrameImage.render(script, at: time, size: Self.size, scale: 1, lightMode: false,
                                                       backend: .canvas, optionalPasses: optionalPasses))
        var bytes = [UInt8](repeating: 0, count: img.width * img.height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try #require(CGContext(data: &bytes, width: img.width, height: img.height, bitsPerComponent: 8,
                                         bytesPerRow: img.width * 4, space: space,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        var minX = img.width, maxX = -1
        for y in 0..<img.height {
            for x in 0..<img.width {
                let i = (y * img.width + x) * 4
                let lit = Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2])
                if lit > 30 {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                }
            }
        }
        return maxX >= minX ? (maxX - minX + 1) : 0
    }

    @MainActor
    @Test("Canvas fallback streaks fast characters, glyph particles, and fragments while keeping reduced motion sharp")
    func canvasShutterParity() throws {
        let fast = Self.moving(12)
        let streakedChar = try canvasAlphaSpanX(fast, at: 0.25, optionalPasses: true)
        let sharpChar = try canvasAlphaSpanX(fast, at: 0.25, optionalPasses: false)
        #expect(streakedChar > sharpChar + 4, "Canvas character should streak: \(streakedChar) vs \(sharpChar)")

        let slow = Self.moving(2.0)
        #expect(try canvasAlphaSpanX(slow, at: 0.25, optionalPasses: true) == canvasAlphaSpanX(slow, at: 0.25, optionalPasses: false))

        var fastGlyph = EffectScript()
        fastGlyph.glyphs = ["🔥"]
        fastGlyph.front = [EffectScript.Particle(
            kind: .glyph, color: .white, origin: CGPoint(x: 100, y: 400),
            velocity: EffectVector(dx: 900, dy: 0), delay: 0, life: 1, size: 48
        )]
        #expect(try canvasAlphaSpanX(fastGlyph, at: 0.2, optionalPasses: true) > canvasAlphaSpanX(fastGlyph, at: 0.2, optionalPasses: false) + 4)

        var fragScript = EffectScript()
        fragScript.emojiFragments = [EffectScript.EmojiFragment(
            emoji: "😀", uvMin: SIMD2(0, 0), uvMax: SIMD2(0.5, 0.5),
            origin: CGPoint(x: 120, y: 400), velocity: EffectVector(dx: 900, dy: 0),
            gravity: 0, drag: 0, delay: 0, life: 1, size: 48, spin: 0
        )]
        #expect(try canvasAlphaSpanX(fragScript, at: 0.2, optionalPasses: true) > canvasAlphaSpanX(fragScript, at: 0.2, optionalPasses: false) + 4)
    }
    #endif
}
#endif
