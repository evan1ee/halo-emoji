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

/// Filled blades (`EffectScript.Particle.Blade`): one tile with its own shader each on the compositor, two gradient fills and a
/// rib on Canvas.
package enum EffectBlades {
    /// The blade's base, middle and tip in stage points, and how opaque it is; nil when there is nothing to see.
    package static func pose(_ p: EffectScript.Particle, age: Double, center: CGPoint) -> (pose: EffectScript.Particle.Blade.Pose, opacity: Double)? {
        guard let blade = p.blade else { return nil }
        let opacity = EffectScript.Particle.Blade.opacity(age: age, life: p.life) * p.color.opacity
        guard opacity > 0.002 else { return nil }
        var pose = blade.pose(at: p.delay + age, age: age)
        // A blade that points at the viewer still has its thickness.
        let dx = pose.tip.x - pose.base.x, dy = pose.tip.y - pose.base.y, long = hypot(dx, dy), least = pose.halfBreadth * 0.7
        if long < least {
            let k = long > 1e-6 ? least / long : 0
            pose.tip = k > 0 ? CGPoint(x: pose.base.x + dx * k, y: pose.base.y + dy * k) : CGPoint(x: pose.base.x, y: pose.base.y - least)
        }
        func moved(_ q: CGPoint) -> CGPoint { CGPoint(x: center.x + q.x, y: center.y + q.y) }
        pose = .init(base: moved(pose.base), middle: moved(pose.middle), tip: moved(pose.tip), halfBreadth: pose.halfBreadth,
                     facing: pose.facing, depth: pose.depth)
        return (pose, opacity)
    }

    /// How far the middle lies to the side of the line from base to tip.
    package static func sideways(_ pose: EffectScript.Particle.Blade.Pose) -> Double {
        let dx = pose.tip.x - pose.base.x, dy = pose.tip.y - pose.base.y, long = max(hypot(dx, dy), 1e-6)
        return ((pose.middle.y - pose.base.y) * dx - (pose.middle.x - pose.base.x) * dy) / long
    }

    package static func soft(_ p: EffectScript.Particle, age: Double, center: CGPoint) -> [EffectSoftShape] {
        guard let blade = p.blade, let (pose, opacity) = pose(p, age: age, center: center) else { return [] }
        let dx = pose.tip.x - pose.base.x, dy = pose.tip.y - pose.base.y, side = sideways(pose), long = max(hypot(dx, dy), 1e-6)
        func place(_ u: Double, _ across: Double) -> CGPoint {
            let v = 4 * side * u * (1 - u) + across
            return CGPoint(x: pose.base.x + dx * u - dy / long * v, y: pose.base.y + dy * u + dx / long * v)
        }
        // Closer together toward the tip, where the outline turns.
        let steps = (0...14).map { sin(Double($0) / 14 * .pi / 2) }
        // Ice on Canvas is its needle alone.
        let half = pose.halfBreadth * (blade.form == .crystal ? 0.3 : 1)
        let outline = steps.map { place($0, half * blade.form.profile($0)) } + steps.reversed().map { place($0, -half * blade.form.profile($0)) }
        func fill(_ c: EffectColor, _ a0: Double, _ a1: Double) -> EffectSoftShape {
            .ramped(outline, EffectColor(red: c.red, green: c.green, blue: c.blue),
                    .init(radial: false, from: pose.base, to: CGPoint(x: pose.base.x + dx * 1.02, y: pose.base.y + dy * 1.02), alpha0: a0 * opacity,
                          at1: 0.5, alpha1: (a0 + a1) / 2 * opacity, at2: 0.999, alpha2: a1 * opacity))
        }
        let edge = EffectSoftShape.polyline(outline, max(0.4, half * 0.03), .init(color: EffectColor.black, alpha: 0.22 * opacity))
        let rib = EffectSoftShape.polyline(steps.dropLast(2).map { place($0, 0) }, max(0.35, half * 0.035), .init(color: EffectColor.white, alpha: 0.3 * opacity))
        return [fill(blade.tip, 1, 1), fill(p.color, 1, 0), edge, rib]
    }

    /// Shape kind 15: `pad` is (sideways, form), `inner` and `mid` the colours at the hinge and the tip, `extra` (gain, facing,
    /// 1 when light is added, stage scale).
    package static func instance(_ p: EffectScript.Particle, age: Double, center: CGPoint, offset: EffectVector, scale: Double,
                         isLight: Bool) -> ShapeInstance? {
        guard let blade = p.blade, let (pose, opacity) = pose(p, age: age, center: center) else { return nil }
        func pt(_ q: CGPoint) -> SIMD2<Float> { SIMD2(Float((q.x + offset.dx) * scale), Float((q.y + offset.dy) * scale)) }
        let form = Float(EffectScript.Particle.Blade.Form.allCases.firstIndex(of: blade.form) ?? 0)
        let a = p.color, b = blade.tip
        return .init(from: pt(pose.base), to: pt(pose.tip), radius: Float(pose.halfBreadth * scale), kind: 15,
                     pad: SIMD2(Float(sideways(pose) * scale), form),
                     inner: SIMD4(Float(a.red), Float(a.green), Float(a.blue), Float(opacity)),
                     mid: SIMD4(Float(b.red), Float(b.green), Float(b.blue), Float(opacity)),
                     extra: SIMD4(isLight ? 1.4 : 1, Float(pose.facing), isLight ? 1 : 0, Float(scale)))
    }

}
