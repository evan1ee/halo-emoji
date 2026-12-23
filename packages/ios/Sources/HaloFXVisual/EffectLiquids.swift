import Foundation
import HaloFXCore
import HaloFXDraw
import SwiftUI
#if canImport(Metal)
import Metal
#endif

/// Draws `EffectScript.Liquid` (`visual.liquid`, ADR-0037). On the compositor the surface and the drops are one distance
/// field, so they join and part smoothly, and the picture behind shows through bent; on Canvas they are a filled wave and
/// round drops, in the same places.
enum EffectLiquids {
    static var samples: Int { LiquidRules.samples }

    // MARK: Canvas

    static func draw(_ script: EffectScript, behind: Bool, at t: Double, in context: GraphicsContext, size: CGSize, scene: EffectScene?) {
        for liquid in script.liquids where liquid.behind == behind {
            guard let pose = LiquidRules.pose(liquid, at: t, size: size) else { continue }
            var local = context
            if let scene, let mask = liquid.maskIndex { local = scene.context(.init(mask, nil), in: context, size: size) }
            let body = liquid.colors[0], edge = liquid.colors.last ?? body
            local.drawLayer { layer in
                layer.opacity = body.opacity * liquid.opacity
                var path = Path()
                if !pose.tops.isEmpty {
                    let step = (pose.right - pose.left) / Double(samples - 1), crest = pose.tops.enumerated().map { CGPoint(x: pose.left + Double($0.offset) * step, y: $0.element) }
                    path.addLines(crest + [CGPoint(x: pose.right, y: size.height + 30), CGPoint(x: pose.left, y: size.height + 30)])
                    path.closeSubpath()
                    let top = pose.tops.min() ?? 0
                    layer.fill(path, with: .linearGradient(Gradient(colors: [edge.swiftUI.opacity(0.9), body.swiftUI, body.swiftUI]),
                                                           startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + 110 * liquid.scale)))
                    var line = Path()
                    line.addLines(crest)
                    layer.stroke(line, with: .color(.white.opacity(0.65)), lineWidth: 1.6 * liquid.scale)
                }
                for drop in pose.drops {
                    var trail = Path()
                    trail.addLines([drop.tail, drop.head])
                    layer.stroke(trail, with: .color(body.swiftUI), style: StrokeStyle(lineWidth: drop.radius * 1.1, lineCap: .round))
                    let ball = Path(ellipseIn: CGRect(x: drop.head.x - drop.radius, y: drop.head.y - drop.radius, width: drop.radius * 2, height: drop.radius * 2))
                    layer.fill(ball, with: .radialGradient(Gradient(colors: [body.swiftUI, body.swiftUI, edge.swiftUI]), center: drop.head, startRadius: 0, endRadius: drop.radius))
                    let shine = drop.radius * 0.28
                    layer.fill(Path(ellipseIn: CGRect(x: drop.head.x - drop.radius * 0.45 - shine / 2, y: drop.head.y - drop.radius * 0.5 - shine / 2, width: shine, height: shine)),
                               with: .color(.white.opacity(0.9)))
                }
            }
        }
    }

    #if canImport(Metal)
    // MARK: Compositor

    static func pipelines(_ library: any MTLLibrary, _ make: (any MTLFunction, any MTLFunction, EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)?)
        -> (bending: any MTLRenderPipelineState, plain: any MTLRenderPipelineState)? {
        guard let vertex = library.makeFunction(name: "haloLiquidVertex"), let fragment = library.makeFunction(name: "haloLiquidFragment"),
              let bending = make(vertex, fragment, nil), let plain = make(vertex, fragment, .normal) else { return nil }
        return (bending, plain)
    }

    #endif
}
