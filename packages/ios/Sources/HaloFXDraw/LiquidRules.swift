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

/// Where `EffectScript.Liquid` (`visual.liquid`, ADR-0037) is at a moment, and what a GPU needs to draw it. Every backend
/// shares it.
package enum LiquidRules {
    /// Heights of the surface handed to the shader, evenly spaced from `left` to `right`.
    package static let samples = 128
    package static let maxDrops = 24

    /// One liquid at one moment, in stage points.
    package struct Pose {
        package var tops: [Double] = []
        package var left = 0.0
        package var right = 0.0
        package var drops: [(head: CGPoint, tail: CGPoint, radius: Double)] = []
        package var bounds: (left: Double, top: Double, right: Double, bottom: Double) = (0, 0, 0, 0)
    }

    /// `shake` moves it with the rest of the scene.
    package static func pose(_ liquid: EffectScript.Liquid, at t: Double, size: CGSize, shake: EffectVector = .zero) -> Pose? {
        guard t >= liquid.start, t <= liquid.end else { return nil }
        var pose = Pose()
        var box: (left: Double, top: Double, right: Double, bottom: Double)?
        func cover(_ l: Double, _ t: Double, _ r: Double, _ b: Double) {
            box = box.map { (min($0.left, l), min($0.top, t), max($0.right, r), max($0.bottom, b)) } ?? (l, t, r, b)
        }
        if let s = liquid.surface, s.right > s.left {
            // One that reaches the edge of the stage goes on past it, so a shake never shows its end.
            let left = s.left < 1 ? -60.0 : s.left, right = s.right > size.width - 1 ? size.width + 60 : s.right
            (pose.left, pose.right) = (left + shake.dx, right + shake.dx)
            let level = s.level.value(at: t) + shake.dy, step = (right - left) / Double(samples - 1)
            pose.tops = (0..<samples).map { level - liquid.wave(at: left + Double($0) * step, t) }
            let top = pose.tops.min() ?? level
            if top < size.height + 40 { cover(pose.left, top, pose.right, top + max(0, size.height + 40 - top)) } else { pose.tops = [] }
        }
        for i in liquid.blobs.indices.prefix(maxDrops) {
            guard var drop = liquid.drop(i, at: t) else { continue }
            drop.head = CGPoint(x: drop.head.x + shake.dx, y: drop.head.y + shake.dy)
            drop.tail = CGPoint(x: drop.tail.x + shake.dx, y: drop.tail.y + shake.dy)
            pose.drops.append(drop)
            let r = drop.radius
            cover(min(drop.head.x, drop.tail.x) - r, min(drop.head.y, drop.tail.y) - r,
                  max(drop.head.x, drop.tail.x) + r, max(drop.head.y, drop.tail.y) + r)
        }
        guard let box else { return nil }
        let pad = liquid.joining * 2 + 4
        pose.bounds = (box.left - pad, box.top - pad, box.right + pad, box.bottom + pad)
        return pose
    }

    /// `LiquidUniforms` in the shader, lengths in pixels.
    package struct Uniforms {
        package var viewport: SIMD2<Float>
        /// (left, right) of the surface.
        package var span: SIMD2<Float>
        /// (how many heights, how many drops)
        package var counts: SIMD2<Float>
        /// (how far parts join, points per pixel)
        package var join: SIMD2<Float>
        /// (opacity, refraction, 1 when the picture behind can be read, time)
        package var look: SIMD4<Float>
        package var body: SIMD4<Float>
        package var edge: SIMD4<Float>
    }

    /// One liquid ready to draw.
    package struct Draw {
        /// The pixels it can touch.
        package var area: PixelRect
        /// The pixels of the picture behind that it reads, when it bends it.
        package var copy: PixelRect?
        package var uniforms: Uniforms
        package var tops: [Float]
        /// Two entries a drop: (head, tail), then (radius, how far from the head it can still matter, squared).
        package var drops: [SIMD4<Float>]
        package var place: EffectScene.Uniforms
    }

    /// The liquids of one side of the characters, for a target of `width` × `height` pixels.
    package static func draws(_ script: EffectScript, behind: Bool, at time: Double, size: CGSize, scale: Double, width: Int,
                              height: Int, bends: Bool, scene: EffectScene?) -> [Draw] {
        // A plain loop: as one closure the type checker on Linux gives up on it.
        var out: [Draw] = []
        for liquid in script.liquids where liquid.behind == behind {
            guard let pose = pose(liquid, at: time, size: size, shake: FrameRules.shakeOffset(script, at: time)) else { continue }
            let full = PixelRect(x: 0, y: 0, width: width, height: height)
            let within = scene?.window(.init(liquid.maskIndex, nil), scale: scale, width: width, height: height) ?? full
            guard let area = PixelRect(left: pose.bounds.left * scale, top: pose.bounds.top * scale, right: pose.bounds.right * scale,
                                       bottom: pose.bounds.bottom * scale, within: within) else { continue }
            // Room for what it bends in from beside it.
            let room = 34 * liquid.scale * scale
            let copy = bends && liquid.refraction > 0.01
                ? PixelRect(left: Double(area.x) - room, top: Double(area.y) - room, right: Double(area.x + area.width) + room,
                            bottom: Double(area.y + area.height) + room, within: full)
                : nil
            let body = liquid.colors[0], edge = liquid.colors.last ?? body
            // Each value on its own line: the type checker on Linux gives up on them as one expression.
            func pair(_ x: Double, _ y: Double) -> SIMD2<Float> { SIMD2(Float(x), Float(y)) }
            func rgba(_ c: EffectColor) -> SIMD4<Float> { SIMD4(Float(c.red), Float(c.green), Float(c.blue), Float(c.opacity)) }
            let viewport = pair(Double(width), Double(height))
            let span = pair(pose.left * scale, pose.right * scale)
            let counts = pair(Double(pose.tops.count), Double(pose.drops.count))
            let join = pair(liquid.joining * 0.45 * scale, liquid.scale * scale)
            let bending: Float = copy == nil ? 0 : 1
            let look = SIMD4<Float>(Float(liquid.opacity), Float(liquid.refraction), bending, Float(time))
            let bodyRGBA = rgba(body)
            let edgeRGBA = SIMD4<Float>(Float(edge.red), Float(edge.green), Float(edge.blue), 0)
            let uniforms = Uniforms(viewport: viewport, span: span, counts: counts, join: join, look: look, body: bodyRGBA, edge: edgeRGBA)
            var drops: [SIMD4<Float>] = pose.drops.isEmpty ? [.zero, .zero] : []
            for drop in pose.drops {
                let long = hypot(drop.head.x - drop.tail.x, drop.head.y - drop.tail.y)
                let reach = Float((long + drop.radius + liquid.joining * 0.45 * 8) * scale + 4)
                drops.append(SIMD4(Float(drop.head.x * scale), Float(drop.head.y * scale), Float(drop.tail.x * scale), Float(drop.tail.y * scale)))
                drops.append(SIMD4(Float(drop.radius * scale), reach * reach, 0, 0))
            }
            let tops: [Float] = pose.tops.isEmpty ? [0] : pose.tops.map { Float($0 * scale) }
            let place = scene?.uniforms(.init(liquid.maskIndex, nil), scale: scale) ?? .init()
            out.append(Draw(area: area, copy: copy, uniforms: uniforms, tops: tops, drops: drops, place: place))
        }
        return out
    }
}
