import Foundation
import HaloFXCore
import simd
import SwiftUI

/// What one frame cuts things to and where it puts them by depth (`visual.masks`, `stage.camera.depth`, ADR-0037), for both
/// backends. Nil for a show that uses neither, which is then drawn exactly as before.
package struct EffectScene {
    /// The mask and depth of one thing that is drawn.
    package struct Tag: Hashable, Sendable {
        package var mask: Int?
        package var depth: Double?

        package init(_ mask: Int?, _ depth: Double?) { (self.mask, self.depth) = (mask, depth) }
        package init(_ p: EffectScript.Particle) { self.init(p.maskIndex, p.planeDepth) }
        package init(_ c: CharacterTrack) { self.init(c.maskIndex, c.planeDepth) }
        package init(_ f: EffectScript.EmojiFragment) { self.init(f.maskIndex, f.planeDepth) }

        package static let plain = Tag(nil, nil)
    }

    private let parallax: EffectScript.Parallax?
    /// The masks as they appear on screen, before the camera moves the whole picture; nil while one cuts nothing.
    private let cuts: [EffectScript.Mask.Cut?]
    private let shake: CGVector

    package init?(_ script: EffectScript, at time: Double, size: CGSize, shake: CGVector) {
        let parallax = EffectScript.Parallax(script.camera, at: time, size: size)
        guard !script.masks.isEmpty || parallax != nil else { return nil }
        self.parallax = parallax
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

    private func cut(_ tag: Tag) -> EffectScript.Mask.Cut? { tag.mask.flatMap { cuts.indices.contains($0) ? cuts[$0] : nil } }

    private func place(_ tag: Tag) -> (scale: Double, offset: EffectVector)? {
        guard let parallax else { return nil }
        let place = parallax.place(tag.depth)
        return abs(place.scale - 1) < 1e-6 && abs(place.offset.dx) < 1e-4 && abs(place.offset.dy) < 1e-4 ? nil : place
    }

    // MARK: Compositor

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
    package func window(_ tag: Tag, scale: Double, width: Int, height: Int) -> (x: Int, y: Int, width: Int, height: Int) {
        let all = (0, 0, width, height)
        guard width > 0, height > 0, let cut = cut(tag), !cut.outside, cut.kind != .edge else { return all }
        let reach = (cut.radius + cut.width / 2 + cut.soft) * scale + 2
        let box: CGRect
        if cut.kind == .path {
            let v = cut.outline, pad = cut.soft * scale + 2
            guard let l = v.map(\.x).min(), let r = v.map(\.x).max(), let t = v.map(\.y).min(), let b = v.map(\.y).max() else { return all }
            box = CGRect(x: l * scale - pad, y: t * scale - pad, width: (r - l) * scale + 2 * pad, height: (b - t) * scale + 2 * pad)
        } else {
            box = CGRect(x: cut.center.x * scale - reach, y: cut.center.y * scale - reach, width: 2 * reach, height: 2 * reach)
        }
        guard box.origin.x.isFinite, box.origin.y.isFinite, box.width.isFinite, box.height.isFinite else { return all }
        let seen = box.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        return seen.isNull || seen.width < 1 || seen.height < 1 ? (0, 0, 1, 1) : (Int(seen.minX), Int(seen.minY), Int(seen.width), Int(seen.height))
    }

    /// The shaders of shapes, blades and emoji again, each placed by its depth and cut by its mask. Written from the plain
    /// ones, so the two never differ in anything else, and kept apart from them, so the plain ones pay nothing.
    package static func shaderSource(from plain: String) -> String {
        var source = plain + "\n"
        func rewrite(_ name: String, _ change: (Substring) -> String) {
            guard let start = source.range(of: name + "("), let end = source.range(of: "\n}\n", range: start.upperBound..<source.endIndex) else { return assertionFailure("no shader \(name)") }
            let body = change(source[start.lowerBound..<end.lowerBound])
            source.replaceSubrange(start.lowerBound..<end.lowerBound, with: body)
        }
        func takesScene(_ body: Substring) -> String {
            guard let signature = body.range(of: ") {\n") else { assertionFailure("no signature"); return String(body) }
            return body.replacingCharacters(in: signature, with: ", constant SceneUniforms &scene [[buffer(5)]]) {\n")
        }
        for name in ["haloCompShapeVertex", "haloCompBladeVertex", "haloCompChainVertex", "haloCompSpriteVertex"] {
            rewrite(name) { body in
                var text = takesScene(body)
                for point in ["corner", "pixel"] {
                    text = text.replacingOccurrences(of: "float4(\(point) / ", with: "float4((\(point) * scene.place.x + scene.place.yz) / ")
                }
                return text
            }
        }
        for name in ["haloCompShapeFragment", "haloCompElementalFragment", "haloCompBladeFragment", "haloCompChainFragment", "haloCompSpriteFragment"] {
            rewrite(name) { body in
                // The shape is still where the plan has it: only its picture moved.
                takesScene(body).replacingOccurrences(of: "in.pixel = in.position.xy;", with: "in.pixel = (in.position.xy - scene.place.yz) / scene.place.x;")
                    .replacingOccurrences(of: "return ([^;]*);", with: "return ($1) * sceneCut(in.position.xy, scene);", options: .regularExpression)
            }
        }
        return source.replacingOccurrences(of: "using namespace metal;\n", with: "using namespace metal;\n" + sceneSource)
    }

    /// What is left of a pixel: `EffectScript.Mask.Cut.coverage`.
    package static let sceneSource = """

        struct SceneUniforms {
            float4 place;
            float4 shape;
            float4 more;
            float4 corners[8];
        };

        static float2 sceneCorner(constant SceneUniforms &m, uint i) { return i & 1u ? m.corners[i / 2u].zw : m.corners[i / 2u].xy; }

        static float sceneCut(float2 p, constant SceneUniforms &m) {
            float kind = abs(m.more.w);
            if (kind < 0.5) { return 1.0; }
            float2 q = p - m.shape.xy;
            float d;
            if (kind < 1.5) { d = length(q) - m.shape.z; }
            else if (kind < 2.5) { d = abs(length(q) - m.shape.z) - m.shape.w; }
            else if (kind < 3.5) { d = m.shape.z - dot(q, m.more.xy); }
            else {
                uint n = uint(m.place.w);
                float best = 1e12;
                bool inside = false;
                float2 b = sceneCorner(m, n - 1u);
                for (uint i = 0u; i < n; i++) {
                    float2 a = sceneCorner(m, i), e = b - a, w = p - a;
                    float2 r = w - e * saturate(dot(w, e) / max(dot(e, e), 1e-6));
                    best = min(best, dot(r, r));
                    if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) { inside = !inside; }
                    b = a;
                }
                d = inside ? -sqrt(best) : sqrt(best);
            }
            float left = saturate(0.5 - d / m.more.z);
            return m.more.w < 0.0 ? 1.0 - left : left;
        }

    """

    // MARK: Canvas

    /// `context` (already shaken) with the mask and depth of `tag`.
    package func context(_ tag: Tag, in context: GraphicsContext, size: CGSize) -> GraphicsContext {
        var out = context
        out.translateBy(x: -shake.dx, y: -shake.dy)
        if let cut = cut(tag) { Self.clip(&out, to: cut, size: size) }
        if let place = place(tag) {
            out.translateBy(x: place.offset.dx, y: place.offset.dy)
            out.scaleBy(x: place.scale, y: place.scale)
        }
        out.translateBy(x: shake.dx, y: shake.dy)
        return out
    }

    private static func clip(_ context: inout GraphicsContext, to cut: EffectScript.Mask.Cut, size: CGSize) {
        func round(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: cut.center.x - r, y: cut.center.y - r, width: r * 2, height: r * 2)) }
        var path = Path()
        switch cut.kind {
        case .circle: path = round(max(0, cut.radius))
        case .ring: path = round(cut.radius).strokedPath(StrokeStyle(lineWidth: max(0.01, cut.width)))
        case .edge:
            let far = hypot(size.width, size.height) * 3, c = cos(cut.angle), s = sin(cut.angle)
            let from = CGPoint(x: cut.center.x + c * cut.travel, y: cut.center.y + s * cut.travel)
            func at(_ along: Double, _ across: Double) -> CGPoint { CGPoint(x: from.x + c * along - s * across, y: from.y + s * along + c * across) }
            path.addLines([at(0, -far), at(far, -far), at(far, far), at(0, far)])
            path.closeSubpath()
        case .path:
            path.addLines(cut.outline)
            path.closeSubpath()
        }
        guard cut.soft > 3 else {
            context.clip(to: path, style: FillStyle(eoFill: cut.kind == .path), options: cut.outside ? .inverse : [])
            return
        }
        context.clipToLayer(options: cut.outside ? .inverse : []) { layer in
            layer.addFilter(.blur(radius: cut.soft / 2.6))
            layer.fill(path, with: .color(.white), style: FillStyle(eoFill: cut.kind == .path))
        }
    }
}

extension EffectScript.Parallax {
    /// `pass` where the camera sees it at `time`; one that covers the whole screen stays.
    package func placed(_ pass: EffectPass, at time: Double) -> EffectPass {
        guard let depth = pass.planeDepth else { return pass }
        let (k, offset) = place(depth), center = pass.center(at: time)
        var out = pass
        out.centerPath = nil
        out.center = CGPoint(x: center.x * k + offset.dx, y: center.y * k + offset.dy)
        out.radius = pass.radius.scaled(k)
        out.width *= k
        return out
    }
}
