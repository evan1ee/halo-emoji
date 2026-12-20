import Foundation
import HaloFXCore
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
    static func pose(_ liquid: EffectScript.Liquid, at t: Double, size: CGSize, shake: CGVector = .zero) -> Pose? {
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

    /// Part of the liquid source: `LightUniforms` and `evalPointLight` come from the compositor, `sceneCut` from the masks.
    static let shaderSource = """

    struct LiquidUniforms {
        float2 viewport;
        float2 span;
        float2 counts;
        float2 join;
        float4 look;
        float4 body;
        float4 edge;
    };

    struct LiquidVarying { float4 position [[position]]; };

    vertex LiquidVarying haloLiquidVertex(uint vid [[vertex_id]]) {
        LiquidVarying out;
        out.position = float4(vid & 1 ? 3.0 : -1.0, vid & 2 ? 3.0 : -1.0, 0.0, 1.0);
        return out;
    }

    // Distance to a drop drawn out behind itself: wide at the head `a`, a third as wide at the tail `b`. Gradient in yz.
    static float3 liquidDrop(float2 p, float2 a, float2 b, float r) {
        float2 e = b - a, w = p - a;
        float h = saturate(dot(w, e) / max(dot(e, e), 1e-4));
        float2 q = w - e * h;
        float len = max(length(q), 1e-4);
        return float3(len - r * (1.0 - 0.66 * h), q / len);
    }

    fragment float4 haloLiquidFragment(LiquidVarying in [[stage_in]],
                                       constant LiquidUniforms &u [[buffer(0)]],
                                       constant float *tops [[buffer(1)]],
                                       constant float4 *drops [[buffer(2)]],
                                       constant LightUniforms &lights [[buffer(3)]],
                                       constant SceneUniforms &scene [[buffer(5)]],
                                       texture2d<float> behind [[texture(0)]]) {
        float2 p = in.position.xy;
        float px = u.join.y, k = u.join.x;
        bool bends = u.look.z > 0.5;
        float left = sceneCut(p, scene);
        if (left < 0.002) { return bends ? behind.read(uint2(p)) : float4(0.0); }
        uint heights = uint(u.counts.x), count = uint(u.counts.y);

        // Everything liquid as one soft union: the nearer a part, the more it says about the distance and its direction.
        float nearest = 1e9, pool = 1e9;
        float2 poolSlope = float2(0.0, -1.0);
        if (heights > 1u) {
            float s = clamp((p.x - u.span.x) / max(u.span.y - u.span.x, 1.0), 0.0, 1.0) * float(heights - 1u);
            uint i = min(uint(s), heights - 2u);
            float y = mix(tops[i], tops[i + 1u], s - float(i));
            float before = tops[i] - tops[max(i, 1u) - 1u], here = tops[i + 1u] - tops[i];
            float after = tops[min(i + 2u, heights - 1u)] - tops[i + 1u], f = s - float(i);
            float step = (u.span.y - u.span.x) / float(heights - 1u);
            float slope = (f < 0.5 ? mix((before + here) * 0.5, here, f * 2.0) : mix(here, (here + after) * 0.5, f * 2.0 - 1.0)) / step;
            float turn = 1.0 / sqrt(1.0 + slope * slope);
            // Across the surface near it, straight down further in, where the waves no longer tell.
            pool = (y - p.y) * mix(turn, 1.0, saturate((p.y - y) / (36.0 * px)));
            poolSlope = float2(slope, -1.0) * turn;
            float side = max(u.span.x - p.x, p.x - u.span.y);
            if (side > pool) { pool = side; poolSlope = float2(p.x < u.span.x ? -1.0 : 1.0, 0.0); }
            nearest = pool;
        }
        // Deep under the surface no drop tells any more, and elsewhere only the near ones do.
        float3 parts[24];
        uint near = 0u;
        for (uint i = 0u; i < count && pool > -(drops[1].x * 3.0 + k * 8.0); i++) {
            float4 ends = drops[i * 2u];
            float4 drop = drops[i * 2u + 1u];
            float2 away = p - ends.xy;
            if (dot(away, away) > drop.y) { continue; }
            parts[near] = liquidDrop(p, ends.xy, ends.zw, drop.x);
            nearest = min(nearest, parts[near].x);
            near++;
        }
        float4 under = bends ? behind.read(uint2(p)) : float4(0.0);
        if (nearest > k * 2.0 + 2.0) { return under; }
        float weight = exp((nearest - pool) / k), sum = weight;
        float2 slope = poolSlope * weight;
        for (uint i = 0u; i < near; i++) {
            float w = exp((nearest - parts[i].x) / k);
            sum += w;
            slope += parts[i].yz * w;
        }
        float d = nearest - k * log(sum);
        slope /= sum;
        float cover = saturate(0.5 - d) * left;
        if (cover < 0.002) { return under; }

        // It bulges toward the viewer near its edge, and lies flat inside.
        float inside = max(0.0, -d), rim = 15.0 * px;
        float bulge = saturate(1.0 - inside / rim);
        float3 n = normalize(float3(slope * bulge * bulge * 1.5, 1.0));
        // Slow light moving in the body.
        float t = u.look.w;
        float2 g = p / px * 0.030;
        float sway = sin(g.x * 1.3 + sin(g.y * 1.7 + t * 0.9) * 1.3 + t * 0.6) * sin(g.y * 1.1 - sin(g.x * 1.5 - t * 0.7) * 1.2);
        float caustic = pow(saturate(1.0 - abs(sway)), 7.0);

        float deep = 1.0 - exp(-inside / (70.0 * px));
        float3 body = mix(mix(u.body.rgb, u.edge.rgb, 0.42), u.body.rgb * 0.72, deep);
        body += u.edge.rgb * caustic * 0.20 * (1.0 - deep) * saturate(inside / rim);
        float facing = saturate(dot(n, normalize(float3(-0.35, -0.6, 0.72))));
        body *= 0.72 + 0.42 * facing;
        float3 lit = float3(0.0);
        for (uint i = 0u; i < min(lights.count, 8u); i++) { lit += evalPointLight(lights.lights[i], p, n, 0.5); }
        body += lit * (0.25 + 0.5 * u.body.rgb);

        // A bright line just inside the edge, and the light of a window on what faces it.
        float line = smoothstep(0.0, 1.2 * px, inside) * (1.0 - smoothstep(1.2 * px, 4.2 * px, inside));
        float up = saturate(-n.y * 0.9 + 0.35);
        float3 shine = u.edge.rgb * line * (0.35 + 0.75 * up);
        float spec = pow(saturate(dot(n, normalize(float3(-0.42, -0.62, 0.66)))), 42.0);
        shine += float3(1.0) * spec * 1.25 * smoothstep(0.02, 0.2, bulge);

        float opacity = u.look.x * u.body.a;
        float dense = saturate(opacity + (1.0 - opacity) * bulge * 0.35);
        float3 rgb = body * dense + shine;
        float alpha = saturate(dense + max(max(shine.r, shine.g), shine.b) * 0.6);
        if (!bends) { return float4(rgb, alpha) * cover; }
        constexpr sampler linear(filter::linear, address::clamp_to_edge);
        float2 bend = -n.xy * u.look.y * 30.0 * px + float2(sway, -sway) * u.look.y * 1.6 * px * saturate(inside / rim);
        float4 seen = behind.sample(linear, (p + bend) / u.viewport);
        seen.rgb *= mix(float3(1.0), u.body.rgb + 0.25, 0.45);
        float4 mixed = float4(rgb + seen.rgb * (1.0 - dense), alpha + seen.a * (1.0 - alpha));
        return mix(under, mixed, cover);
    }
    """
    #endif
}
