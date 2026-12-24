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


/// The GPU layout of one `EffectSoftShape`, 64 bytes (two float4 at 16-byte alignment), and the conversion to it.
/// `EffectMetalCompositor` turns these into its own instances.
package struct EffectShapeInstance {
    package var from: SIMD2<Float>
    package var to: SIMD2<Float>
    package var radius: Float
    package var radial: Float
    /// A polyline's first point and point count in the frame's point buffer; count 0 for the other shapes.
    package var pad: SIMD2<Float> = .zero
    package var inner: SIMD4<Float>
    package var mid: SIMD4<Float>

    /// Straight (non-premultiplied) sRGB-encoded components; the shader premultiplies after interpolating, as Core Graphics
    /// gradients do.
    package static func components(_ stop: EffectSoftShape.Stop) -> SIMD4<Float> {
        // A system colour carries Apple's light-appearance values, which is what SwiftUI resolves it to here.
        let c = stop.color
        return SIMD4(Float(c.red), Float(c.green), Float(c.blue), Float(c.opacity) * Float(stop.alpha))
    }

    /// The instances of `shapes`, and the points of their polylines (appended to `points`).
    package static func instances(_ shapes: [EffectSoftShape], offset: EffectVector, scale: Double, points: inout [SIMD2<Float>]) -> [Self] {
        func point(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        return shapes.map { shape in
            if !shape.points.isEmpty, case let .solid(stop) = shape.fill {
                // The quad spans the outline's bounds: `from` and `to` carry the corners. A polygon has no stroke radius.
                let mapped = shape.points.map(point)
                let lo = mapped.reduce(mapped[0]) { pointwiseMin($0, $1) }, hi = mapped.reduce(mapped[0]) { pointwiseMax($0, $1) }
                let c = components(stop)
                var item = Self(from: lo, to: hi, radius: shape.closed ? 0 : Float(shape.radius * scale),
                                    radial: shape.closed ? 4 : 0, inner: c, mid: c)
                item.pad = SIMD2(Float(points.count), Float(mapped.count))
                points += mapped
                return item
            }
            return instance(shape, point: point, scale: scale)
        }
    }

    private static func instance(_ shape: EffectSoftShape, point: (CGPoint) -> SIMD2<Float>, scale: Double) -> Self {
        switch shape.fill {
        case let .solid(stop):
            let c = components(stop)
            return Self(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 0, inner: c, mid: c)
        case let .radial(inner, mid):
            return Self(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 1,
                            inner: components(inner), mid: components(mid))
        case let .night(stop):
            // Fixed stops: `inner` carries the colour and the first alpha, `mid` the other three and the start radius.
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            let a = Double(c.w) * stop.alpha
            c.w = Float(a * EffectSoftShape.nightStops.0)
            return Self(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 3,
                            inner: c, mid: SIMD4(Float(a * EffectSoftShape.nightStops.1), Float(a * EffectSoftShape.nightStops.2),
                                       Float(a * EffectSoftShape.nightStops.3), 0.08))
        case let .puff(stop, sprite, rotation, wear, flow):
            // `inner` carries the colour at the stop's alpha, `mid` the sprite layer, the rotation, the wear and the flow.
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            c.w *= Float(stop.alpha)
            return Self(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 5,
                            inner: c, mid: SIMD4(Float(SpriteSheets.puffLayer(sprite)), Float(rotation), Float(wear), Float(flow)))
        case let .soft(stop, _), let .lens(stop), let .fade(stop):
            // One colour, alpha through two movable stops: `inner` carries the colour and centre alpha, `mid` the stops.
            let p = shape.fill.profile ?? (0, 0.5, 0, 0.5, 0)
            var c = components(EffectSoftShape.Stop(color: stop.color, alpha: 1))
            let opacity = Double(c.w)
            c.w = Float(p.alpha * opacity)
            return Self(from: point(shape.from), to: point(shape.to), radius: Float(shape.radius * scale), radial: 2,
                            inner: c, mid: SIMD4(Float(p.at1), Float(p.alpha1 * opacity), Float(p.at2), Float(p.alpha2 * opacity)))
        }
    }
}
