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

/// Depth of field as every GPU draws it (ADR-0050): no pass over the picture, each thing is drawn softer, wider and thinner, so
/// its light stays the same and a small one becomes the disc a lens makes of it.
extension ShapeInstance {
    /// This shape `blur` pixels out of focus. Solid shapes carry the width of their soft edge in `extra.y`, which is 1 when sharp.
    /// Blades, chains and the noise-drawn elements (kinds 10 to 16) stay as they are.
    package func outOfFocus(_ blur: Float) -> ShapeInstance {
        guard blur > 0 else { return self }
        var out = self
        func thin(_ k: Float) {
            out.inner.w *= k
            // The other alphas: one of a colour, or two of a profile.
            switch kind {
            case 1: out.mid.w *= k
            case 2, 9: (out.mid.y, out.mid.w) = (mid.y * k, mid.w * k)
            case 3: (out.mid.x, out.mid.y, out.mid.z) = (mid.x * k, mid.y * k, mid.z * k)
            default: break
            }
        }
        /// What is left of the strength of a shape `long` by `wide` (half its sides) once its light is spread: its area against the
        /// volume of the roof the soft edge makes over it, a ridge with half a cone at each end.
        func spread(_ long: Float, _ wide: Float) -> Float {
            let b = max(0.5, wide), ridge = max(0, long - b), area = 4 * ridge * b + .pi * b * b
            guard blur > b else { return area / (area + .pi * blur * blur / 3) }
            let reach = b + blur, top = reach / (2 * blur), roof = (2 * ridge * reach + .pi / 3 * reach * reach) * top
            // The edge's S-curve takes some of what lies low.
            return min(1, area / roof * (1 + 0.5 * (blur - b) / reach))
        }
        switch kind {
        case 0:
            let long = to - from
            out.extra.y = 2 * blur
            thin(spread((long * long).sum().squareRoot() / 2 + radius, radius))
        case 4, 9:
            let box = to - from
            out.extra.y = 2 * blur
            out.radius = blur
            thin(spread(max(box.x, box.y) * 0.45, min(box.x, box.y) * 0.45))
        case 6:
            out.extra.y = 2 * blur
            out.radius = radius + blur
            thin(spread(pad.x * 3, max(0.75, pad.y / 2)))
        case 8:
            out.extra.y = 2 * blur
            out.radius = radius + blur
        case 7:
            // The shader spreads its rays.
            out.extra.y = 2 * blur
            out.radius = radius + 2 * blur
        case 1, 2, 3, 5:
            // Soft already: wider, and thinner by as much.
            let wide = kind == 5 ? blur * 0.6 : blur, r = max(radius, 0.5)
            out.radius = radius + wide
            thin(pow(r / (r + wide), 2))
        case 10, 11, 12, 13, 14:
            // Elemental materials: widen and thin while signalling blur in `extra.y`.
            let r = max(radius, 0.5)
            out.extra.y = 1 + 2 * blur
            out.radius = radius + blur
            out.inner.w *= pow(r / (r + blur), 2)
        case 15:
            // Blades: store blur in unread `mid.w`.
            let d = to - from
            let halfLen = (d * d).sum().squareRoot() * 0.5
            out.mid.w = blur
            out.inner.w *= spread(halfLen, max(radius, 0.5))
        case let k where k >= 16 && k < 17:
            // Chains: store blur in unread `radius` (half-widths live in `extra.z`/`extra.w`).
            let d = to - from
            let halfLen = (d * d).sum().squareRoot() * 0.5
            out.radius = blur
            out.inner.w *= spread(halfLen, max(extra.z, extra.w))
        default: break
        }
        return out
    }
}

extension SpriteUniforms {
    /// This glyph `blur` pixels out of focus, on top of its own `blur`.
    package mutating func defocus(_ blur: Float) {
        let side = max(1, max(size.x * abs(scale.x), size.y * abs(scale.y)))
        // The shader's 1 is six hundredths of the square.
        let more = min(blur * 0.85 / side, 0.3)
        guard more > 0.002 else { return }
        look1.z = (look1.z * look1.z + pow(more / 0.06, 2)).squareRoot()
        look0.z = min(1.4, look0.z + more * 2)
    }
}

extension FrameList {
    /// Everything at its depth, seen through `lens`.
    mutating func focus(through lens: EffectScript.Camera.Focus.Lens, scale: Double) {
        func blur(_ tag: SceneTag) -> Float { Float(lens.blur(tag.depth) * scale) }
        func soften(_ shapes: inout [ShapeInstance], _ tags: [SceneTag]) {
            for i in shapes.indices where i < tags.count { shapes[i] = shapes[i].outOfFocus(blur(tags[i])) }
        }
        soften(&back, backTags)
        soften(&light, lightTags)
        soften(&front, frontTags)
        soften(&shadows, shadowTags)
        for i in characters.indices { characters[i].uniforms.defocus(blur(characters[i].tag)) }
        for i in glyphs.indices { glyphs[i].blur = blur(glyphs[i].tag) }
        let lBlur = Float(lens.blur(0.5) * scale)
        if lBlur > 0 {
            let expand = Int(ceil(Double(lBlur)))
            func widen(_ r: PixelRect, viewport: SIMD2<Float>) -> PixelRect {
                let vw = Int(viewport.x), vh = Int(viewport.y)
                let x0 = max(0, r.x - expand), y0 = max(0, r.y - expand)
                let x1 = min(vw, r.x + r.width + expand), y1 = min(vh, r.y + r.height + expand)
                return PixelRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
            }
            for i in liquidsBehind.indices {
                liquidsBehind[i].uniforms.edge.w = lBlur
                let vp = liquidsBehind[i].uniforms.viewport
                liquidsBehind[i].area = widen(liquidsBehind[i].area, viewport: vp)
                if let copy = liquidsBehind[i].copy { liquidsBehind[i].copy = widen(copy, viewport: vp) }
            }
            for i in liquidsInFront.indices {
                liquidsInFront[i].uniforms.edge.w = lBlur
                let vp = liquidsInFront[i].uniforms.viewport
                liquidsInFront[i].area = widen(liquidsInFront[i].area, viewport: vp)
                if let copy = liquidsInFront[i].copy { liquidsInFront[i].copy = widen(copy, viewport: vp) }
            }
        }
    }

    /// Forgets depths nothing else asks for: things with one tag are drawn in one go.
    mutating func flatten() {
        func flat(_ tags: inout [SceneTag]) { for i in tags.indices { tags[i].depth = nil } }
        flat(&backTags)
        flat(&lightTags)
        flat(&frontTags)
        flat(&shadowTags)
        for i in characters.indices { characters[i].tag.depth = nil }
        for i in glyphs.indices { glyphs[i].tag.depth = nil }
    }
}
