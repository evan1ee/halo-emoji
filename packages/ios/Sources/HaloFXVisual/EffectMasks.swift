import Foundation
import HaloFXCore
import HaloFXDraw
import simd
import SwiftUI

// `EffectScene` (what a frame cuts and places) is in HaloFXDraw/SceneRules.swift; this is what Canvas does with it.
extension EffectScene {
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
        if let blur = lens?.blur(tag.depth), blur > 0 { out.addFilter(.blur(radius: blur * 0.6)) }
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
