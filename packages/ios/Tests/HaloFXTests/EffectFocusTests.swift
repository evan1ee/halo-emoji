import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXDraw
import HaloFXTestSupport
import Testing
@testable import HaloFXVisual

/// Registry 31 (ADR-0050): depth of field.
@Suite("Depth of field")
struct EffectFocusTests {
    private static let size = CGSize(width: 390, height: 844)

    private func script(_ camera: String?, layers: String = "[]") throws -> EffectScript {
        let stage = camera.map { #""stage": {"camera": \#($0)},"# } ?? ""
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.focus", "meta": { "name": "Focus", "origin": "ai" }, \(stage)
          "characters": [ { "id": "near", "emoji": "😀", "at": [0.3, 0.6], "depth": 0.9, "start": 0, "duration": 3 }, { "id": "far", "emoji": "🐱", "at": [0.7, 0.35], "depth": 0.1, "start": 0, "duration": 3 } ],
          "visual": { "layers": \(layers) } }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage5 = EffectStage(seed: 9, size: Self.size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage5)
        return stage5.script
    }

    private func list(_ script: EffectScript, at time: Double) -> FrameList {
        FrameList(script, at: time, size: Self.size, viewport: SIMD2(780, 1688), scale: 2)
    }

    /// The blur each character is drawn with, near then far.
    private func blurs(_ script: EffectScript, at time: Double) -> [Float] {
        let sprites = list(script, at: time).characters
        return ["😀", "🐱"].compactMap { emoji in sprites.first { $0.emoji == emoji }?.uniforms.look1.z }
    }

    @Test("focus moves from one character to another, and a closed aperture keeps both sharp")
    func pulls() throws {
        let show = try script(#"{"focus": {"curve": [[0.5, 0.9], [1.5, 0.1]]}, "aperture": 0.8}"#)
        let before = blurs(show, at: 0.4), after = blurs(show, at: 1.8)
        #expect(before[0] == 0 && before[1] > 0.5 && after[0] > 0.5 && after[1] == 0, "\(before) \(after)")
        #expect(blurs(try script(#"{"focus": 0.9, "aperture": 0}"#), at: 1) == [0, 0])
        let small = blurs(try script(#"{"focus": 0.9, "aperture": 0.2}"#), at: 1), large = blurs(try script(#"{"focus": 0.9, "aperture": 0.9}"#), at: 1)
        #expect(small[1] > 0 && large[1] > small[1])
    }

    @Test("a camera without focus is the plan and the frame it was; focus alone moves nothing")
    func plain() throws {
        #expect(try script(#"{"zoom": 1.2}"#).camera?.focus == nil)
        let sharp = try script(nil), focused = try script(#"{"focus": 0.1}"#)
        #expect(zip(list(sharp, at: 1).characters, list(focused, at: 1).characters).allSatisfy { $0.uniforms.center == $1.uniforms.center && $0.uniforms.size == $1.uniforms.size })
        #expect(list(focused, at: 1).characters.allSatisfy { $0.tag == .plain }, "nothing else needs the depth, so the draws stay together")
    }

    @Test("what a shape loses in strength it gains in area: its light stays about the same")
    @MainActor func light() throws {
        guard let compositor = EffectMetalCompositor.shared else { return }
        for (shape, layer) in [("glow", "back"), ("star", "light"), ("heart", "front"), ("confetti", "front")] {
            let one = ##"[{"shape": "\##(shape)", "layer": "\##(layer)", "count": 1, "colors": ["#808080"], "emitter": {"type": "point", "at": [0.5, 0.8]}, "velocity": {"speed": 0, "angle": 0}, "timing": {"delay": 0, "life": 3}, "size": 24, "modifiers": {"depth": 0.5}}]"##
            func sum(_ camera: String) throws -> Double {
                let show = try script(camera, layers: one)
                let px = try #require(compositor.renderPixels(show, at: 1.4, width: 390, height: 844, scale: 1, lightMode: false, optionalPasses: true))
                var total = 0.0
                for y in 575..<775 { for x in 95..<295 { total += Double(px[(y * 390 + x) * 4]) + Double(px[(y * 390 + x) * 4 + 1]) } }
                return total
            }
            let sharp = try sum(#"{"focus": 0.5, "aperture": 0.6}"#), soft = try sum(#"{"focus": 0.9, "aperture": 0.6}"#)
            #expect(sharp > 1000 && soft / sharp > 0.55 && soft / sharp < 1.6, "\(shape): \(sharp) to \(soft)")
        }
    }

    @Test("both renderers blur alike")
    @MainActor func canvas() throws {
        let show = try script(#"{"focus": 0.9, "aperture": 0.7}"#)
        /// The steepest step along a line across the far character, as a share of full scale.
        func steepest(_ backend: EffectBackend, _ time: Double, _ x: Int, _ y: Int) throws -> Double {
            let image = try #require(EffectFrameImage.render(show, at: time, size: Self.size, scale: 1, lightMode: false, backend: backend))
            var px = [UInt8](repeating: 0, count: 390 * 844 * 4)
            let context = try #require(CGContext(data: &px, width: 390, height: 844, bitsPerComponent: 8, bytesPerRow: 390 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 390, height: 844))
            var most = 0
            for i in (x - 80)..<(x + 80) { most = max(most, abs(Int(px[(y * 390 + i) * 4]) - Int(px[(y * 390 + i + 1) * 4]))) }
            return Double(most) / 255
        }
        for backend in [EffectBackend.compositor, .canvas] {
            let near = try steepest(backend, 1.5, 117, 506), far = try steepest(backend, 1.5, 273, 295)
            #expect(far < 0.12 && near > 0.3, "\(backend): near \(near), far \(far)")
        }
    }

    @Test("elemental materials, blades, chains, and liquids blur when out of focus and stay exact when sharp")
    @MainActor func extendedKinds() throws {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.focus_ext", "meta": { "name": "Focus Ext", "origin": "ai" },
          "stage": { "camera": { "focus": 0.9, "aperture": 0.8 } },
          "characters": [ { "id": "a", "emoji": "😀", "at": [0.5, 0.5], "depth": 0.9, "start": 0, "duration": 3 } ],
          "visual": {
            "layers": [ { "shape": "glow", "material": "volumetricFire", "layer": "back", "count": 1, "colors": ["#ff8020"],
              "emitter": { "type": "point", "at": [0.5, 0.5] }, "velocity": { "speed": 0, "angle": 0 },
              "timing": { "delay": 0, "life": 3 }, "size": 40, "modifiers": { "depth": 0.1 } } ],
            "shapes": [ { "shape": "bloom", "at": [0.5, 0.4], "radius": 60, "count": 6, "colors": ["#ff6090", "#ffffff"],
              "layer": "front", "delay": 0, "life": 3 } ],
            "chains": [ { "look": "rope", "at": [0.5, 0.2], "length": 140, "links": 8, "angle": 0, "width": 8 } ],
            "liquids": [ { "colors": ["#1060d0"], "surface": { "level": 0.75, "amplitude": 0 } } ]
          } }
        """
        let sharpJson = json.replacingOccurrences(of: #""aperture": 0.8"#, with: #""aperture": 0"#)
        func build(_ text: String) throws -> EffectScript {
            let object = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
            var stage5 = EffectStage(seed: 9, size: Self.size)
            try EffectRecipeReader.readV5(json: object).get().compile(into: &stage5)
            return stage5.script
        }
        let blurredList = list(try build(json), at: 1.0)
        let sharpList = list(try build(sharpJson), at: 1.0)

        let fireBlur = try #require(blurredList.back.first { $0.kind == 10 })
        let fireSharp = try #require(sharpList.back.first { $0.kind == 10 })
        #expect(fireBlur.extra.y > 1.5 && fireSharp.extra.y == 1)

        let bladeBlur = try #require(blurredList.front.first { $0.kind == 15 })
        let bladeSharp = try #require(sharpList.front.first { $0.kind == 15 })
        #expect(bladeBlur.mid.w > 0.5 && bladeSharp.mid.w == 0)

        let chainBlur = try #require(blurredList.back.first { $0.kind >= 16 && $0.kind < 17 })
        let chainSharp = try #require(sharpList.back.first { $0.kind >= 16 && $0.kind < 17 })
        #expect(chainBlur.radius > 0.5 && chainSharp.radius == 0)

        let liqBlur = try #require(blurredList.liquidsBehind.first ?? blurredList.liquidsInFront.first)
        let liqSharp = try #require(sharpList.liquidsBehind.first ?? sharpList.liquidsInFront.first)
        #expect(liqBlur.uniforms.edge.w > 0.5 && liqSharp.uniforms.edge.w == 0)

        if let compositor = EffectMetalCompositor.shared {
            let sharpPx = try #require(compositor.renderPixels(try build(sharpJson), at: 1.0, width: 390, height: 844, scale: 1))
            let blurPx = try #require(compositor.renderPixels(try build(json), at: 1.0, width: 390, height: 844, scale: 1))
            #expect(sharpPx != blurPx, "out-of-focus extended kinds must change rendered pixels")
        }
    }

    @Test("includeText emits portable shapes for active text particles and leaves default FrameList untouched")
    func textInstances() {
        struct SolidGlyphs: GlyphRasterizer {
            func rasterize(_ text: String, width: Int, height: Int, maxLines: Int) -> [UInt8]? {
                var buf = [UInt8](repeating: 0, count: width * height)
                for y in (height / 3)..<(2 * height / 3) {
                    for x in (width / 3)..<(2 * width / 3) {
                        buf[y * width + x] = 255
                    }
                }
                return buf
            }
        }
        let glyphs = SolidGlyphs()
        let vp = SIMD2<Float>(390, 844)
        for shape in EffectTextFormation.Shape.allCases {
            let profile = EffectTextFormation.Profile(
                shape: shape, spawn: .popIn, hold: .shimmer, disperse: .floatUp,
                additive: false, colors: [.white], minBackdrop: 0, backdropColor: .black
            )
            let built = EffectTextFormation.build(
                message: "HI", effect: "", seed: 7, size: Self.size,
                intensity: .normal, density: 1, glyphs: glyphs, library: .empty, overrideProfile: profile
            )
            var s = EffectScript()
            s.textParticles = built.particles
            s.textAdditive = false
            let without = FrameList(s, at: 1.5, size: Self.size, viewport: vp, scale: 1)
            let withText = FrameList(s, at: 1.5, size: Self.size, viewport: vp, scale: 1, includeText: true)
            #expect(without.front.isEmpty, "\(shape) should not draw without includeText")
            #expect(!withText.front.isEmpty, "\(shape) should emit text shapes with includeText")
            let softened = withText.front.map { $0.outOfFocus(4) }
            #expect(
                softened.map(\.extra.y) != withText.front.map(\.extra.y)
                    || softened.map(\.radius) != withText.front.map(\.radius),
                "\(shape) text shapes should respond to outOfFocus"
            )
        }
    }
}
