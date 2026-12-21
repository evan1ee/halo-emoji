import Foundation
import HaloFXCore
import simd
import SwiftUI

/// Filled blades (`EffectScript.Particle.Blade`): one tile with its own shader each on the compositor, two gradient fills and a
/// rib on Canvas.
enum EffectBlades {
    /// The blade's base, middle and tip in stage points, and how opaque it is; nil when there is nothing to see.
    static func pose(_ p: EffectScript.Particle, age: Double, center: CGPoint) -> (pose: EffectScript.Particle.Blade.Pose, opacity: Double)? {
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
    static func sideways(_ pose: EffectScript.Particle.Blade.Pose) -> Double {
        let dx = pose.tip.x - pose.base.x, dy = pose.tip.y - pose.base.y, long = max(hypot(dx, dy), 1e-6)
        return ((pose.middle.y - pose.base.y) * dx - (pose.middle.x - pose.base.x) * dy) / long
    }

    static func soft(_ p: EffectScript.Particle, age: Double, center: CGPoint) -> [EffectSoftShape] {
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
            .ramped(outline, Color(red: c.red, green: c.green, blue: c.blue),
                    .init(radial: false, from: pose.base, to: CGPoint(x: pose.base.x + dx * 1.02, y: pose.base.y + dy * 1.02), alpha0: a0 * opacity,
                          at1: 0.5, alpha1: (a0 + a1) / 2 * opacity, at2: 0.999, alpha2: a1 * opacity))
        }
        let edge = EffectSoftShape.polyline(outline, max(0.4, half * 0.03), .init(color: Color.black, alpha: 0.22 * opacity))
        let rib = EffectSoftShape.polyline(steps.dropLast(2).map { place($0, 0) }, max(0.35, half * 0.035), .init(color: Color.white, alpha: 0.3 * opacity))
        return [fill(blade.tip, 1, 1), fill(p.color, 1, 0), edge, rib]
    }

    /// Shape kind 15: `pad` is (sideways, form), `inner` and `mid` the colours at the hinge and the tip, `extra` (gain, facing,
    /// 1 when light is added, stage scale).
    static func instance(_ p: EffectScript.Particle, age: Double, center: CGPoint, offset: CGVector, scale: Double,
                         isLight: Bool) -> EffectMetalCompositor.ShapeInstance? {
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

    /// Appended to the compositor's shader source; only blades use these functions.
    static let shaderSource = """

    vertex ShapeVarying haloCompBladeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                            const device Shape *shapes [[buffer(0)]],
                                            constant float2 &viewport [[buffer(1)]]) {
        Shape s = shapes[iid];
        float2 along = s.to - s.from;
        float len = max(length(along), 1e-3);
        along /= len;
        float2 across = float2(-along.y, along.x);
        // Room for the soft shadow under the blade, and for a panel's round outer edge.
        float room = 2.0 + 3.0 * s.extra.w;
        float lo = min(s.pad.x, 0.0) - s.radius - room, hi = max(s.pad.x, 0.0) + s.radius + room;
        float2 corner = s.from + along * (vid & 1 ? len + room : -room) + across * (vid & 2 ? hi : lo);
        ShapeVarying out;
        out.position = float4(corner / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
        out.pixel = corner;
        out.shape = iid;
        return out;
    }

    // Half the breadth at `u`, 1 at its widest (`EffectScript.Particle.Blade.Form.profile`).
    static float bladeProfile(float u, float form) {
        if (form < 0.5) { return 1.5 * pow(u, 0.7) * sqrt(max(0.0, 1.0 - pow(u, 3.5))); }
        if (form < 1.5) { return pow(max(0.0, sin(M_PI_F * pow(u, 0.78))), 1.15); }
        if (form < 2.5) { return (0.12 + 0.88 * smoothstep(0.02, 0.28, u)) * sqrt(max(0.0, 1.0 - pow(u, 7.0))); }
        return u;
    }

    fragment float4 haloCompBladeFragment(ShapeVarying in [[stage_in]],
                                          const device Shape *shapes [[buffer(0)]],
                                          constant LightUniforms &lights [[buffer(2)]]) {
        Shape s = shapes[in.shape];
        float form = s.pad.y, unit = max(s.extra.w, 0.5), hw = max(s.radius, 0.5);
        float2 along = s.to - s.from;
        float len = max(length(along), 1e-3);
        along /= len;
        float2 across = float2(-along.y, along.x), q = in.pixel - s.from;
        float x = dot(q, along), raw = x / len, u = saturate(raw);
        float v = dot(q, across) - 4.0 * s.pad.x * u * (1.0 - u), side = abs(v);
        float breadth, d;
        if (form > 3.5) {
            // An ice arm: a tapering needle with side branches at sixty degrees.
            breadth = hw * 0.16 * (1.0 - 0.75 * u);
            d = max(side - breadth, max(-x, x - len));
            for (int i = 0; i < 4; i++) {
                float at = 0.3 + 0.18 * float(i), reach = hw * (1.0 - 0.75 * abs(at - 0.48) / 0.52);
                float2 root = float2(at * len, 0.0);
                d = min(d, segmentDist(float2(x, side), root, root + float2(0.58, 1.0) * reach) - hw * 0.075);
            }
            breadth = hw * 0.16;
        } else {
            breadth = max(hw * bladeProfile(u, form), 1e-3);
            d = max(side - breadth, form > 2.5 ? max(length(q) - len, -x) : max(-x, x - len));
        }
        float pixel = max(fwidth(d), 1e-3);
        float cover = saturate(0.5 - d / pixel);
        // The shadow keeps blades of one colour apart.
        float shade = s.extra.z > 0.5 ? 0.0 : 0.32 * exp(-max(d, 0.0) / (1.3 * unit)) * smoothstep(3.0 * unit + 1.0, 0.0, d);
        if (cover <= 0.0 && shade < 0.004) { return float4(0.0); }

        float w = clamp(v / breadth, -1.0, 1.0), aw = abs(w), inside = max(-d, 0.0);
        float3 col = mix(s.inner.rgb, s.mid.rgb, smoothstep(0.02, 0.95, u));
        float cup = 0.55, mark = 1.0, glint = 0.0;
        // Detail finer than about three pixels is left out, so nothing shimmers.
        if (form < 0.5) {
            float fine = smoothstep(3.0, 6.0, hw * 0.3);
            mark = 1.0 - 0.07 * fine * (0.5 + 0.5 * cos(w * 19.0)) * (1.0 - u * 0.7);
            mark *= 1.0 - 0.1 * exp(-side / (hw * 0.05 + 0.4));
        } else if (form < 1.5) {
            float vein = abs(fract(u * 7.0 - aw * 1.1) - 0.5) * len / 7.0;
            mark = 1.0 + 0.16 * exp(-side / (hw * 0.05 + 0.5)) + 0.07 * exp(-vein / (0.6 * unit)) * step(0.05, u);
            cup = 0.4;
        } else if (form < 2.5) {
            float gap = 2.6 * unit, fine = smoothstep(2.5, 5.0, gap);
            mark = 0.96 + 0.06 * fine * cos((x - side * 1.5) * 6.2832 / gap);
            mark *= v > 0.0 ? 1.0 : 0.93;
            glint = 0.4 * exp(-side / (hw * 0.05 + 0.35)) * (1.0 - u);
            cup = 0.35;
        } else if (form < 3.5) {
            // A pleat: one half of the panel faces the light.
            mark = v > 0.0 ? 1.06 : 0.84;
            glint = 0.25 * exp(-max(breadth - side, 0.0) / (0.5 * unit)) + 0.18 * exp(-max(len - length(q), 0.0) / (1.2 * unit));
            cup = 0.0;
        } else {
            mark = v > 0.0 ? 1.1 : 0.82;
            glint = 0.55 * exp(-side / (breadth * 0.35 + 0.3)) + 0.2 * exp(-inside / (0.7 * unit));
            cup = 0.2;
        }
        float3 normal = normalize(float3(across * (w * cup) + along * (u - 0.45) * 0.5, 1.0));
        float key = dot(normal, normalize(float3(-0.45, -0.65, 0.75)));
        float light = 0.66 + 0.5 * max(key, 0.0);
        // Deep in the middle little light arrives.
        light *= form > 2.5 ? 1.0 : mix(0.72, 1.0, smoothstep(0.0, 0.45, u));
        light *= mix(0.86, 1.0, saturate(s.extra.y));
        float rim = 1.0 - 0.16 * exp(-inside / (0.8 * unit));
        float3 rgb = col * light * mark * rim;
        rgb += (form > 3.5 ? float3(1.0) : mix(col, float3(1.0), 0.6)) * glint * 0.6;
        rgb += pow(max(key, 0.0), 14.0) * 0.1;
        if (lights.count > 0u) { rgb += col * evalDynamicLights(in.pixel, normal, 0.6, lights) * 0.85; }
        float body = cover * (form > 3.5 ? 0.92 : 1.0) * s.inner.a;
        float under = shade * s.inner.a * (1.0 - body);
        return float4(rgb * body * max(s.extra.x, 0.0), body + under);
    }
    """
}
