import SwiftUI
import HaloFXCore

/// Canvas drawing of `CharacterLook` (registry revision 19): shear, luminance-keeping tint, silhouette aura, defocus, and
/// the wave (row slices) and melt (column slices) warps; and the characters' contact shadows. The compositor draws the
/// same look in `haloCompSpriteFragment`; where both warps are keyed, Canvas draws the melt only.
extension EffectRenderer {
    static func drawLookGlyph(_ emoji: String, in rect: CGRect, look: CharacterLook, time: Double, context: GraphicsContext) {
        var ctx = context
        let side = rect.width
        if look.skewX != 0 || look.skewY != 0 {
            ctx.translateBy(x: rect.midX, y: rect.midY)
            ctx.concatenate(CGAffineTransform(a: 1, b: look.skewY, c: look.skewX, d: 1, tx: 0, ty: 0))
            ctx.translateBy(x: -rect.midX, y: -rect.midY)
        }
        #if canImport(CoreText) && canImport(CoreGraphics)
        guard let cgImage = EmojiGlyphCache.shared.image(for: emoji) else {
            let fallback = ctx.resolve(Text(emoji).font(.system(size: side * 0.82)))
            ctx.draw(fallback, at: CGPoint(x: rect.midX, y: rect.midY))
            return
        }
        let image = Image(decorative: cgImage, scale: 1.0)
        if look.isPlain {
            ctx.draw(image, in: rect)
            return
        }
        if look.glow > 0.004 {
            var aura = ctx
            let c = look.glowColor
            aura.addFilter(.colorMatrix(lookMatrix([0, 0, 0, 0, Float(c.red), 0, 0, 0, 0, Float(c.green),
                                                    0, 0, 0, 0, Float(c.blue), 0, 0, 0, Float(min(1.6, 0.6 + look.glow)), 0])))
            aura.addFilter(.blur(radius: side * (0.05 + 0.1 * look.glow)))
            aura.opacity *= min(1, look.glow * 1.3) * c.opacity
            aura.blendMode = .plusLighter
            aura.draw(image, in: rect.insetBy(dx: -side * 0.08 * look.glow, dy: -side * 0.08 * look.glow))
        }
        if look.blur > 0.004 { ctx.addFilter(.blur(radius: side * 0.08 * look.blur)) }
        if look.tintAmount > 0.004 {
            let k = Float(look.tintAmount), t = look.tint
            func row(_ tc: Double, _ own: Int) -> (Float, Float, Float) {
                let w: [Float] = [0.299, 0.587, 0.114]
                var r = (0..<3).map { Float(tc) * 1.25 * w[$0] * k }
                r[own] += 1 - k
                return (r[0], r[1], r[2])
            }
            let r = row(t.red, 0), g = row(t.green, 1), b = row(t.blue, 2)
            ctx.addFilter(.colorMatrix(lookMatrix([r.0, r.1, r.2, 0, 0, g.0, g.1, g.2, 0, 0, b.0, b.1, b.2, 0, 0, 0, 0, 0, 1, 0])))
        }
        if look.melt > 0.004 {
            // Columns sag from 35 % down, each by its own amount, so the lower half drips.
            let columns = 18, top = rect.minY + rect.height * 0.35
            let w = rect.width / Double(columns)
            let sag = look.melt * side * 0.08
            for i in 0..<columns {
                let stretch = 1 + look.melt * (0.35 + 0.9 * lookHash(Double(i)))
                let x = rect.minX + Double(i) * w - 0.5
                var upper = ctx
                upper.clip(to: Path(CGRect(x: x, y: rect.minY - side, width: w + 1, height: top + sag - rect.minY + side)))
                upper.translateBy(x: 0, y: sag)
                upper.draw(image, in: rect)
                var lower = ctx
                lower.clip(to: Path(CGRect(x: x, y: top + sag, width: w + 1, height: side * 3)))
                lower.translateBy(x: 0, y: top + sag)
                lower.scaleBy(x: 1, y: stretch)
                lower.translateBy(x: 0, y: -top)
                lower.draw(image, in: rect)
            }
            return
        }
        if look.wave > 0.004 {
            let rows = 24
            let h = rect.height / Double(rows)
            for i in 0..<rows {
                let v = (Double(i) + 0.5) / Double(rows)
                var strip = ctx
                strip.clip(to: Path(CGRect(x: rect.minX - side, y: rect.minY + Double(i) * h - 0.5, width: rect.width + 2 * side,
                                           height: h + 1)))
                strip.translateBy(x: look.wave * side * 0.07 * sin(v * 14 + time * 9), y: 0)
                strip.draw(image, in: rect)
            }
            return
        }
        ctx.draw(image, in: rect)
        #else
        let fallback = ctx.resolve(Text(emoji).font(.system(size: side * 0.82)))
        ctx.draw(fallback, at: CGPoint(x: rect.midX, y: rect.midY))
        #endif
    }

    /// A 4×5 colour matrix from its 20 entries, row by row.
    static func lookMatrix(_ v: [Float]) -> ColorMatrix {
        var m = ColorMatrix()
        (m.r1, m.r2, m.r3, m.r4, m.r5) = (v[0], v[1], v[2], v[3], v[4])
        (m.g1, m.g2, m.g3, m.g4, m.g5) = (v[5], v[6], v[7], v[8], v[9])
        (m.b1, m.b2, m.b3, m.b4, m.b5) = (v[10], v[11], v[12], v[13], v[14])
        (m.a1, m.a2, m.a3, m.a4, m.a5) = (v[15], v[16], v[17], v[18], v[19])
        return m
    }

    static func lookHash(_ x: Double) -> Double {
        let v = sin(x * 12.9898) * 43758.5453
        return v - floor(v)
    }
}

extension EffectRenderer {
    /// A character's shadow on the ground, thrown by a light that `casts`: its silhouette, laid over from its feet.
    struct CastShadow {
        var emoji: String
        var feet: CGPoint
        /// Across, along the ground toward the viewer, and how far it leans away from the light: shares of the glyph.
        var width: Double
        var length: Double
        var shear: Double
        var opacity: Double
        var blur: Double
        var tag: EffectScene.Tag

        /// Where a glyph's feet are in its square, measured: 0.85 standing animals and people, 0.82 faces.
        static let feet = 0.845
    }

    static func castShadows(_ script: EffectScript, at time: Double, size: CGSize) -> [CastShadow] {
        guard script.pointLights.contains(where: { $0.casts != nil && $0.isActive(at: time) }) else { return [] }
        var out: [CastShadow] = []
        let side = emojiBaseDesignSize * min(size.width, size.height) / EffectLimits.designWidth
        for light in script.pointLights where light.isActive(at: time) {
            guard let dark = light.casts else { continue }
            let from = center(of: light, script, at: time, size: size), radius = light.radius.value(at: time)
            for track in script.characters where track.id != light.anchorCharacter {
                guard let pose = track.pose(at: time), pose.opacity > 0.01, abs(pose.scaleX) > 0.02 else { continue }
                var feet = CGPoint(x: pose.x * size.width + (0.5 - pose.anchorX) * side * pose.scaleX,
                                   y: pose.y * size.height + (CastShadow.feet - pose.anchorY) * side * pose.scaleY)
                let lifted = feet.y
                if let ground = track.shadow { feet.y = max(feet.y, ground.placement(feet: feet.y / size.height).y * size.height) }
                let height = feet.y - from.y, away = feet.x - from.x, reach = hypot(height, away)
                // A light on the ground or under it throws nothing on the ground.
                guard height > side * 0.15, reach < radius else { continue }
                let near = pow(1 - reach / radius, max(light.falloff, 0.25)), level = min(1, light.intensity.value(at: time) * near * 1.3)
                // The lower the light, the longer the shadow; one further off is softer.
                let long = min(1.25, max(0.3, 0.62 * side / height + 0.22))
                let gap = (feet.y - lifted) / side
                let opacity = dark * level * pose.opacity / (1 + gap * 2)
                guard opacity > 0.01 else { continue }
                out.append(.init(emoji: pose.emoji, feet: feet, width: abs(pose.scaleX), length: long * abs(pose.scaleY),
                                 shear: min(1.7, max(-1.7, away / height)) * long * 1.1, opacity: opacity,
                                 blur: min(1, 0.22 + 0.5 * reach / radius + gap), tag: .init(track)))
            }
        }
        return out
    }

    /// Canvas: the glyph blackened, softened, and laid over.
    static func drawCastShadows(_ script: EffectScript, at time: Double, in context: GraphicsContext, size: CGSize, scene: EffectScene?) {
        #if canImport(CoreText) && canImport(CoreGraphics)
        let side = emojiBaseDesignSize * min(size.width, size.height) / EffectLimits.designWidth
        for shadow in castShadows(script, at: time, size: size) {
            guard let glyph = EmojiGlyphCache.shared.image(for: shadow.emoji) else { continue }
            var local = scene?.context(shadow.tag, in: context, size: size) ?? context
            local.opacity = shadow.opacity
            local.addFilter(.colorMatrix(lookMatrix([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0])))
            local.addFilter(.blur(radius: side * 0.06 * shadow.blur))
            local.concatenate(CGAffineTransform(a: shadow.width, b: 0, c: -shadow.shear, d: -shadow.length, tx: shadow.feet.x, ty: shadow.feet.y))
            local.draw(Image(decorative: glyph, scale: 1), in: CGRect(x: -side / 2, y: -side * CastShadow.feet, width: side, height: side))
        }
        #endif
    }
}

extension EffectSoftShape {
    /// Soft contact shadows under the characters that have one: three nested ellipses with radial falloff.
    package static func characterShadows(_ script: EffectScript, at time: Double, size: CGSize) -> [Self] {
        characterShadows(script.characters, at: time, size: size)
    }

    static func characterShadows(_ characters: [CharacterTrack], at time: Double, size: CGSize) -> [Self] {
        var out: [Self] = []
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = 96.0 * stageScale
        for track in characters {
            guard let shadow = track.shadow, let pose = track.pose(at: time), pose.opacity > 0.01 else { continue }
            let feet = pose.y + (1 - pose.anchorY) * baseSide * pose.scaleY / size.height
            let place = shadow.placement(feet: feet)
            let alpha = place.alpha * pose.opacity
            guard alpha > 0.01 else { continue }
            let cx = pose.x * size.width + (0.5 - pose.anchorX) * baseSide * pose.scaleX
            let cy = place.y * size.height
            let rx = baseSide * 0.42 * abs(pose.scaleX) * place.width
            for (k, a) in [(1.0, 0.35), (0.7, 0.35), (0.42, 0.4)] {
                let outline = (0..<28).map { i -> CGPoint in
                    let th = Double(i) / 28 * 2 * .pi
                    return CGPoint(x: cx + cos(th) * rx * k, y: cy + sin(th) * rx * k * 0.18)
                }
                out.append(.ramped(outline, Color(red: 0.02, green: 0.01, blue: 0.04).opacity(alpha * a),
                                   Ramp(radial: true, from: CGPoint(x: cx, y: cy), to: CGPoint(x: cx + rx * k, y: cy),
                                        alpha0: 1, at1: 0.5, alpha1: 0.6, at2: 0.8, alpha2: 0.25)))
            }
        }
        return out
    }
}
