#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

/// One emoji glyph particle as a textured quad: the pop-in with overshoot, the swell on each beat and the fade over the last
/// 30 % of `EffectRenderer.drawGlyph`, in drawable pixels.
package struct GlyphSprite {
    package var emoji: String
    package var center: SIMD2<Float>
    package var side: Float
    package var rotation: Float
    package var opacity: Float
    package var flip: Bool
    package var tag = SceneTag.plain
    /// Pixels out of focus.
    package var blur: Float = 0
    /// Shutter streak coefficients (`CharacterShutter.smear`).
    package var smear0: SIMD4<Float> = .zero
    package var smear1: SIMD4<Float> = .zero

    /// Nil when the glyph is lettering rather than an emoji (lettering stays on Canvas, `EffectBackend.isComposited`).
    package init?(_ p: EffectScript.Particle, glyphs: [String], age: Double, progress: Double, center: CGPoint, offset: EffectVector,
                  scale: Double) {
        guard !glyphs.isEmpty else { return nil }
        let glyph = glyphs[min(max(Int(p.trail), 0), glyphs.count - 1)]
        guard GlyphSprite.isEmoji(glyph) else { return nil }
        let late = min(1, age / 0.25) - 1
        var k = p.size / 64 * (1 + 2.2 * late * late * late + 1.2 * late * late)
        for beat in p.beats {
            let since = age - beat
            if since >= 0, since < 0.2 { k *= 1 + 0.2 * sin(since / 0.2 * .pi) }
        }
        let turn = p.orientToPath ? ShapeBuilder.heading(p, age: age) : (p.spin != 0 ? p.spin * age + p.phase : 0)
        emoji = glyph
        self.center = SIMD2(Float((center.x + offset.dx) * scale), Float((center.y + offset.dy) * scale))
        // A 64-point emoji's em box: the cached raster draws the glyph at 0.78 of its square.
        side = Float(64 / 0.78 * k * scale)
        rotation = Float(turn)
        opacity = Float(progress < 0.7 ? 1 : (1 - progress) / 0.3)
        flip = p.flip < 0
    }

    /// The quad the sprite pipeline draws.
    package func uniforms(viewport: SIMD2<Float>) -> SpriteUniforms {
        var u = SpriteUniforms(viewport: viewport, center: center, size: SIMD2(side, side), anchor: SIMD2(0.5, 0.5),
                               scale: SIMD2(flip ? -1 : 1, 1), rotation: rotation, opacity: opacity, tint: SIMD4(1, 1, 1, 1),
                               uvRect: SIMD4(0, 0, 1, 1))
        u.smear0 = smear0
        u.smear1 = smear1
        u.defocus(blur)
        return u
    }

    package static func isEmoji(_ glyph: String) -> Bool {
        glyph.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
    }
}

