import Foundation
import HaloFXCore
import simd
import SwiftUI

/// Jointed bodies (`EffectScript.Particle.Chain`): a strip of tiles that share their corners, with one shader on the
/// compositor; stroked lines on Canvas.
enum EffectChains {
    static func opacity(_ p: EffectScript.Particle, age: Double) -> Double {
        guard let chain = p.chain, age >= 0, age <= p.life else { return 0 }
        let come = p.delay > 0 ? min(1, age / 0.12) : 1
        return chain.shown(at: age) * come * min(1, max(0, (p.life - age) / min(0.2, p.life * 0.25))) * p.color.opacity
    }

    private static func mix(_ a: EffectColor, _ b: EffectColor, _ u: Double) -> EffectColor {
        EffectColor(red: a.red + (b.red - a.red) * u, green: a.green + (b.green - a.green) * u, blue: a.blue + (b.blue - a.blue) * u)
    }

    static func soft(_ p: EffectScript.Particle, age: Double) -> [EffectSoftShape] {
        let shown = opacity(p, age: age)
        guard let chain = p.chain, shown > 0.002 else { return [] }
        let line = chain.curve(at: age), n = line.count - 1
        guard n > 0 else { return [] }
        func color(_ u: Double, _ light: Double = 1) -> EffectSoftShape.Stop {
            let c = mix(p.color, chain.tip, u)
            return .init(color: Color(red: min(1, c.red * light), green: min(1, c.green * light), blue: min(1, c.blue * light)), alpha: shown)
        }
        if chain.look == .links {
            return (0..<n).map { i in
                .polyline([line[i], line[i + 1]], chain.width * (i % 2 == 0 ? 0.4 : 0.16), color(Double(i) / Double(n), i % 2 == 0 ? 0.9 : 1.15))
            }
        }
        if chain.width == chain.tipWidth, p.color == chain.tip { return [.polyline(line, chain.width / 2, color(0))] }
        return (0..<n).map { i in
            let u = (Double(i) + 0.5) / Double(n)
            return .polyline([line[i], line[i + 1]], (chain.width + (chain.tipWidth - chain.width) * u) / 2, color(u))
        }
    }

    /// Shape kind 16 (+ ¼ for the first tile, + ½ for the last): `pad` is the direction of the line at both ends, `inner` and
    /// `mid` the colours there with the opacity and how far along the tile starts, `extra` (gain, look, half width at both ends).
    static func instances(_ p: EffectScript.Particle, age: Double, offset: CGVector, scale: Double, isLight: Bool,
                          into out: inout [EffectMetalCompositor.ShapeInstance]) {
        let shown = opacity(p, age: age)
        guard let chain = p.chain, shown > 0.002 else { return }
        let line = chain.curve(at: age).map { SIMD2(Float(($0.x + offset.dx) * scale), Float(($0.y + offset.dy) * scale)) }
        let n = line.count - 1
        guard n > 0 else { return }
        let linked = chain.look == .links, look = Float(EffectScript.Particle.Chain.Look.allCases.firstIndex(of: chain.look) ?? 0)
        var ways = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let d = line[i + 1] - line[i]
            ways[i] = simd_length_squared(d) > 1e-8 ? atan2(d.y, d.x) : i > 0 ? ways[i - 1] : 0
        }
        func between(_ a: Float, _ b: Float) -> Float {
            let turn = (b - a) - ((b - a) / (2 * .pi)).rounded() * 2 * .pi
            return a + turn / 2
        }
        var along: Float = 0
        for i in 0..<n {
            let u0 = Double(i) / Double(n), u1 = Double(i + 1) / Double(n), a = mix(p.color, chain.tip, u0), b = mix(p.color, chain.tip, u1)
            func half(_ u: Double) -> Float { Float((chain.width + (chain.tipWidth - chain.width) * u) / 2 * scale) }
            let from = linked || i == 0 ? ways[i] : between(ways[i - 1], ways[i]), to = linked || i == n - 1 ? ways[i] : between(ways[i], ways[i + 1])
            let kind: Float = linked ? 16.75 : 16 + (i == 0 ? 0.25 : 0) + (i == n - 1 ? 0.5 : 0)
            out.append(.init(from: line[i], to: line[i + 1], radius: max(half(u0), half(u1)), kind: kind, pad: SIMD2(from, to),
                             inner: SIMD4(Float(a.red), Float(a.green), Float(a.blue), Float(shown)),
                             mid: SIMD4(Float(b.red), Float(b.green), Float(b.blue), along),
                             extra: SIMD4(isLight ? 1.4 : 1, look + (linked && i % 2 == 1 ? 0.5 : 0), half(u0), half(u1))))
            along += simd_distance(line[i], line[i + 1])
        }
    }

    /// Appended to the compositor's shader source; only chains use these functions.
    static let shaderSource = """

    vertex ShapeVarying haloCompChainVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                            const device Shape *shapes [[buffer(0)]],
                                            constant float2 &viewport [[buffer(1)]]) {
        Shape s = shapes[iid];
        bool far = (vid & 1) != 0;
        float2 d = s.to - s.from;
        float len = length(d);
        d = len > 1e-4 ? d / len : float2(0.0, 1.0);
        float way = far ? s.pad.y : s.pad.x;
        float2 along = float2(cos(way), sin(way)), across = float2(-along.y, along.x);
        // Neighbouring tiles meet on one edge, so nothing is drawn twice and nothing is left open.
        float reach = ((far ? s.extra.w : s.extra.z) + 1.5) / max(0.5, dot(across, float2(-d.y, d.x)));
        float ends = fract(s.kind);
        bool cap = far ? ends > 0.4 : (ends > 0.2 && ends < 0.3) || ends > 0.7;
        float2 corner = (far ? s.to : s.from) + across * (vid & 2 ? reach : -reach);
        if (cap) { corner += along * ((far ? s.extra.w : -s.extra.z) + (far ? 1.5 : -1.5)); }
        ShapeVarying out;
        out.position = float4(corner / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
        out.pixel = corner;
        out.shape = iid;
        return out;
    }

    fragment float4 haloCompChainFragment(ShapeVarying in [[stage_in]],
                                          const device Shape *shapes [[buffer(0)]],
                                          constant LightUniforms &lights [[buffer(2)]]) {
        Shape s = shapes[in.shape];
        float look = s.extra.y, ends = fract(s.kind);
        bool first = (ends > 0.2 && ends < 0.3) || ends > 0.7, last = ends > 0.4;
        float2 along = s.to - s.from;
        float len = max(length(along), 1e-3);
        along /= len;
        float2 across = float2(-along.y, along.x), q = in.pixel - s.from;
        float x = dot(q, along), v = dot(q, across), u = saturate(x / len);
        float hw = max(mix(s.extra.z, s.extra.w, u), 0.35), d = abs(v) - hw, w = clamp(v / hw, -1.0, 1.0), far = s.mid.a + x;
        float3 col = mix(s.inner.rgb, s.mid.rgb, u), normal = float3(across * w * 0.9, sqrt(max(0.0, 1.0 - w * w * 0.81)));
        float mark = 1.0, glint = 0.0;
        if (look > 2.5 && look < 3.8) {
            // A link of metal: a loop seen from the front, then one seen edge on, through it.
            float wire = hw * 0.3, loop = look < 3.25 ? hw - wire : 0.0, reach = hw * 0.42 + wire;
            float2 p = float2(clamp(x, loop - reach, max(len - loop + reach, loop - reach)), 0.0);
            float2 off = float2(x, v) - p;
            float away = length(off) - loop;
            d = abs(away) - wire;
            float2 side = length(off) > 1e-4 ? off / length(off) : float2(0.0, 1.0);
            float t = clamp(away / wire, -1.0, 1.0);
            normal = normalize(float3((along * side.x + across * side.y) * t, sqrt(max(0.02, 1.0 - t * t))));
            glint = 0.9 * pow(max(dot(normal, normalize(float3(-0.4, -0.6, 0.7))), 0.0), 9.0);
            mark = look < 3.25 ? 1.0 : 0.88;
        } else {
            if (first && x < 0.0) { d = look > 1.5 && look < 2.5 ? max(d, -x) : length(q) - hw; }
            if (last && x > len) { d = look > 1.5 && look < 2.5 ? max(d, x - len - hw * abs(w)) : length(in.pixel - s.to) - hw; }
            if (look > 0.5 && look < 1.5) {
                // Twisted strands.
                float lay = far / (hw * 1.5) + w * 0.75, strand = abs(fract(lay) - 0.5) * 2.0, fine = smoothstep(1.2, 2.5, hw);
                mark = mix(1.0, 0.68 + 0.42 * sqrt(1.0 - strand * strand), fine);
            } else if (look > 1.5 && look < 2.5) {
                // Satin catches the light where it faces it, and is hemmed.
                float face = dot(along, normalize(float2(0.8, 0.6)));
                normal = normalize(float3(along * face * 0.7, 1.0));
                mark = 0.8 + 0.32 * face * face - 0.14 * smoothstep(0.72, 0.8, abs(w)) * (1.0 - smoothstep(0.86, 0.94, abs(w)));
                glint = 0.28 * pow(abs(face), 6.0) * exp(-pow((w + 0.25) * 2.2, 2.0));
            } else if (look > 3.5) {
                // Hair, lying toward the tip.
                float fine = smoothstep(1.5, 4.0, hw), hair = sin(w * 13.0 + sin(far / hw * 1.7) * 1.3) * 0.5 + sin(w * 29.0 - far / hw * 2.3) * 0.5;
                mark = 1.0 + 0.1 * fine * hair;
                d += fine * hw * 0.05 * hair;
            }
        }
        float cover = saturate(0.5 - d / max(fwidth(d), 1e-3));
        float key = max(dot(normal, normalize(float3(-0.45, -0.65, 0.75))), 0.0);
        float3 rgb = col * (0.62 + 0.52 * key) * mark + mix(col, float3(1.0), 0.7) * glint;
        if (lights.count > 0u) { rgb += col * evalDynamicLights(in.pixel, normal, 0.6, lights) * 0.85; }
        float a = cover * s.inner.a;
        return float4(rgb * max(s.extra.x, 0.0) * a, a);
    }
    """
}
