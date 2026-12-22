import Foundation
import HaloFXCore
import HaloFXDraw
import simd
import SwiftUI
#if canImport(Metal)
import Metal
#endif

/// Draws `EffectScript.Liquid` (`visual.liquid`, ADR-0037). On the compositor the surface and the drops are one distance
/// field, so they join and part smoothly, and the picture behind shows through bent; on Canvas they are a filled wave and
/// round drops, in the same places.
enum EffectLiquids {
    /// Heights of the surface handed to the shader, evenly spaced from `left` to `right`.
    static let samples = 128
    static let maxDrops = 24

    /// One liquid at one moment, in stage points.
    struct Pose {
        var tops: [Double] = []
        var left = 0.0
        var right = 0.0
        var drops: [(head: CGPoint, tail: CGPoint, radius: Double)] = []
        var bounds = CGRect.null
    }

    /// `shake` moves it with the rest of the scene.
    static func pose(_ liquid: EffectScript.Liquid, at t: Double, size: CGSize, shake: EffectVector = .zero) -> Pose? {
        guard t >= liquid.start, t <= liquid.end else { return nil }
        var pose = Pose()
        if let s = liquid.surface, s.right > s.left {
            // One that reaches the edge of the stage goes on past it, so a shake never shows its end.
            let left = s.left < 1 ? -60.0 : s.left, right = s.right > size.width - 1 ? size.width + 60 : s.right
            (pose.left, pose.right) = (left + shake.dx, right + shake.dx)
            let level = s.level.value(at: t) + shake.dy, step = (right - left) / Double(samples - 1)
            pose.tops = (0..<samples).map { level - liquid.wave(at: left + Double($0) * step, t) }
            let top = pose.tops.min() ?? level
            if top < size.height + 40 { pose.bounds = CGRect(x: pose.left, y: top, width: pose.right - pose.left, height: max(0, size.height + 40 - top)) } else { pose.tops = [] }
        }
        for i in liquid.blobs.indices.prefix(maxDrops) {
            guard var drop = liquid.drop(i, at: t) else { continue }
            drop.head = CGPoint(x: drop.head.x + shake.dx, y: drop.head.y + shake.dy)
            drop.tail = CGPoint(x: drop.tail.x + shake.dx, y: drop.tail.y + shake.dy)
            pose.drops.append(drop)
            let r = drop.radius
            pose.bounds = pose.bounds.union(CGRect(x: min(drop.head.x, drop.tail.x) - r, y: min(drop.head.y, drop.tail.y) - r,
                                                   width: abs(drop.head.x - drop.tail.x) + 2 * r, height: abs(drop.head.y - drop.tail.y) + 2 * r))
        }
        guard !pose.bounds.isNull else { return nil }
        pose.bounds = pose.bounds.insetBy(dx: -liquid.joining * 2 - 4, dy: -liquid.joining * 2 - 4)
        return pose
    }

    // MARK: Canvas

    static func draw(_ script: EffectScript, behind: Bool, at t: Double, in context: GraphicsContext, size: CGSize, scene: EffectScene?) {
        for liquid in script.liquids where liquid.behind == behind {
            guard let pose = pose(liquid, at: t, size: size) else { continue }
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

    /// `LiquidUniforms` in the shader, lengths in pixels.
    struct Uniforms {
        var viewport: SIMD2<Float>
        /// (left, right) of the surface, and (how many heights, how many drops).
        var span: SIMD2<Float>
        var counts: SIMD2<Float>
        /// (how far parts join, points per pixel)
        var join: SIMD2<Float>
        /// (opacity, refraction, 1 when the picture behind can be read, time)
        var look: SIMD4<Float>
        var body: SIMD4<Float>
        var edge: SIMD4<Float>
    }

    static func pipelines(_ library: any MTLLibrary, _ make: (any MTLFunction, any MTLFunction, EffectCompositorBlendMode?) -> (any MTLRenderPipelineState)?)
        -> (bending: any MTLRenderPipelineState, plain: any MTLRenderPipelineState)? {
        guard let vertex = library.makeFunction(name: "haloLiquidVertex"), let fragment = library.makeFunction(name: "haloLiquidFragment"),
              let bending = make(vertex, fragment, nil), let plain = make(vertex, fragment, .normal) else { return nil }
        return (bending, plain)
    }

    #endif
}
