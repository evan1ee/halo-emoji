// Light & Surface passes: SwiftUI stitchable shaders applied to the effect layer (and, through the host hook, to the
// timeline). Every function is a pure function of (position, uniforms), so a frame stays f(script, t).
// `kind` selects the variant; it must match `EffectPass.Kind.shaderIndex`.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Float32 twin of EffectNoise.value (same lattice-and-quintic-fade construction; hash differs, so it matches in
// character rather than bit for bit).
static float haloHash(float3 p, float seed) {
    int3 i = int3(floor(p));
    uint h = uint(i.x) * 0x8da6b343u ^ uint(i.y) * 0xd8163841u ^ uint(i.z) * 0xcb1ab31fu ^ uint(seed);
    h ^= h >> 15; h *= 0x2c1b3c6du; h ^= h >> 12; h *= 0x297a2d39u; h ^= h >> 15;
    return float(h) / 4294967295.0 * 2.0 - 1.0;
}

static float haloValueNoise(float3 p, float seed) {
    float3 i = floor(p), f = p - i;
    float3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float x00 = mix(haloHash(i, seed), haloHash(i + float3(1, 0, 0), seed), u.x);
    float x10 = mix(haloHash(i + float3(0, 1, 0), seed), haloHash(i + float3(1, 1, 0), seed), u.x);
    float x01 = mix(haloHash(i + float3(0, 0, 1), seed), haloHash(i + float3(1, 0, 1), seed), u.x);
    float x11 = mix(haloHash(i + float3(0, 1, 1), seed), haloHash(i + float3(1, 1, 1), seed), u.x);
    return mix(mix(x00, x10, u.y), mix(x01, x11, u.y), u.z);
}

static float haloFbm(float3 p, float seed) {
    float sum = 0.0, amp = 0.5, norm = 0.0;
    for (int o = 0; o < 4; o++) {
        sum += amp * haloValueNoise(p, seed + float(o));
        norm += amp;
        amp *= 0.5;
        p *= 2.0;
    }
    return sum / norm;
}

// Distortion: returns where to sample the layer for the pixel at `position`.
// 0 swirl, 1 lens (gravitational), 2 shockwave, 3 ripple, 4 shimmer (heat).
[[ stitchable ]] float2 haloDistort(float2 position, float kind, float2 center, float radius, float strength, float width,
                                   float time, float seed) {
    float2 d = position - center;
    float dist = length(d);
    float2 dir = dist > 1e-3 ? d / dist : float2(0.0, 0.0);
    if (kind < 0.5) {
        if (dist >= radius || radius <= 0.0) { return position; }
        float k = 1.0 - dist / radius;
        float a = strength * 3.14159265 * k * k;
        float c = cos(a), s = sin(a);
        return center + float2(d.x * c - d.y * s, d.x * s + d.y * c);
    } else if (kind < 1.5) {
        // Lens equation β = θ − θE²/θ: light from behind the mass is bent outward; inside the Einstein ring the image flips.
        float einstein = radius * sqrt(max(strength, 0.0));
        float source = dist - einstein * einstein / max(dist, 1.0);
        return center + dir * source;
    } else if (kind < 2.5) {
        float x = (dist - radius) / max(width, 1.0);
        float push = exp(-x * x) * x;
        return position - dir * push * strength * width;
    } else if (kind < 3.5) {
        float phase = (dist - time * width * 2.0) / max(width, 1.0) * 6.2831853;
        float amp = strength * exp(-dist / max(radius, 1.0));
        return position + dir * sin(phase) * amp;
    } else {
        float mask = radius > 0.0 ? smoothstep(radius, radius * 0.5, dist) : 1.0;
        float2 q = position / max(width, 1.0);
        float2 n = float2(haloFbm(float3(q, time * 2.0), seed), haloFbm(float3(q + 17.0, time * 2.0), seed));
        return position + n * strength * mask;
    }
}

// Generators, drawn on a rectangle the size of the stage: 0 fog volume, 1 ring (SDF, plasma edge), 2 sky gradient.
// Returns premultiplied colour.
[[ stitchable ]] half4 haloGenerate(float2 position, half4 color, float kind, float2 center, float radius, float strength,
                                   float width, float time, float seed, half4 colorA, half4 colorB, float2 size) {
    if (kind < 0.5) {
        float cell = max(width, 1.0);
        float n = haloFbm(float3(position / cell, time * 0.25), seed) * 0.5 + 0.5;
        n += 0.35 * haloFbm(float3(position / (cell * 0.45) + 31.0, time * 0.4), seed);
        float edge = radius > 0.0 ? smoothstep(radius, radius * 0.35, length(position - center)) : 1.0;
        float alpha = saturate((n - 0.35) * 1.6) * strength * edge * float(colorA.a);
        return half4(colorA.rgb * half(alpha), half(alpha));
    } else if (kind < 1.5) {
        float d = abs(length(position - center) - radius) - width * 0.5;
        float core = 1.0 - smoothstep(-1.0, 1.0, d);
        float glow = exp(-max(d, 0.0) / max(width * 1.5, 1.0)) * 0.6;
        float angle = atan2(position.y - center.y, position.x - center.x);
        float flicker = 0.75 + 0.25 * haloValueNoise(float3(angle * 3.0, time * 3.0, 0.0), seed);
        float alpha = saturate((core + glow) * strength * flicker) * float(colorA.a);
        half3 rgb = mix(colorA.rgb, half3(1.0), half(core * 0.6));
        return half4(rgb * half(alpha), half(alpha));
    } else {
        float y = saturate(position.y / max(size.y, 1.0));
        half4 c = mix(colorA, colorB, half(y));
        float alpha = float(c.a) * strength;
        return half4(c.rgb * half(alpha), half(alpha));
    }
}

// The camera's chromatic aberration: red samples outward and blue inward by `spread` of the distance from the centre.
[[ stitchable ]] half4 haloChroma(float2 position, SwiftUI::Layer layer, float2 size, float spread) {
    float2 shift = (position - size * 0.5) * spread;
    half4 here = layer.sample(position);
    return half4(layer.sample(position + shift).r, here.g, layer.sample(position - shift).b, here.a);
}

// Colour passes on the effect layer: 0 tint toward `tint` by strength, 1 dissolve (noise threshold `strength` with a
// glowing rim in `tint`), 2 grade (keep each pixel's luminance, move its hue toward `tint`'s by strength).
[[ stitchable ]] half4 haloColor(float2 position, half4 color, float kind, float strength, float width, float seed, half4 tint) {
    if (kind < 0.5) {
        half3 rgb = mix(color.rgb, tint.rgb * color.a, half(saturate(strength)));
        return half4(rgb, color.a);
    }
    if (kind > 1.5) {
        // Rec. 709 luminance; premultiplied colour scales it by alpha, so the graded colour stays premultiplied.
        half3 weights = half3(0.2126h, 0.7152h, 0.0722h);
        half luma = dot(color.rgb, weights);
        half3 graded = tint.rgb * (luma / max(dot(tint.rgb, weights), half(1e-3)));
        half3 rgb = mix(color.rgb, min(graded, half3(color.a)), half(saturate(strength)));
        return half4(rgb, color.a);
    }
    float n = haloFbm(float3(position / max(width, 1.0), 0.0), seed) * 0.5 + 0.5;
    float edge = n - strength;
    if (edge < 0.0) { return half4(0.0); }
    float rim = 1.0 - smoothstep(0.0, 0.06, edge);
    return half4(color.rgb + tint.rgb * half(rim) * color.a, color.a);
}
