// Soft-fill instanced Metal rasteriser (migrated from EffectMetalRenderer.swift).
#include <metal_stdlib>
using namespace metal;

struct Shape { float2 from; float2 to; float radius; float radial; float2 pad; float4 inner; float4 mid; };
struct Varying { float4 position [[position]]; float2 pixel; uint shape [[flat]]; };

vertex Varying haloSoftVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                              const device Shape *shapes [[buffer(0)]], constant float2 &viewport [[buffer(1)]]) {
    Shape s = shapes[iid];
    float pad = s.radius + 1.5;
    float2 lo = min(s.from, s.to) - pad, hi = max(s.from, s.to) + pad;
    float2 corner = float2(vid & 1 ? hi.x : lo.x, vid & 2 ? hi.y : lo.y);
    Varying out;
    out.position = float4(corner / viewport * float2(2, -2) + float2(-1, 1), 0, 1);
    out.pixel = corner;
    out.shape = iid;
    return out;
}

static float segment(float2 p, float2 a, float2 b) {
    float2 ab = b - a;
    float h = dot(ab, ab) > 0 ? clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0) : 0.0;
    return length(p - (a + ab * h));
}

fragment float4 haloSoftFragment(Varying in [[stage_in]], const device Shape *shapes [[buffer(0)]],
                                 const device float2 *points [[buffer(1)]],
                                 texture2d_array<float> puffs [[texture(0)]]) {
    Shape s = shapes[in.shape];
    if (s.radial > 4.5) {
        // A puff sprite: the pixel turned back by the rotation into the sprite's square, its premultiplied grey light
        // multiplied by the colour, at the colour's alpha.
        constexpr sampler linear(filter::linear, address::clamp_to_zero);
        float2 q = in.pixel - s.from;
        float cr = cos(s.mid.y), sr = sin(s.mid.y);
        float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
        float2 uv = local / max(2 * s.radius, 1e-4) + 0.5;
        float4 t = puffs.sample(linear, uv, uint(s.mid.x));
        return float4(t.rgb * s.inner.rgb * s.inner.a, t.a * s.inner.a);
    }
    float d;
    uint count = uint(s.pad.y);
    if (count > 0 && s.radial > 3.5) {
        // A closed polygon, filled (nonzero and even-odd agree for the simple outlines drawn): signed distance to its
        // edges, negative inside.
        uint first = uint(s.pad.x);
        float2 p = in.pixel, v0 = points[first];
        float nearest = dot(p - v0, p - v0), sign = 1;
        for (uint i = 0, j = count - 1; i < count; j = i, i++) {
            float2 vi = points[first + i], vj = points[first + j];
            float2 e = vj - vi, w = p - vi;
            float2 b = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-8), 0.0, 1.0);
            nearest = min(nearest, dot(b, b));
            bool3 crossing = bool3(p.y >= vi.y, p.y < vj.y, e.x * w.y > e.y * w.x);
            if (all(crossing) || all(!crossing)) { sign = -sign; }
        }
        float coverage = clamp(0.5 - sign * sqrt(nearest), 0.0, 1.0);
        float a = s.inner.a * coverage;
        return float4(s.inner.rgb * a, a);
    }
    if (count > 0) {
        // A polyline: the nearest of its segments, so overlaps fill once, as a stroked path does.
        uint first = uint(s.pad.x);
        d = segment(in.pixel, points[first], points[first]);
        for (uint i = 1; i < count; i++) { d = min(d, segment(in.pixel, points[first + i - 1], points[first + i])); }
    } else {
        d = segment(in.pixel, s.from, s.to);
    }
    float coverage = clamp(s.radius - d + 0.5, 0.0, 1.0);
    float4 c;
    if (s.radial > 2.5) {
        // Night backdrop: from mid.w of the radius out, inner.a, mid.x at 55%, mid.y at 88%, mid.z at the rim and beyond.
        float r0 = s.radius * s.mid.w;
        float t = clamp((d - r0) / max(s.radius - r0, 1e-4), 0.0, 1.0);
        float a = t < 0.55 ? mix(s.inner.a, s.mid.x, t / 0.55)
                : t < 0.88 ? mix(s.mid.x, s.mid.y, (t - 0.55) / 0.33)
                : mix(s.mid.y, s.mid.z, (t - 0.88) / 0.12);
        c = float4(s.inner.rgb, a);
    } else if (s.radial > 1.5) {
        // Profile: alpha inner.a at the centre, mid.y at mid.x, mid.w at mid.z, 0 at the rim.
        float t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
        float a = t < s.mid.x ? mix(s.inner.a, s.mid.y, t / max(s.mid.x, 1e-4))
                : t < s.mid.z ? mix(s.mid.y, s.mid.w, (t - s.mid.x) / max(s.mid.z - s.mid.x, 1e-4))
                : mix(s.mid.w, 0.0, (t - s.mid.z) / max(1.0 - s.mid.z, 1e-4));
        c = float4(s.inner.rgb, a);
    } else if (s.radial > 0.5) {
        float t = d / max(s.radius, 1e-4);
        float4 outer = float4(s.mid.rgb, 0);
        c = t < 0.5 ? mix(s.inner, s.mid, t * 2) : mix(s.mid, outer, clamp(t * 2 - 1, 0.0, 1.0));
    } else {
        c = s.inner;
    }
    float a = c.a * coverage;
    return float4(c.rgb * a, a);
}
