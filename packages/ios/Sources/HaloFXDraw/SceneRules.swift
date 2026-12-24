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

/// A rectangle of whole pixels.
package struct PixelRect: Equatable, Sendable {
    package var x: Int
    package var y: Int
    package var width: Int
    package var height: Int

    package init(x: Int, y: Int, width: Int, height: Int) { (self.x, self.y, self.width, self.height) = (x, y, width, height) }

    /// The whole pixels that hold the edges given, cut to `bounds`; nil when nothing is left.
    package init?(left: Double, top: Double, right: Double, bottom: Double, within bounds: PixelRect) {
        let l = max(left.rounded(.down), Double(bounds.x)), t = max(top.rounded(.down), Double(bounds.y))
        let r = min(right.rounded(.up), Double(bounds.x + bounds.width)), b = min(bottom.rounded(.up), Double(bounds.y + bounds.height))
        guard r - l >= 1, b - t >= 1 else { return nil }
        self.init(x: Int(l), y: Int(t), width: Int(r - l), height: Int(b - t))
    }
}

/// What one frame cuts things to and where it puts them by depth (`visual.masks`, `stage.camera.depth`, ADR-0037), for every
/// backend. Nil for a show that uses neither, which is then drawn exactly as before.
package struct EffectScene {
    package typealias Tag = SceneTag

    package let parallax: EffectScript.Parallax?
    /// What is in focus; nil: everything. The GPU's frame list has it worked in (`FocusRules`), Canvas asks here.
    package let lens: EffectScript.Camera.Focus.Lens?
    /// The masks as they appear on screen, before the camera moves the whole picture; nil while one cuts nothing.
    package let cuts: [EffectScript.Mask.Cut?]
    package let shake: EffectVector

    package init?(_ script: EffectScript, at time: Double, size: CGSize, shake: EffectVector) {
        let parallax = EffectScript.Parallax(script.camera, at: time, size: size)
        let lens = script.camera?.focus?.lens(at: time, size: size)
        guard !script.masks.isEmpty || parallax != nil || lens != nil else { return nil }
        self.parallax = parallax
        self.lens = lens
        self.shake = shake
        cuts = script.masks.map { mask in
            guard var cut = mask.cut(at: time) else { return nil }
            let (k, offset) = parallax?.place(mask.planeDepth) ?? (1, .zero)
            cut.center = CGPoint(x: (cut.center.x + shake.dx) * k + offset.dx, y: (cut.center.y + shake.dy) * k + offset.dy)
            if cut.radius.isFinite { cut.radius *= k }
            (cut.travel, cut.width, cut.soft) = (cut.travel * k, cut.width * k, max(0.5, cut.soft * k))
            return cut
        }
    }

    package func cut(_ tag: Tag) -> EffectScript.Mask.Cut? { tag.mask.flatMap { cuts.indices.contains($0) ? cuts[$0] : nil } }

    package func place(_ tag: Tag) -> (scale: Double, offset: EffectVector)? {
        guard let parallax else { return nil }
        let place = parallax.place(tag.depth)
        return abs(place.scale - 1) < 1e-6 && abs(place.offset.dx) < 1e-4 && abs(place.offset.dy) < 1e-4 ? nil : place
    }

    // MARK: GPU

    /// `SceneUniforms` in the shader: lengths in pixels.
    package struct Uniforms {
        /// (scale, x, y, how many corners)
        package var place = SIMD4<Float>(1, 0, 0, 0)
        /// (centre x, y, radius or travel, half width)
        package var shape = SIMD4<Float>.zero
        /// (cos, sin, softness, 0 none, 1 circle, 2 ring, 3 edge, 4 path; negative keeps the outside)
        package var more = SIMD4<Float>.zero
        package var corners: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
            = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)

        package init() {}
    }

    /// Nil when the thing is neither cut nor moved now, so it takes the plain shaders.
    package func uniforms(_ tag: Tag, scale: Double) -> Uniforms? {
        let cut = cut(tag), place = place(tag)
        guard cut != nil || place != nil else { return nil }
        var u = Uniforms()
        if let place { u.place = SIMD4(Float(place.scale), Float(place.offset.dx * scale), Float(place.offset.dy * scale), 0) }
        if let cut {
            let kind: Float = switch cut.kind { case .circle: 1; case .ring: 2; case .edge: 3; case .path: 4 }
            u.shape = SIMD4(Float(cut.center.x * scale), Float(cut.center.y * scale), Float((cut.kind == .edge ? cut.travel : cut.radius) * scale),
                            Float(cut.width / 2 * scale))
            u.more = SIMD4(Float(cos(cut.angle)), Float(sin(cut.angle)), Float(cut.soft * scale), cut.outside ? -kind : kind)
            if cut.kind == .path {
                let outline = cut.outline.prefix(16)
                u.place.w = Float(outline.count)
                withUnsafeMutableBytes(of: &u.corners) { raw in
                    let floats = raw.bindMemory(to: SIMD2<Float>.self)
                    for (i, p) in outline.enumerated() { floats[i] = SIMD2(Float(p.x * scale), Float(p.y * scale)) }
                }
            }
        }
        return u
    }

    /// The part of a `width` by `height` picture a mask leaves anything in, pixels: nothing else of the thing needs shading.
    /// Never empty, since an encoder takes no empty rectangle; a pixel too many is still cut by the shader.
    package func window(_ tag: Tag, scale: Double, width: Int, height: Int) -> PixelRect {
        let all = PixelRect(x: 0, y: 0, width: width, height: height)
        guard width > 0, height > 0, let cut = cut(tag), !cut.outside, cut.kind != .edge else { return all }
        let reach = (cut.radius + cut.width / 2 + cut.soft) * scale + 2
        let left, top, right, bottom: Double
        if cut.kind == .path {
            let v = cut.outline, pad = cut.soft * scale + 2
            guard let l = v.map(\.x).min(), let r = v.map(\.x).max(), let t = v.map(\.y).min(), let b = v.map(\.y).max() else { return all }
            (left, top, right, bottom) = (l * scale - pad, t * scale - pad, r * scale + pad, b * scale + pad)
        } else {
            let x = cut.center.x * scale, y = cut.center.y * scale
            (left, top, right, bottom) = (x - reach, y - reach, x + reach, y + reach)
        }
        guard left.isFinite, top.isFinite, right.isFinite, bottom.isFinite else { return all }
        return PixelRect(left: left, top: top, right: right, bottom: bottom, within: all) ?? PixelRect(x: 0, y: 0, width: 1, height: 1)
    }
}
