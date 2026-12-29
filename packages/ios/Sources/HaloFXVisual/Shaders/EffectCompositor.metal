// Unified Metal HDR compositor, blade, chain, liquid, and scene-mask shaders.
#include <metal_stdlib>
using namespace metal;

constant bool haloUseScene [[function_constant(1)]];


struct SceneUniforms {
    float4 place;
    float4 shape;
    float4 more;
    float4 corners[8];
};

static float2 sceneCorner(constant SceneUniforms &m, uint i) { return i & 1u ? m.corners[i / 2u].zw : m.corners[i / 2u].xy; }

static float sceneCut(float2 p, constant SceneUniforms &m) {
    float kind = abs(m.more.w);
    if (kind < 0.5) { return 1.0; }
    float2 q = p - m.shape.xy;
    float d;
    if (kind < 1.5) { d = length(q) - m.shape.z; }
    else if (kind < 2.5) { d = abs(length(q) - m.shape.z) - m.shape.w; }
    else if (kind < 3.5) { d = m.shape.z - dot(q, m.more.xy); }
    else {
        uint n = uint(m.place.w);
        float best = 1e12;
        bool inside = false;
        float2 b = sceneCorner(m, n - 1u);
        for (uint i = 0u; i < n; i++) {
            float2 a = sceneCorner(m, i), e = b - a, w = p - a;
            float2 r = w - e * saturate(dot(w, e) / max(dot(e, e), 1e-6));
            best = min(best, dot(r, r));
            if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) { inside = !inside; }
            b = a;
        }
        d = inside ? -sqrt(best) : sqrt(best);
    }
    float left = saturate(0.5 - d / m.more.z);
    return m.more.w < 0.0 ? 1.0 - left : left;
}


struct Shape {
    float2 from;
    float2 to;
    float radius;
    float kind;
    float2 pad;
    float4 inner;
    float4 mid;
    float4 extra;
};

struct ShapeVarying {
    float4 position [[position]];
    float2 pixel;
    uint shape [[flat]];
};

struct SpriteUniforms {
    float2 viewport;
    float2 center;
    float2 size;
    float2 anchor;
    float2 scale;
    float rotation;
    float opacity;
    float4 tint;
    float4 uvRect;
    float4 look0;     // (skewX, skewY, margin, time)
    float4 look1;     // (tintAmount, glow, blur, wave)
    float4 look2;     // (melt, curl, bulge, -)
    float4 tintColor;
    float4 glowColor;
    float4 smear0;    // how far the picture moves while the shutter is open: (at its corner, more per u)
    float4 smear1;    // (more per v, pixels, growth of the quad)
};

struct PointLightGPU {
    float4 posRadius;      // (x, y, radius, falloff)
    float4 colorIntensity; // (r, g, b, intensity)
    float4 rimPad;         // (rim, 0, 0, 0)
};

struct LightUniforms {
    uint count;
    uint pad0;
    uint pad1;
    uint pad2;
    PointLightGPU lights[8];
};

struct SpriteVarying {
    float4 position [[position]];
    float2 uv;
    float2 pixel;
};

struct FullVarying {
    float4 position [[position]];
    float2 uv;
};

struct PassUniforms {
    float2 viewport;
    float2 center;
    float kind;
    float radius;
    float strength;
    float width;
    float time;
    float seed;
    float scale;
    float pad0;
    float4 colorA;
    float4 colorB;
};

struct PostUniforms {
    float2 texelSize;
    float offset;
    float threshold;
    float bloomStrength;
    float exposure;
    float camZoom;
    float camRoll;
    float2 camPan;
    float chromaAberration;
    float pad1;
};

struct DistortBatchUniforms {
    uint count;
    uint pad0;
    uint pad1;
    uint pad2;
    PassUniforms passes[8];
};

// MARK: Fast Texture-Backed 3D Smooth Value Noise (1 hardware bilinear sample per octave)
static half haloTexNoise3D(float3 p, float seed, texture2d<half> noiseTex) {
    constexpr sampler wrapLinear(filter::linear, address::repeat);
    float3 q = p + float3(seed * 0.37, seed * 0.71, seed * 0.19);
    float3 i = floor(q);
    float3 f = q - i;
    f = f * f * (3.0 - 2.0 * f);
    float2 uv = (i.xy + float2(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
    half2 rg = noiseTex.sample(wrapLinear, uv).rg;
    return mix(rg.x, rg.y, half(f.z)) * 2.0h - 1.0h;
}

static half haloTexFbm(float3 p, float seed, texture2d<half> noiseTex) {
    half sum = 0.5714286h * haloTexNoise3D(p, seed, noiseTex);
    sum += 0.2857143h * haloTexNoise3D(p * 2.03 + 11.3, seed + 1.0, noiseTex);
    sum += 0.1428571h * haloTexNoise3D(p * 4.07 + 23.7, seed + 2.0, noiseTex);
    return sum;
}

static half haloTexFbm2(float3 p, float seed, texture2d<half> noiseTex) {
    return 0.6666667h * haloTexNoise3D(p, seed, noiseTex)
         + 0.3333333h * haloTexNoise3D(p * 2.03 + 11.3, seed + 1.0, noiseTex);
}

static float segmentDist(float2 p, float2 a, float2 b) {
    float2 ab = b - a;
    float h = dot(ab, ab) > 0.0 ? clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0) : 0.0;
    return length(p - (a + ab * h));
}

// Whether a pixel at the joint `j` of a-j-b belongs to j-b. Around a corner both are exactly as far, so the side of the joint
// decides there: both quads then agree whatever the rounding, and no pixel is drawn twice or by neither.
static bool pastJoint(float2 p, float2 a, float2 j, float2 b) {
    float before = segmentDist(p, a, j), after = segmentDist(p, j, b);
    if (abs(before - after) > 0.01) { return after < before; }
    float2 u = j - a, v = b - j;
    // Not zero: a symmetric ring puts whole columns of pixels exactly on the joint, where the sign is only rounding.
    return dot(p - j, u / max(length(u), 1e-4) + v / max(length(v), 1e-4)) >= 0.0137;
}

// MARK: Instanced Shapes / Particles
vertex ShapeVarying haloCompShapeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        const device Shape *shapes [[buffer(0)]],
                                        constant float2 &viewport [[buffer(1)]],
                                        const device float2 *points [[buffer(2)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[iid];
    // Early-cull fully transparent shapes so they never emit a quad.
    bool invisible = (s.kind > 4.5 && s.kind < 8.5 || s.kind > 9.5)
        ? (s.inner.a < 0.002)
        : ((s.kind < 1.5 || (s.kind > 3.5 && s.kind < 4.5)) && s.inner.a < 0.002 && s.mid.a < 0.002);
    if (invisible) {
        ShapeVarying dead;
        dead.position = float4(2.0, 2.0, 0.0, 1.0);
        dead.pixel = float2(0.0);
        dead.shape = iid;
        return dead;
    }
    // `extra.y` of a solid shape: how many pixels wide its edge is, more than 1 when it is out of focus (FocusRules.swift).
    float pad = s.radius + 2.0 + (s.kind < 0.5 ? max(s.extra.y - 1.0, 0.0) * 0.5 : 0.0);
    float2 lo = min(s.from, s.to) - pad, hi = max(s.from, s.to) + pad;
    // Foot-lapping smoke copies only show inside the small foot ellipse around `s.pad`: clamp the quad to it.
    if (s.kind > 4.5 && s.kind < 5.5 && s.extra.w > 0.0) {
        float footX = s.extra.y * 1.28;
        float footY = footX / 3.2;
        lo = max(lo, s.pad - float2(footX, footY));
        hi = min(hi, s.pad + float2(footX, footY));
        if (lo.x >= hi.x || lo.y >= hi.y) {
            ShapeVarying dead;
            dead.position = float4(2.0, 2.0, 0.0, 1.0);
            dead.pixel = float2(0.0);
            dead.shape = iid;
            return dead;
        }
    }
    float2 corner = float2(vid & 1 ? hi.x : lo.x, vid & 2 ? hi.y : lo.y);
    // Lines and polygons (kinds 0 to 4 and 9) get a box turned along their longest edge when it is smaller: an upright
    // box around a slanted beam shades most of the screen for nothing.
    if (s.kind < 4.5 || (s.kind > 8.5 && s.kind < 9.5)) {
        uint count = uint(s.pad.y), first = uint(s.pad.x);
        float2 axis = s.to - s.from;
        if (count > 1) {
            axis = float2(0.0);
            for (uint i = 0; i + 1 < count; i++) {
                float2 e = points[first + i + 1] - points[first + i];
                if (dot(e, e) > dot(axis, axis)) { axis = e; }
            }
        }
        float reach = length(axis);
        if (reach > 1.0) {
            float2 u = axis / reach, v = float2(-u.y, u.x);
            float2 a = float2(dot(s.from, u), dot(s.from, v)), b = float2(dot(s.to, u), dot(s.to, v));
            float2 tlo = min(a, b), thi = max(a, b);
            if (count > 1) {
                tlo = float2(1e9); thi = float2(-1e9);
                for (uint i = 0; i < count; i++) {
                    float2 q = float2(dot(points[first + i], u), dot(points[first + i], v));
                    tlo = min(tlo, q); thi = max(thi, q);
                }
            }
            tlo -= pad; thi += pad;
            float2 tight = thi - tlo, upright = hi - lo;
            if (tight.x * tight.y < upright.x * upright.y * 0.9) {
                corner = u * (vid & 1 ? thi.x : tlo.x) + v * (vid & 2 ? thi.y : tlo.y);
            }
        }
        // A ray or a cone of light is a triangle: draw that and not its box, half of which it leaves empty. Each edge moves
        // out by the margin, and the fourth corner repeats the third.
        if (s.kind > 8.5 && count == 3) {
            uint k = min(vid, 2u);
            float2 p = points[first + k];
            float2 before = p - points[first + (k + 2) % 3], after = points[first + (k + 1) % 3] - p;
            float turn = before.x * after.y - before.y * after.x;
            if (abs(turn) > 1e-3) {
                float way = turn > 0.0 ? 1.0 : -1.0;
                float2 n = way * float2(before.y, -before.x) / length(before), m = way * float2(after.y, -after.x) / length(after);
                corner = p + (n + m) * pad / max(1.0 + dot(n, m), 0.02);
            }
        }
    }
    ShapeVarying out;
    out.position = float4((haloUseScene ? (corner * scene.place.x + scene.place.yz) : corner) / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    out.pixel = corner;
    out.shape = iid;
    return out;
}

// MARK: 2D Dynamic Lighting Helpers (up to 8 active point lights)
static half3 evalPointLight(PointLightGPU l, float2 pixel, half3 normal, half thickness) {
    float2 delta = l.posRadius.xy - pixel;
    float dist = length(delta);
    float radius = max(l.posRadius.z, 1.0);
    if (dist >= radius) { return half3(0.0h); }
    half atten = half(pow(saturate(1.0 - dist / radius), max(l.posRadius.w, 0.25)));
    half3 ldir = half3(normalize(float3(delta, radius * 0.35)));
    half ndotl = saturate(dot(normal, ldir) * 0.65h + 0.35h);
    half scatter = (1.0h - thickness * 0.45h) * 0.55h;
    return half3(l.colorIntensity.rgb) * (half(l.colorIntensity.w) * atten * (ndotl + scatter));
}

static half3 evalDynamicLights(float2 pixel, half3 normal, half thickness, constant LightUniforms &lu) {
    half3 accum = half3(0.0h);
    for (uint i = 0u; i < min(lu.count, 8u); i++) { accum += evalPointLight(lu.lights[i], pixel, normal, thickness); }
    return accum;
}

// An emoji under the lights: an even bounce over its face plus each light's own `rim` along its outline (`edge`, 0...1).
// 0.65 is the schema's default rim, at which the outline takes 0.75 of the light.
static half3 evalEmojiLights(float2 pixel, half3 normal, half edge, constant LightUniforms &lu) {
    half3 accum = half3(0.0h);
    for (uint i = 0u; i < min(lu.count, 8u); i++) {
        half rim = half(lu.lights[i].rimPad.x / 0.65);
        accum += evalPointLight(lu.lights[i], pixel, normal, 0.7h) * (0.22h + edge * 0.75h * rim);
    }
    return accum;
}

// Lightweight volumetric domain-warped fire shader (Kind 10: no lights, no Kind 11-14 branches).
fragment half4 haloCompFireFragment(ShapeVarying in [[stage_in]],
                                    const device Shape *shapes [[buffer(0)]],
                                    texture2d<half> noiseTex [[texture(3)]],
                                    constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[in.shape];
    float2 q = in.pixel - s.from;
    float cr = cos(s.pad.x), sr = sin(s.pad.x);
    float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
    float r = length(p);
    if (r > 1.0) { return half4(0.0h); }
    float t = s.pad.y;
    float seed = s.mid.y;
    half gain = half(max(s.extra.x, 0.0));
    half blur = half(max(s.extra.y - 1.0, 0.0) * 0.5);
    half bf = saturate(blur / half(max(s.radius, 1e-3)));
    float2 warp = float2(
        float(haloTexFbm2(float3(p * 2.4 + float2(0.0, t * 2.6), t * 0.8), seed, noiseTex)),
        float(haloTexFbm2(float3(p * 2.4 + float2(5.2, t * 2.9), t * 0.8), seed + 7.0, noiseTex))
    );
    half f = haloTexFbm(float3((p + warp * 0.42) * 3.0 + float2(0.0, t * 3.4), t * 1.1), seed + 13.0, noiseTex) * 0.5h + 0.5h;
    if (bf > 0.0h) { f = mix(f, 0.5h, bf * 0.5h); }
    half age = half(s.mid.x);
    half hr = half(r);
    half mask = bf > 0.0h
        ? smoothstep(1.0h, max(0.02h, 0.12h - bf * 0.12h), hr + (0.5h - f) * (0.7h + age * 1.1h) + age * 0.12h) * smoothstep(1.0h, max(0.0h, 1.0h - bf * 1.5h), hr)
        : smoothstep(1.0h, 0.12h, hr + (0.5h - f) * (0.7h + age * 1.1h) + age * 0.12h);
    half temp = saturate(mask * (0.42h + 1.02h * f) * (1.18h - age * 0.72h));
    half3 col = mix(half3(0.45h, 0.05h, 0.01h), half3(1.0h, 0.36h, 0.04h), smoothstep(0.08h, 0.45h, temp));
    col = mix(col, half3(1.0h, 0.86h, 0.35h), smoothstep(0.45h, 0.78h, temp));
    col = mix(col, half3(1.8h, 1.75h, 1.55h), smoothstep(0.78h, 1.0h, temp));
    col = mix(col, col * half3(s.inner.rgb) * 1.6h, 0.25h);
    half a = saturate(mask * smoothstep(0.08h, 0.32h, temp) * half(s.inner.a));
    half4 outc = half4(col * gain * a, a);
    return haloUseScene ? outc * half(sceneCut(in.position.xy, scene)) : outc;
}

fragment float4 haloCompElementalFragment(ShapeVarying in [[stage_in]],
                                          const device Shape *shapes [[buffer(0)]],
                                          constant LightUniforms &lights [[buffer(2)]],
                                          texture2d<half> noiseTex [[texture(3)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[in.shape];
    float gain = max(s.extra.x, 0.0);
    float blur = max(s.extra.y - 1.0, 0.0) * 0.5;
    float bf = saturate(blur / max(s.radius, 1e-3));

    // Kind 11: Stateless Accretion / Plasma Ring (material.plasmaRing)
    if (s.kind > 10.5 && s.kind < 11.5) {
        float2 q = in.pixel - s.from;
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
        float r = length(p);
        if (r > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float angle = atan2(p.y, p.x);
        float t = s.pad.y;
        float seed = s.mid.y;
        float swirl = float(haloTexFbm(float3(cos(angle * 2.0 + t * 2.4) * 1.8, sin(angle * 2.0 + t * 2.4) * 1.8, r * 4.5 - t * 1.8), seed, noiseTex)) * 0.5 + 0.5;
        float ringDist = abs(r - 0.62);
        float photonRing = bf > 0.0 ? exp(-ringDist * (16.0 / (1.0 + bf * 10.0))) : exp(-ringDist * 16.0);
        float disk = (bf > 0.0 ? exp(-ringDist * (4.8 / (1.0 + bf * 4.0))) : exp(-ringDist * 4.8)) * (0.45 + 0.85 * swirl);
        float doppler = 0.72 + 0.45 * cos(angle - 0.6);
        float3 warm = s.inner.rgb * float3(1.15, 0.85, 0.55);
        float3 hot = mix(s.inner.rgb, float3(1.5, 1.6, 1.9), 0.7);
        float3 col = mix(warm, hot, saturate(photonRing * 1.2 + doppler * 0.35)) * doppler;
        float fade = bf > 0.0 ? smoothstep(1.0, max(0.0, 1.0 - bf * 1.5), r) : 1.0;
        float a = saturate((disk + photonRing * 1.1) * fade * s.inner.a);
        return haloUseScene ? (float4(col * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(col * gain * a, a));
    }

    // Kind 12: Stateless Caustic / Refractive Water (material.causticWater)
    if (s.kind > 11.5 && s.kind < 12.5) {
        float2 q = in.pixel - s.from;
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
        float r = length(p);
        if (r > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float t = s.pad.y, seed = s.mid.y;
        float n1 = float(haloTexFbm(float3(p * 3.8 + float2(t * 1.2, -t * 0.9), t * 0.7), seed, noiseTex));
        float n2 = float(haloTexFbm(float3(p * 4.6 - float2(t * 1.1, t * 1.4), t * 0.7), seed + 9.0, noiseTex));
        float caustic = pow(saturate(1.0 - abs(n1 + n2) * 1.7), 3.0);
        if (bf > 0.0) { caustic = mix(caustic, 0.35, bf * 0.65); }
        float fresnel = pow(saturate(r), 2.2) * 0.55;
        float edge = bf > 0.0
            ? smoothstep(1.0, max(0.0, 0.55 - bf * 0.55), r + n1 * 0.18 * (1.0 - bf * 0.5))
            : smoothstep(1.0, 0.55, r + n1 * 0.18);
        half3 col = mix(half3(s.inner.rgb), half3(0.82h, 0.98h, 1.0h), saturate(half(caustic * 0.85 + fresnel)));
        col += evalDynamicLights(in.pixel, half3(normalize(float3(n1, n2, 0.8))), 0.4h, lights) * 0.65h;
        half a = half(saturate(edge * (0.45 + 0.55 * caustic + fresnel * 0.4) * s.inner.a));
        half4 outc = half4(col * half(gain) * a, a);
        return haloUseScene ? float4(outc) * sceneCut(in.position.xy, scene) : float4(outc);
    }

    // Kind 13: Stateless Crystalline Ice / Frost Refraction (material.iceCrystal)
    if (s.kind > 12.5 && s.kind < 13.5) {
        float2 q = in.pixel - s.from;
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
        float r = length(p);
        if (r > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float angle = atan2(p.y, p.x);
        float hex = abs(cos(angle * 3.0)) * 0.16;
        float facet = float(haloTexNoise3D(float3(floor(p * 5.0), 0.0), s.mid.y, noiseTex)) * 0.5 + 0.5;
        if (bf > 0.0) { facet = mix(facet, 0.5, bf * 0.65); }
        float edge = bf > 0.0
            ? smoothstep(1.0, max(0.0, 0.68 - bf * 0.65), r + hex * (1.0 - bf * 0.5))
            : smoothstep(1.0, 0.68, r + hex);
        float rim = smoothstep(0.55, 0.92, r + hex) * edge;
        float spec = pow(saturate(facet), 2.5) * 0.85 * (bf > 0.0 ? (1.0 - bf * 0.6) : 1.0);
        half3 col = mix(half3(s.inner.rgb), half3(0.92h, 0.98h, 1.0h), saturate(half(spec + rim * 0.8)));
        col += evalDynamicLights(in.pixel, half3(normalize(float3(p.x, p.y, 0.6))), 0.3h, lights) * 0.8h;
        half a = half(saturate(edge * (0.55 + 0.45 * facet + rim * 0.5) * s.inner.a));
        half4 outc = half4(col * half(gain) * a, a);
        return haloUseScene ? float4(outc) * sceneCut(in.position.xy, scene) : float4(outc);
    }

    // Kind 14: Stateless Volumetric Light Shafts (material.lightShaft)
    if (s.kind > 13.5) {
        float2 q = in.pixel - s.from;
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
        if (abs(p.x) > 1.0 || abs(p.y) > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float axial = bf > 0.0
            ? saturate(1.0 - abs(p.y)) * smoothstep(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.y)) * smoothstep(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.x))
            : saturate(1.0 - abs(p.y));
        float widthFade = exp(-abs(p.x) * (3.2 - axial * 1.4));
        float rays = 0.55 + 0.45 * float(haloTexFbm(float3(p.x * 7.5, p.y * 1.2 - s.pad.y * 0.4, s.pad.y * 0.25), s.mid.y, noiseTex));
        if (bf > 0.0) { rays = mix(rays, 0.78, bf * 0.7); }
        float a = saturate(axial * widthFade * rays * s.inner.a);
        float3 col = mix(s.inner.rgb, float3(1.0), saturate(widthFade * 0.45)) * gain;
        return haloUseScene ? (float4(col * a, a)) * sceneCut(in.position.xy, scene) : (float4(col * a, a));
    }
    return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0));
}

constant bool haloPuffs [[function_constant(0)]];

// Four smooth noises, 0 to 1, in one read.
static half4 smoothNoise4(float2 p, texture2d<half> noiseTex) {
    constexpr sampler wrapLinear(filter::linear, address::repeat);
    float2 i = floor(p), f = p - i;
    return noiseTex.sample(wrapLinear, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0);
}

// The last stretch of a glow, 1 to 0, arriving level: a straight ramp ends in a corner, which reads as the rim of a disc.
// How much of a pixel `inside` pixels within the edge is covered, for an edge `width` pixels wide.
static float edgeCover(float inside, float width) {
    if (width <= 1.0) { return clamp(inside + 0.5, 0.0, 1.0); }
    float u = clamp(inside / width + 0.5, 0.0, 1.0);
    return u * u * (3.0 - 2.0 * u);
}

// A flame picture, read once, or nine times over `reach` when it is out of focus.
static half4 softFlame(texture2d_array<half> flames, float2 uv, float2 reach, uint frame) {
    constexpr sampler linear(filter::linear, address::clamp_to_zero);
    half4 sum = flames.sample(linear, uv, frame);
    if (max(reach.x, reach.y) < 0.02) { return sum; }
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.785398;
        sum += flames.sample(linear, uv + float2(cos(a), sin(a)) * reach * (i % 2 == 0 ? 1.0 : 0.6), frame);
    }
    return sum / 9.0h;
}

static float easeOut(float u) { return (1.0 - u) * (1.0 - u); }

fragment float4 haloCompShapeFragment(ShapeVarying in [[stage_in]],
                                      const device Shape *shapes [[buffer(0)]],
                                      const device float2 *points [[buffer(1)]],
                                      constant LightUniforms &lights [[buffer(2)]],
                                      texture2d_array<half> puffs [[texture(0)]],
                                      texture2d_array<half> flames [[texture(1)]],
                                      texture2d_array<half> puffNormals [[texture(2)]],
                                      texture2d<half> noiseTex [[texture(3)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_zero);
    Shape s = shapes[in.shape];
    // The exact pixel centre: the interpolated one rounds differently in differently turned quads, and the two quads that
    // meet at a joint must agree on whose pixel it is.
    in.pixel = haloUseScene ? (in.position.xy - scene.place.yz) / scene.place.x : in.position.xy;
    float gain = max(s.extra.x, 0.0);

    // Kind 5: Puff sprite with tangent-space normal + dynamic 2D point lighting
    if (haloPuffs) {
        // Early-out outside the foot-lapping ellipse before sampling any texture.
        float footFade = 1.0;
        if (s.extra.w > 0.0) {
            float2 off = (in.pixel - s.pad) / s.extra.y;
            float fl = length(off * float2(1.0, 3.2));
            if (fl > 1.28) { return float4(0.0); }
            footFade = fl;
        }
        float2 q = in.pixel - s.from;
        float cr = cos(s.mid.y), sr = sin(s.mid.y);
        float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
        float2 uv = local / max(2.0 * s.radius, 1e-4) + 0.5;
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return float4(0.0); }
        float2 out = uv * 2.0 - 1.0;
        float r2 = dot(out, out);
        // Puff sprites have zero alpha at r >= 1.0; skip corners before sampling noise or puff textures.
        if (r2 > 1.08) { return float4(0.0); }
        // Noise that rises through the puff rolls its folds, and wears it away from the edge in as it ages.
        half wear = half(s.mid.z);
        float2 roll = uv + float2(s.mid.x * 5.3, s.mid.w * 0.17);
        bool simple = s.extra.z > 0.5;
        half4 broad = smoothNoise4(roll * 2.6, noiseTex);
        half4 fine = simple ? half4(0.5h) : smoothNoise4((roll + float2(broad.xy) * 0.18) * 7.0 + 17.0, noiseTex);
        half4 n = simple ? (broad * 2.0h - 1.0h) : ((broad * 0.62h + fine.gbra * 0.38h) * 2.0h - 1.0h);
        // Less toward the rim, or the roll would push the picture past its square.
        uv += float2(n.xy) * float(0.09h + 0.12h * wear) * saturate(1.15 - r2);
        half4 t = puffs.sample(linear, uv, uint(s.mid.x));
        half eat = smoothstep(-0.5h, 0.15h + 0.75h * wear, t.a + n.z * (0.5h + 0.4h * wear) - wear * (0.35h + 1.1h * half(r2)));
        t *= eat;
        // Wisps: what is left lies in folds, thicker here and thinner there.
        t = min(t * (1.0h + wear * 1.1h * n.w), 1.0h);
        if (!simple) { t.rgb *= 1.0h + 0.5h * (fine.a * 1.2h + broad.r * 0.8h - 1.0h); }
        if (s.extra.w > 0.0) {  // FrameRules.lapping: only around a character's feet.
            t *= half(s.extra.w * (1.0 - smoothstep(0.2, 1.0, footFade + 0.25 * float(n.z))));
        }
        half alpha = t.a * half(s.inner.a);
        if (alpha < 0.002h) { return float4(0.0); }
        half3 dyn = half3(0.0h);
        if (lights.count > 0u) {
            half4 nSample = puffNormals.sample(linear, uv, uint(s.mid.x));
            half3 nLocal = nSample.rgb * 2.0h - 1.0h;
            half hcr = half(cr), hsr = half(sr);
            half3 nWorld = normalize(half3(nLocal.x * hcr - nLocal.y * hsr, nLocal.x * hsr + nLocal.y * hcr, max(nLocal.z, 0.2h)));
            dyn = evalDynamicLights(in.pixel, nWorld, nSample.a, lights);
        }
        // Light bounces around inside pale smoke and fills its folds; soot swallows it. So steam stays white on a white page.
        half3 innerRgb = half3(s.inner.rgb);
        half pale = dot(innerRgb, half3(0.2126h, 0.7152h, 0.0722h));
        half3 body = mix(t.rgb, half3(t.a), 0.72h * pale * pale);
        // A light shows the smoke's own colour and folds: soot stays dark next to a fire, steam does not.
        half3 litRgb = (body + dyn * (0.3h * t.a + 0.8h * t.rgb)) * innerRgb * half(s.inner.a * gain);
        return haloUseScene ? float4(half4(litRgb, alpha)) * sceneCut(in.position.xy, scene) : float4(half4(litRgb, alpha));
    }

    // Kind 6: Expanding Ring SDF
    if (s.kind > 5.5 && s.kind < 6.5) {
        float dist = length(in.pixel - s.from);
        float ringR = s.pad.x;
        float halfW = max(s.pad.y * 0.5, 0.75);
        float d = abs(dist - ringR) - halfW;
        float edge = max(s.extra.y * 0.5, 1.0);
        float core = 1.0 - smoothstep(-0.75 * edge, edge, d);
        float glow = exp(-max(d, 0.0) / max(halfW * 2.4, edge)) * 0.5;
        float a = saturate((core + glow) * s.inner.a);
        float3 rgb = mix(s.inner.rgb, float3(1.0), core * 0.45) * gain;
        return haloUseScene ? (float4(rgb * a, a)) * sceneCut(in.position.xy, scene) : (float4(rgb * a, a));
    }

    // Kind 7: 4-point Glowing Star SDF
    if (s.kind > 6.5 && s.kind < 7.5) {
        float2 q = in.pixel - s.from;
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 p = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.pad.y, 1e-3);
        // Out of focus its rays and its core spread, and thin by as much.
        float w = max(s.extra.y - 1.0, 0.0) * 0.5 / max(s.pad.y, 1e-3);
        float across = 7.0 / (1.0 + 7.0 * w), along = 1.4 / (1.0 + 1.4 * w), round = 6.5 / (1.0 + 4.7 * w * w);
        float spike = max(exp(-abs(p.x) * across) * exp(-abs(p.y) * along),
                          exp(-abs(p.y) * across) * exp(-abs(p.x) * along)) * across * along / 9.8;
        float core = exp(-dot(p, p) * round) * round / 6.5;
        // Gone before the tile ends, or the rays stop in a square.
        float a = saturate((spike * 0.75 + core) * s.inner.a) * (1.0 - smoothstep(0.65, 1.0, length(q) / max(s.radius, 1e-3)));
        float3 rgb = mix(s.inner.rgb, float3(1.0), saturate(core * 0.8)) * gain;
        return haloUseScene ? (float4(rgb * a, a)) * sceneCut(in.position.xy, scene) : (float4(rgb * a, a));
    }

    // Kind 8: Flame sprite
    if (s.kind > 7.5 && s.kind < 8.5) {
        float2 q = in.pixel - s.from;
        if (s.mid.w > 0.5) {
            // Combustion: one leaned sprite of the layered flame, `mid` = (width, height, lean, 1).
            float2 cuv = float2((q.x - s.mid.z * q.y) / max(s.mid.x, 1e-4) + 0.5, q.y / max(s.mid.y, 1e-4) + 0.5);
            if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
            half4 c = softFlame(flames, cuv, s.extra.y * 0.45 / s.mid.xy, uint(s.pad.y) & 15u);
            half4 outc = half4(c.rgb * half3(s.inner.rgb) * half(s.inner.a * gain), c.a * half(s.inner.a));
            return haloUseScene ? float4(outc) * sceneCut(in.position.xy, scene) : float4(outc);
        }
        float cr = cos(s.pad.x), sr = sin(s.pad.x);
        float2 local = float2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
        float2 uv = float2(local.x / max(s.radius * 1.15, 1e-4) + 0.5,
                           local.y / max(s.radius * 2.1, 1e-4) + 0.5);
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        half4 t = softFlame(flames, uv, s.extra.y * 0.45 / (s.radius * float2(1.15, 2.1)), uint(s.pad.y) & 7u);
        if (t.a < 0.002h) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        half a = t.a * half(s.inner.a);
        half4 outc = half4(t.rgb * mix(half3(1.0h), half3(s.inner.rgb), 0.35h) * half(s.inner.a * gain), a);
        return haloUseScene ? float4(outc) * sceneCut(in.position.xy, scene) : float4(outc);
    }

    // Kinds 0..4: Standard soft-fill SDFs (solid, radial, profile, night, polygon, polyline)
    float d;
    uint count = uint(s.pad.y);
    if (count > 0 && s.kind > 3.5) {
        uint first = uint(s.pad.x);
        float2 p = in.pixel, v0 = points[first];
        float nearest = dot(p - v0, p - v0), sign = 1.0;
        for (uint i = 0, j = count - 1; i < count; j = i, i++) {
            float2 a = points[first + i], b = points[first + j];
            float2 e = b - a, w = p - a;
            float2 q = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
            nearest = min(nearest, dot(q, q));
            bool c1 = p.y >= a.y, c2 = p.y < b.y, c3 = e.x * w.y > e.y * w.x;
            if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sign = -sign; }
        }
        d = sign * sqrt(nearest);
    } else if (count > 0) {
        uint first = uint(s.pad.x);
        d = 1e9;
        for (uint i = 0; i + 1 < count; i++) {
            d = min(d, segmentDist(in.pixel, points[first + i], points[first + i + 1]));
        }
    } else {
        d = segmentDist(in.pixel, s.from, s.to);
    }

    if (s.kind > 8.5) {
        // Kind 9: gradient polygon. Alpha follows a four-stop profile along the ramp axis stored after the outline.
        float cov = edgeCover(-d, s.extra.y);
        if (cov <= 0.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        uint first = uint(s.pad.x);
        float2 ra = points[first + count], rb = points[first + count + 1];
        bool radial = points[first + count + 2].x > 0.5;
        float2 ab = rb - ra;
        float t = radial ? length(in.pixel - ra) / max(length(ab), 1e-4)
                         : dot(in.pixel - ra, ab) / max(dot(ab, ab), 1e-6);
        t = clamp(t, 0.0, 1.0);
        float s1 = s.mid.x, a1 = s.mid.y, s2 = s.mid.z, a2 = s.mid.w;
        float a = t < s1 ? mix(s.inner.a, a1, t / max(s1, 1e-4))
                : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4))
                : mix(a2, 0.0, (t - s2) / max(1.0 - s2, 1e-4));
        a *= cov;
        return haloUseScene ? (float4(s.inner.rgb * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(s.inner.rgb * gain * a, a));
    }
    if (s.kind > 3.5) {
        float cov = edgeCover(-d, s.extra.y);
        if (cov <= 0.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float3 lit = s.inner.rgb;
        if (s.extra.z > 0.5 && lights.count > 0u) {
            float2 q = in.pixel - (s.from + s.to) * 0.5;
            float reach = max(length(s.to - s.from) * 0.5 + s.radius, 1.0);
            lit += float3(evalDynamicLights(in.pixel, half3(normalize(float3(q / reach, 0.75))), 0.6h, lights)) * 0.7;
        }
        float a = s.inner.a * cov;
        return haloUseScene ? (float4(lit * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(lit * gain * a, a));
    }
    if (d > s.radius + (s.kind < 0.5 ? max(s.extra.y, 1.0) * 0.5 : 0.5)) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
    // One quad of a longer line: pixels nearer to the neighbouring quad's segment are that quad's to draw.
    uint links = uint(s.extra.w);
    if (count > 0 && links > 0u) {
        uint first = uint(s.pad.x), last = first + count - 1;
        if ((links & 1u) && segmentDist(in.pixel, points[first - 1], points[first]) <= d + 0.01
            && !pastJoint(in.pixel, points[first - 1], points[first], points[first + 1])) { return float4(0.0); }
        if ((links & 2u) && segmentDist(in.pixel, points[last], points[last + 1]) <= d + 0.01
            && pastJoint(in.pixel, points[last - 1], points[last], points[last + 1])) { return float4(0.0); }
    }
    if (s.kind < 0.5) {
        float cov = edgeCover(s.radius - d, s.extra.y);
        if (cov <= 0.0) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
        float3 lit = s.inner.rgb;
        if (s.extra.z > 0.5 && lights.count > 0u) {
            float2 q = in.pixel - (s.from + s.to) * 0.5;
            float reach = max(length(s.to - s.from) * 0.5 + s.radius, 1.0);
            lit += float3(evalDynamicLights(in.pixel, half3(normalize(float3(q / reach, 0.75))), 0.6h, lights)) * 0.7;
        }
        float a = s.inner.a * cov;
        return haloUseScene ? (float4(lit * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(lit * gain * a, a));
    }
    if (d >= s.radius) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }
    float t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
    if (s.kind > 2.5) {
        float s0 = s.mid.w;
        float a = t < s0 ? s.inner.a
                : t < 0.42 ? mix(s.inner.a, s.mid.x, (t - s0) / (0.42 - s0))
                : t < 0.72 ? mix(s.mid.x, s.mid.y, (t - 0.42) / 0.30)
                : mix(s.mid.y, s.mid.z, (t - 0.72) / 0.28);
        return haloUseScene ? (float4(s.inner.rgb * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(s.inner.rgb * gain * a, a));
    }
    if (s.kind > 1.5) {
        float s1 = s.mid.x, a1 = s.mid.y, s2 = s.mid.z, a2 = s.mid.w;
        float a = t < s1 ? mix(s.inner.a, a1, t / max(s1, 1e-4))
                : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4))
                : a2 * easeOut((t - s2) / max(1.0 - s2, 1e-4));
        return haloUseScene ? (float4(s.inner.rgb * gain * a, a)) * sceneCut(in.position.xy, scene) : (float4(s.inner.rgb * gain * a, a));
    }
    float4 c = t < 0.48 ? mix(s.inner, s.mid, t / 0.48) : float4(s.mid.rgb, s.mid.a * easeOut((t - 0.48) / 0.52));
    return haloUseScene ? (float4(c.rgb * gain * c.a, c.a)) * sceneCut(in.position.xy, scene) : (float4(c.rgb * gain * c.a, c.a));
}

// Lightweight radial/soft/night disc shader (kinds 1..3, no polyline points, no sprite textures) for low register pressure.
fragment float4 haloCompDiscFragment(ShapeVarying in [[stage_in]],
                                     const device Shape *shapes [[buffer(0)]],
                                     constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[in.shape];
    float2 px = haloUseScene ? (in.position.xy - scene.place.yz) / scene.place.x : in.position.xy;
    float d = segmentDist(px, s.from, s.to);
    if (d >= s.radius) { return float4(0.0); }
    half gain = half(max(s.extra.x, 0.0));
    half t = half(clamp(d / max(s.radius, 1e-4), 0.0, 1.0));
    half4 outc;
    if (s.kind > 2.5) {
        half s0 = half(s.mid.w);
        half a = t < s0 ? half(s.inner.a)
               : t < 0.42h ? mix(half(s.inner.a), half(s.mid.x), (t - s0) / (0.42h - s0))
               : t < 0.72h ? mix(half(s.mid.x), half(s.mid.y), (t - 0.42h) / 0.30h)
               : mix(half(s.mid.y), half(s.mid.z), (t - 0.72h) / 0.28h);
        outc = half4(half3(s.inner.rgb) * gain * a, a);
    } else if (s.kind > 1.5) {
        half s1 = half(s.mid.x), a1 = half(s.mid.y), s2 = half(s.mid.z), a2 = half(s.mid.w);
        half a = t < s1 ? mix(half(s.inner.a), a1, t / max(s1, 1e-4h))
               : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4h))
               : a2 * half((1.0 - float(t - s2) / max(1.0 - float(s2), 1e-4)) * (1.0 - float(t - s2) / max(1.0 - float(s2), 1e-4)));
        outc = half4(half3(s.inner.rgb) * gain * a, a);
    } else {
        half4 c = t < 0.48h ? mix(half4(s.inner), half4(s.mid), t / 0.48h)
                            : half4(half3(s.mid.rgb), half(s.mid.a) * half(easeOut(float(t - 0.48h) / 0.52)));
        outc = half4(c.rgb * gain * c.a, c.a);
    }
    return haloUseScene ? float4(outc) * sceneCut(in.position.xy, scene) : float4(outc);
}

// Lightweight gradient polygon shader (Kind 9: rays, cones, washed polygons; no sprite textures, no lights).
fragment half4 haloCompRampFragment(ShapeVarying in [[stage_in]],
                                    const device Shape *shapes [[buffer(0)]],
                                    const device float2 *points [[buffer(1)]],
                                    constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[in.shape];
    float2 p = haloUseScene ? (in.position.xy - scene.place.yz) / scene.place.x : in.position.xy;
    uint first = uint(s.pad.x);
    uint count = uint(s.pad.y);
    float d;
    if (count == 3u) {
        float2 v0 = points[first], v1 = points[first + 1u], v2 = points[first + 2u];
        float2 e0 = v2 - v0, w0 = p - v0;
        float2 e1 = v0 - v1, w1 = p - v1;
        float2 e2 = v1 - v2, w2 = p - v2;
        float2 q0 = w0 - e0 * clamp(dot(w0, e0) / max(dot(e0, e0), 1e-12), 0.0, 1.0);
        float2 q1 = w1 - e1 * clamp(dot(w1, e1) / max(dot(e1, e1), 1e-12), 0.0, 1.0);
        float2 q2 = w2 - e2 * clamp(dot(w2, e2) / max(dot(e2, e2), 1e-12), 0.0, 1.0);
        float nearest = min(dot(q0, q0), min(dot(q1, q1), dot(q2, q2)));
        float sgn = 1.0;
        bool c1, c2, c3;
        c1 = p.y >= v0.y; c2 = p.y < v2.y; c3 = e0.x * w0.y > e0.y * w0.x;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sgn = -sgn; }
        c1 = p.y >= v1.y; c2 = p.y < v0.y; c3 = e1.x * w1.y > e1.y * w1.x;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sgn = -sgn; }
        c1 = p.y >= v2.y; c2 = p.y < v1.y; c3 = e2.x * w2.y > e2.y * w2.x;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sgn = -sgn; }
        d = sgn * sqrt(nearest);
    } else if (count > 0u) {
        float2 v0 = points[first];
        float nearest = dot(p - v0, p - v0), sgn = 1.0;
        for (uint i = 0u, j = count - 1u; i < count; j = i, i++) {
            float2 a = points[first + i], b = points[first + j];
            float2 e = b - a, w = p - a;
            float2 q = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
            nearest = min(nearest, dot(q, q));
            bool c1 = p.y >= a.y, c2 = p.y < b.y, c3 = e.x * w.y > e.y * w.x;
            if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { sgn = -sgn; }
        }
        d = sgn * sqrt(nearest);
    } else {
        d = segmentDist(p, s.from, s.to);
    }
    half cov = half(edgeCover(-d, s.extra.y));
    if (cov <= 0.0h) { return half4(0.0h); }
    float2 ra = points[first + count], rb = points[first + count + 1u];
    bool radial = points[first + count + 2u].x > 0.5;
    float2 ab = rb - ra;
    half t = half(clamp(radial ? length(p - ra) / max(length(ab), 1e-4)
                               : dot(p - ra, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0));
    half s1 = half(s.mid.x), a1 = half(s.mid.y), s2 = half(s.mid.z), a2 = half(s.mid.w);
    half a = t < s1 ? mix(half(s.inner.a), a1, t / max(s1, 1e-4h))
           : t < s2 ? mix(a1, a2, (t - s1) / max(s2 - s1, 1e-4h))
           : mix(a2, 0.0h, (t - s2) / max(1.0h - s2, 1e-4h));
    a *= cov;
    half4 outc = half4(half3(s.inner.rgb) * half(max(s.extra.x, 0.0)) * a, a);
    return haloUseScene ? outc * half(sceneCut(in.position.xy, scene)) : outc;
}

// MARK: Native Emoji Textured Quads with Dynamic Rim & Bounce Lighting
vertex SpriteVarying haloCompSpriteVertex(uint vid [[vertex_id]], constant SpriteUniforms &u [[buffer(0)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    float m = u.look0.z + u.smear1.w;
    float2 quad = float2(vid & 1 ? 1.0 : 0.0, vid & 2 ? 1.0 : 0.0) * (1.0 + 2.0 * m) - m;
    // Shear about the glyph's middle, in its own box, before scale and turn.
    float2 box = (quad - u.anchor) * u.size;
    float2 mid = (float2(0.5) - u.anchor) * u.size;
    float2 d = box - mid;
    box = mid + float2(d.x + u.look0.x * d.y, d.y + u.look0.y * d.x);
    float2 local = box * u.scale;
    float cr = cos(u.rotation), sr = sin(u.rotation);
    float2 rotated = float2(local.x * cr - local.y * sr, local.x * sr + local.y * cr);
    float2 pixel = u.center + rotated;
    SpriteVarying out;
    out.position = float4((haloUseScene ? (pixel * scene.place.x + scene.place.yz) : pixel) / u.viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    out.uv = mix(u.uvRect.xy, u.uvRect.zw, quad);
    out.pixel = pixel;
    return out;
}

// GlyphArtwork.swift: where the character's square lies in the artwork's texture.
constant float GLYPH_SIDE = 256.0;
constant float GLYPH_BOX = 160.0 / 0.78;
constant float GLYPH_REACH = 1.1;  // artwork pixels on each side of an edge that belong to it
constant float GLYPH_SPREAD = 0.65; // variance of an edge as the cubic below sees it, in artwork pixels squared
constant float GLYPH_SHADING = 0.66; // share of a colour change within one artwork pixel of its middle: soft shading has less
constant float GLYPH_EDGE = 0.82;    // and an edge has more
constant float GLYPH_ALONG = 1.0;    // artwork pixels between the reads along an edge
constant float GLYPH_FAINT = 0.10;   // change of colour to an artwork pixel: below this it is left as it is
constant float GLYPH_STRONG = 0.30;  // and from this on it is rebuilt in full
constant float GLYPH_FINER = 1.0;     // levels

// The enlarged picture has nothing finer than its edges, so it is read a level finer than its size on screen asks for: the level
// that size asks for would soften each edge by about half a pixel. An emoji drawn smaller than its artwork does have finer
// detail, which would shimmer. `dx`, `dy`: how far `uv` moves from one screen pixel to the next.
static half4 drawnGlyph(texture2d<half> tex, float2 uv, float2 dx, float2 dy) {
    constexpr sampler sized(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float artwork = max(length(dx), length(dy)) * GLYPH_BOX;
    return tex.sample(sized, uv, bias(mix(-GLYPH_FINER, -0.5, smoothstep(1.0, 2.0, artwork))));
}

// Where in the picture a pixel of the bent glyph comes from (CharacterFlex in EmojiFlex.swift): off the arch its middle line follows,
// from the foot up, then out of the puffed rows.
constant float FLEX_FOOT = 0.89;
constant float FLEX_PUFF = 0.35;
static float2 unflexed(float2 uv, float curl, float bulge) {
    if (abs(curl) > 0.002) {
        float radius = 1.0 / abs(curl), side = sign(curl);
        float2 from = float2(radius - (uv.x - 0.5) * side, FLEX_FOOT - uv.y);
        uv = float2(0.5 + side * (radius - length(from)), FLEX_FOOT - radius * atan2(from.y, from.x));
    }
    float row = cos(3.14159265 * clamp(uv.y - 0.5, -0.5, 0.5));
    uv.x = 0.5 + (uv.x - 0.5) / (1.0 + FLEX_PUFF * bulge * row);
    return uv;
}

// The way of the picture under a pixel while the shutter is open, in units of the picture.
static float2 smearAt(float2 uv, constant SpriteUniforms &u) { return u.smear0.xy + u.smear0.zw * uv.x + u.smear1.xy * uv.y; }

// A glyph seen all along its way (CharacterShutter.swift): the mean of reads about three pixels apart, each from a copy about as soft
// as they are far apart, so between them they leave no gap and no copy of the outline shows.
static half4 smearedGlyph(texture2d<half> tex, float2 uv, float2 way, float pixels, float2 dx, float2 dy) {
    constexpr sampler sized(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float width = float(tex.get_width()), wide = max(length(dx), length(dy));
    int reads = int(clamp(ceil(pixels / 3.0), 4.0, 24.0));
    float usual = log2(max(wide * width, 1e-6)) - GLYPH_FINER, apart = log2(max(length(way) / float(reads) * width, 1e-6));
    level at = level(max(max(usual, apart), 0.0));
    half4 sum = half4(0.0h);
    for (int i = 0; i < reads; i++) { sum += tex.sample(sized, uv + way * ((float(i) + 0.5) / float(reads) - 0.5), at); }
    return sum / half(reads);
}

fragment float4 haloCompSpriteFragment(SpriteVarying in [[stage_in]],
                                       constant SpriteUniforms &u [[buffer(0)]],
                                       constant LightUniforms &lights [[buffer(1)]],
                                       texture2d<half> spriteTex [[texture(0)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    constexpr sampler blurred(filter::linear, mip_filter::linear, address::clamp_to_zero);
    float2 uv = in.uv, dx = dfdx(in.uv), dy = dfdy(in.uv);
    half4 tex;
    half4 aura = half4(0.0h);
    bool fast = u.smear1.z > 0.0;
    float2 way = fast ? smearAt(in.uv, u) : float2(0.0);
    bool looked = any(u.look1 != float4(0.0)) || any(u.look2 != float4(0.0));
    if (looked) {
        float tintK = u.look1.x, glow = u.look1.y, blur = u.look1.z, wave = u.look1.w, melt = u.look2.x;
        if (u.look2.y != 0.0 || u.look2.z != 0.0) { uv = unflexed(uv, u.look2.y, u.look2.z); }
        // Wave: rows slide sideways. Melt: below 35 % each column stretches down by its own amount.
        uv.x -= wave * 0.07 * sin(uv.y * 14.0 + u.look0.w * 9.0);
        if (melt > 0.0) {
            float sag = melt * 0.08, top = 0.35;
            uv.y -= sag;
            float col = floor(saturate(uv.x) * 18.0);
            float h = fract(sin(col * 12.9898) * 43758.5453);
            if (uv.y > top) { uv.y = top + (uv.y - top) / (1.0 + melt * (0.35 + 0.9 * h)); }
        }
        if (blur > 0.0) {
            // Read from a copy about as soft as the reads are far apart: of the crisp picture, each read shows as an outline.
            float r = blur * 0.06;
            level soft = level(max(log2(0.55 * r * float(spriteTex.get_width())), 0.0));
            tex = half4(0.0h);
            for (int i = 0; i < 16; i++) {
                float a = float(i) * 2.399963;
                float2 at = float2(cos(a), sin(a)) * r * 1.25 * sqrt((float(i) + 0.5) / 16.0);
                tex += spriteTex.sample(blurred, uv + at + way * ((float(i * 7 % 16) + 0.5) / 16.0 - 0.5), soft) / 16.0h;
            }
        } else if (!fast && (any(uv < -0.02) || any(uv > 1.02))) {
            tex = half4(0.0h);
        } else {
            tex = fast ? smearedGlyph(spriteTex, uv, way, u.smear1.z, dx, dy) : drawnGlyph(spriteTex, uv, dx, dy);
        }
        // The aura's samples are taken only where they can show: not under an opaque glyph, nor beyond their reach.
        float reach = 0.06 + glow * 0.16;
        float2 far = reach + 0.5 * abs(way);
        bool near = all(uv > -far) && all(uv < 1.0 + far);
        if (glow > 0.0 && near && tex.a < 0.995h && u.glowColor.a > 0.002) {
            // Taps on a sunflower, each reading a small copy of the glyph already blurred to about their spacing, so between
            // them they leave no gap and no copy of the outline shows.
            float r = 0.05 + glow * 0.17;
            half acc = 0.0h, wsum = 0.0h;
            float lod = clamp(log2(r * 0.42 * float(spriteTex.get_width())), 0.0, 8.0);
            for (int i = 0; i < 20; i++) {
                float at = (float(i) + 0.5) / 20.0, a = float(i) * 2.399963;
                half w = half(exp(-1.4 * at));
                // Along the way of a fast glyph too, in an order that is not the sunflower's.
                float2 along = way * ((float(i * 7 % 20) + 0.5) / 20.0 - 0.5);
                acc += spriteTex.sample(blurred, uv + along + float2(cos(a), sin(a)) * r * sqrt(at), level(lod)).a * w;
                wsum += w;
            }
            half near01 = acc / wsum;
            half aa = (1.0h - half(exp(float(-1.6h * near01 * near01 - 1.9h * near01)))) * min(1.0h, half(glow * 1.3)) * half(u.glowColor.a);
            aura = half4(half3(u.glowColor.rgb) * aa, aa);
        }
        if (tintK > 0.0 && tex.a > 0.002h) {
            half lum = dot(tex.rgb, half3(0.299h, 0.587h, 0.114h));
            tex.rgb = mix(tex.rgb, half3(u.tintColor.rgb) * lum * 1.25h, half(tintK));
        }
    } else if (!fast && (any(uv < -0.02) || any(uv > 1.02))) {
        tex = half4(0.0h);
    } else {
        tex = fast ? smearedGlyph(spriteTex, uv, way, u.smear1.z, dx, dy) : drawnGlyph(spriteTex, uv, dx, dy);
    }
    if (tex.a < 0.002h && aura.a < 0.002h) { return float4(0.0); }
    half3 rgb = tex.rgb * half3(u.tint.rgb);
    if (lights.count > 0u && tex.a > 0.002h) {
        // Estimate soft 2D surface normal from glyph alpha gradient for directional rim & bounce lighting.
        // Read from a copy whose pixels are half a step wide: on the crisp edge itself the four reads jump, and the rim beads.
        // A fast glyph's outline is read at four moments, each soft enough to reach the next.
        float step = max(0.015, length(way) / 6.0);
        level soft = level(log2(0.5 * step * float(spriteTex.get_width())));
        half ax = 0.0h, ay = 0.0h;
        int moments = fast ? 4 : 1;
        for (int i = 0; i < moments; i++) {
            float2 at = uv + way * ((float(i) + 0.5) / float(moments) - 0.5);
            ax += spriteTex.sample(blurred, at + float2(step, 0.0), soft).a - spriteTex.sample(blurred, at - float2(step, 0.0), soft).a;
            ay += spriteTex.sample(blurred, at + float2(0.0, step), soft).a - spriteTex.sample(blurred, at - float2(0.0, step), soft).a;
        }
        ax /= half(moments);
        ay /= half(moments);
        half3 n = normalize(half3(-ax * 2.5h, -ay * 2.5h, 0.65h));
        half edge = saturate(length(half2(ax, ay)) * 2.2h);
        rgb += evalEmojiLights(in.pixel, n, edge, lights) * tex.a;
    }
    // The aura sits behind the glyph (premultiplied "over").
    half4 glyph = half4(rgb, tex.a);
    half4 outc = glyph + aura * (1.0h - tex.a);
    return haloUseScene ? float4(outc * half(u.opacity)) * sceneCut(in.position.xy, scene) : float4(outc * half(u.opacity));
}

// MARK: Emoji Artwork, Enlarged Once
// The emoji's artwork is 160 pixels and is mostly drawn larger. Its edges are rebuilt in a larger picture, once, when the emoji
// is first needed; every frame then reads that picture.
static float4 glyphTexel(texture2d<float> tex, int2 at) {
    return any(at < 0) || any(at >= int(GLYPH_SIDE)) ? float4(0.0) : tex.read(uint2(at));
}

// Catmull-Rom, kept within the four nearest pixels so that no edge rings. `at`: in artwork pixels.
static float4 glyphCubic(texture2d<float> tex, float2 at) {
    float2 s = at - 0.5, f = fract(s);
    int2 i = int2(floor(s));
    float2 w[4] = { ((-0.5 * f + 1.0) * f - 0.5) * f, (1.5 * f - 2.5) * f * f + 1.0, ((-1.5 * f + 2.0) * f + 0.5) * f, (0.5 * f - 0.5) * f * f };
    float4 sum = float4(0.0), low = float4(1.0), high = float4(0.0);
    for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
            float4 c = glyphTexel(tex, i + int2(x, y) - 1);
            sum += c * w[x].x * w[y].y;
            if ((x == 1 || x == 2) && (y == 1 || y == 2)) { low = min(low, c); high = max(high, c); }
        }
    }
    return clamp(sum, low, high);
}

// The glyph at `at`, in artwork pixels, enlarged. A cubic B-spline gives the colour's slope and curve here; across an edge
// their ratio says how far away its middle is. The colour is then read as far from the middle as it would be if the edge were
// one pixel of the new picture wide. Only colours of the artwork itself are read, so there are no halos, and soft shading is left alone.
// `step`: how far `at` moves from one pixel of the new picture to the next.
static float4 rebuiltGlyph(texture2d<float> tex, float2 at, float step) {
    float2 s = at - 0.5, f = fract(s), u = 1.0 - f;
    int2 i = int2(floor(s));
    float2 value[4] = { u * u * u / 6.0, (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0, (3.0 * u * u * u - 6.0 * u * u + 4.0) / 6.0, f * f * f / 6.0 };
    float2 slope[4] = { -0.5 * u * u, 1.5 * f * f - 2.0 * f, 2.0 * u - 1.5 * u * u, 0.5 * f * f };
    float2 curve[4] = { u, 3.0 * f - 2.0, 1.0 - 3.0 * f, f };
    float4 gx = 0.0, gy = 0.0, xx = 0.0, xy = 0.0, yy = 0.0;
    for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
            float4 c = glyphTexel(tex, i + int2(x, y) - 1);
            gx += c * slope[x].x * value[y].y;
            gy += c * value[x].x * slope[y].y;
            xx += c * curve[x].x * value[y].y;
            xy += c * slope[x].x * slope[y].y;
            yy += c * value[x].x * curve[y].y;
        }
    }
    // The direction in which the four channels together change most.
    float a = dot(gx, gx), b = dot(gx, gy), d = dot(gy, gy);
    float most = 0.5 * (a + d + sqrt((a - d) * (a - d) + 4.0 * b * b));
    if (most < 1e-6) { return glyphCubic(tex, at); }
    float2 n = a > d ? float2(most - d, b) : float2(b, most - a);
    n /= max(length(n), 1e-9);
    float4 g = gx * n.x + gy * n.y, h = xx * n.x * n.x + 2.0 * xy * n.x * n.y + yy * n.y * n.y;
    float away = -GLYPH_SPREAD * dot(g, h) / max(dot(g, g), 1e-9);
    if (abs(away) >= GLYPH_REACH) { return glyphCubic(tex, at); }
    float wanted = GLYPH_REACH * clamp(away / (0.5 * step), -1.0, 1.0);
    // Soft shading has a middle too, but it is no edge: one artwork pixel to each side sees half the change that two see,
    // where an edge is nearly over.
    constexpr sampler linear(filter::linear, address::clamp_to_zero);
    float2 middle = (at - n * away) / GLYPH_SIDE, one = n / GLYPH_SIDE;
    float near = length(tex.sample(linear, middle + one) - tex.sample(linear, middle - one));
    float far = length(tex.sample(linear, middle + 2.0 * one) - tex.sample(linear, middle - 2.0 * one));
    float sure = smoothstep(GLYPH_FAINT, GLYPH_STRONG, sqrt(most)) * smoothstep(GLYPH_SHADING, GLYPH_EDGE, near / max(far, 1e-4));
    float2 to = at + n * (wanted - away) * sure;
    // The distance is a little off from one artwork pixel to the next, which beads a thin line that follows the edge. The mean
    // of a few reads along the edge does not.
    float2 along = float2(-n.y, n.x) * GLYPH_ALONG * sure;
    return 0.25 * (glyphCubic(tex, to - along) + 2.0 * glyphCubic(tex, to) + glyphCubic(tex, to + along));
}

fragment float4 haloCompGlyphFragment(FullVarying in [[stage_in]], texture2d<float> artwork [[texture(0)]]) {
    float2 at = (in.uv - 0.5) * GLYPH_BOX + 0.5 * GLYPH_SIDE;
    return rebuiltGlyph(artwork, at, dfdx(in.uv.x) * GLYPH_BOX);
}

// MARK: Fullscreen Triangle-Strip Quad
vertex FullVarying haloCompFullscreenVertex(uint vid [[vertex_id]]) {
    float2 uv = float2(vid & 1 ? 1.0 : 0.0, vid & 2 ? 1.0 : 0.0);
    FullVarying out;
    out.position = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    out.uv = uv;
    return out;
}

// MARK: Generator Passes (0 fog, 1 ring, 2 sky)
fragment float4 haloCompGenerateFragment(FullVarying in [[stage_in]],
                                         constant PassUniforms &u [[buffer(0)]],
                                         texture2d<half> noiseTex [[texture(0)]]) {
    float2 pos = in.uv * u.viewport;
    if (u.kind < 0.5) {
        float cell = max(u.width, 1.0);
        float n = float(haloTexFbm(float3(pos / cell, u.time * 0.25), u.seed, noiseTex)) * 0.5 + 0.5;
        n += 0.35 * float(haloTexFbm(float3(pos / (cell * 0.45) + 31.0, u.time * 0.4), u.seed, noiseTex));
        float edge = u.radius > 0.0 ? smoothstep(u.radius, u.radius * 0.35, length(pos - u.center)) : 1.0;
        float alpha = saturate((n - 0.35) * 1.6) * u.strength * edge * u.colorA.a;
        return float4(u.colorA.rgb * alpha, alpha);
    } else if (u.kind < 1.5) {
        float d = abs(length(pos - u.center) - u.radius) - u.width * 0.5;
        float core = 1.0 - smoothstep(-1.0, 1.0, d);
        float glow = exp(-max(d, 0.0) / max(u.width * 1.5, 1.0)) * 0.6;
        float angle = atan2(pos.y - u.center.y, pos.x - u.center.x);
        float flicker = 0.75 + 0.25 * float(haloTexNoise3D(float3(angle * 3.0, u.time * 3.0, 0.0), u.seed, noiseTex));
        float alpha = saturate((core + glow) * u.strength * flicker) * u.colorA.a;
        float3 rgb = mix(u.colorA.rgb, float3(1.0), core * 0.6) * (1.0 + core * 1.4);
        return float4(rgb * alpha, alpha);
    } else {
        float y = saturate(in.uv.y);
        float4 c = mix(u.colorA, u.colorB, y);
        float alpha = c.a * u.strength;
        return float4(c.rgb * alpha, alpha);
    }
}

// MARK: Batched Distortion Passes (0 swirl, 1 lens, 2 shockwave, 3 ripple, 4 shimmer)
fragment half4 haloCompDistortFragment(FullVarying in [[stage_in]],
                                       constant DistortBatchUniforms &batch [[buffer(0)]],
                                       texture2d<half> src [[texture(0)]],
                                       texture2d<half> noiseTex [[texture(1)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    uint n = min(batch.count, 8u);
    float2 viewport = batch.passes[0].viewport;
    float2 samplePos = in.uv * viewport;
    for (uint i = 0u; i < n; i++) {
        PassUniforms u = batch.passes[i];
        float2 d = samplePos - u.center;
        float dist = length(d);
        float2 dir = dist > 1e-3 ? d / dist : float2(0.0);
        if (u.kind < 0.5) {
            if (dist < u.radius && u.radius > 0.0) {
                float k = 1.0 - dist / u.radius;
                float a = u.strength * 3.14159265 * k * k;
                float c = cos(a), s = sin(a);
                samplePos = u.center + float2(d.x * c - d.y * s, d.x * s + d.y * c);
            }
        } else if (u.kind < 1.5) {
            float einstein = u.radius * sqrt(max(u.strength, 0.0));
            float source = dist - einstein * einstein / max(dist, 1.0);
            samplePos = u.center + dir * source;
        } else if (u.kind < 2.5) {
            float x = (dist - u.radius) / max(u.width, 1.0);
            float push = exp(-x * x) * x;
            samplePos = samplePos - dir * push * u.strength * u.width;
        } else if (u.kind < 3.5) {
            float phase = (dist - u.time * u.width * 2.0) / max(u.width, 1.0) * 6.2831853;
            float amp = u.strength * u.scale * exp(-dist / max(u.radius, 1.0));
            samplePos = samplePos + dir * sin(phase) * amp;
        } else {
            float mask = u.radius > 0.0 ? smoothstep(u.radius, u.radius * 0.5, dist) : 1.0;
            float2 q = samplePos / max(u.width, 1.0);
            float2 nv = float2(float(haloTexFbm(float3(q, u.time * 2.0), u.seed, noiseTex)),
                               float(haloTexFbm(float3(q + 17.0, u.time * 2.0), u.seed, noiseTex)));
            samplePos = samplePos + nv * u.strength * u.scale * mask;
        }
    }
    return src.sample(linear, samplePos / viewport);
}

// MARK: Color Passes (0 tint, 1 dissolve, 2 grade)
fragment half4 haloCompColorFragment(FullVarying in [[stage_in]],
                                     constant PassUniforms &u [[buffer(0)]],
                                     texture2d<half> src [[texture(0)]],
                                     texture2d<half> noiseTex [[texture(1)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    half4 col = src.sample(linear, in.uv);
    if (u.kind < 0.5) {
        half3 rgb = mix(col.rgb, half3(u.colorA.rgb) * col.a, half(saturate(u.strength)));
        return half4(rgb, col.a);
    }
    if (u.kind > 1.5) {
        half3 w = half3(0.2126h, 0.7152h, 0.0722h);
        half luma = dot(col.rgb, w);
        half3 graded = half3(u.colorA.rgb) * (luma / max(dot(half3(u.colorA.rgb), w), 1e-3h));
        half3 rgb = mix(col.rgb, min(graded, half3(max(col.a, luma))), half(saturate(u.strength)));
        return half4(rgb, col.a);
    }
    float2 pos = in.uv * u.viewport;
    half n = haloTexFbm(float3(pos / max(u.width, 1.0), 0.0), u.seed, noiseTex) * 0.5h + 0.5h;
    half edge = n - half(u.strength);
    if (edge < 0.0h) { return half4(0.0h); }
    half rim = 1.0h - smoothstep(0.0h, 0.06h, edge);
    return half4(col.rgb + half3(u.colorA.rgb) * rim * 1.8h * col.a, col.a);
}

// MARK: HDR Bloom: extract, then down and up a chain of halved sizes
fragment half4 haloCompBloomExtract(FullVarying in [[stage_in]],
                                    constant PostUniforms &u [[buffer(0)]],
                                    texture2d<half> src [[texture(0)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    half4 c = src.sample(linear, in.uv);
    half peak = max(c.r, max(c.g, c.b));
    half thr = half(u.threshold);
    half knee = 0.25h;
    half soft = clamp(peak - thr + knee, 0.0h, 2.0h * knee);
    soft = (soft * soft) / max(4.0h * knee, 1e-4h);
    half contrib = max(soft, peak - thr) / max(peak, 1e-4h);
    return half4(c.rgb * max(contrib, 0.0h), 0.0h);
}

// One step down the bloom chain, to half the size: 13 taps in five overlapping boxes, so a small bright point does not flicker
// as it moves between pixels.
fragment half4 haloCompBloomDown(FullVarying in [[stage_in]],
                                 constant PostUniforms &u [[buffer(0)]],
                                 texture2d<half> src [[texture(0)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    float2 o = u.texelSize;
    half4 sum = src.sample(linear, in.uv) * 0.125h;
    for (int i = 0; i < 4; i++) {
        float2 c = float2(i & 1 ? 1.0 : -1.0, i & 2 ? 1.0 : -1.0);
        sum += src.sample(linear, in.uv + c * o) * 0.125h;
        sum += src.sample(linear, in.uv + c * o * 2.0) * 0.03125h;
        sum += src.sample(linear, in.uv + (i & 1 ? float2(c.y, 0.0) : float2(0.0, c.y)) * o * 2.0) * 0.0625h;
    }
    return sum;
}

// One step back up, over the next larger level: a 3 x 3 tent `offset` texels wide. `bloomStrength` is this level's share.
fragment half4 haloCompBloomUp(FullVarying in [[stage_in]],
                               constant PostUniforms &u [[buffer(0)]],
                               texture2d<half> src [[texture(0)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    float2 o = u.texelSize * u.offset;
    half4 sum = src.sample(linear, in.uv) * 4.0h;
    for (int i = 0; i < 4; i++) {
        float2 c = float2(i & 1 ? 1.0 : -1.0, i & 2 ? 1.0 : -1.0);
        sum += src.sample(linear, in.uv + c * o);
        sum += src.sample(linear, in.uv + (i & 1 ? float2(c.y, 0.0) : float2(0.0, c.y)) * o) * 2.0h;
    }
    return sum * (half(u.bloomStrength) / 16.0h);
}

// MARK: Final Composite + Highlights That Keep Their Colour
constant float KNEE = 0.85;  // up to here a colour is shown as it is, so emoji and UI colours stay faithful
constant float KEEP = 0.6;   // how much of its colour bright light keeps: 0 burns to white, 1 looks flat

// Light brighter than the screen, brought under white. Each channel rolls off on its own, which is what makes fire look hot, but the
// weakest is held back in proportion to the strongest, so a bright core stays golden or icy instead of turning white.
// The hotter the light, the less it is held back. Grey stays grey, and more light never makes a channel darker.
static float3 rolledHighlights(float3 light) {
    float3 x = clamp(light, 0.0, 4096.0);
    float top = max(x.r, max(x.g, x.b)), low = min(x.r, min(x.g, x.b));
    if (top <= KNEE) { return x; }
    float room = 1.0 - KNEE, heat = top - KNEE;
    float3 over = max(x - KNEE, 0.0);
    float3 rolled = min(x, KNEE) + room * over / (over + room);
    float3 kept = (KNEE + room * heat / (heat + room)) * pow(x / top, 1.0 / (1.0 + log(1.0 + heat * heat / (heat + 0.3))));
    float3 weak = 1.0 - (x - low) / max(top - low, 1e-4);
    return mix(rolled, kept, KEEP * weak * weak);
}

// Under half a step of 8-bit colour, in a fixed pattern over the screen: a slow gradient turns into fine grain instead of bands.
// A colour that is already an exact step does not change.
static float ditherStep(float2 pixel) {
    return (fract(52.9829189 * fract(dot(floor(pixel), float2(0.06711056, 0.00583715)))) - 0.5) * 0.998 / 255.0;
}

fragment float4 haloCompToneMapFragment(FullVarying in [[stage_in]],
                                        constant PostUniforms &u [[buffer(0)]],
                                        texture2d<half> sceneTex [[texture(0)]],
                                        texture2d<half> bloomTex [[texture(1)]]) {
    // Past the stage's edge a shaken or pulled-back camera sees the stage mirrored: washes run on instead of ending in a border.
    constexpr sampler linear(filter::linear, address::mirrored_repeat);
    // Apply deterministic 2D camera rig (zoom, pan, roll) around stage center.
    float2 centered = in.uv - 0.5;
    float cr = cos(-u.camRoll), sr = sin(-u.camRoll);
    // Roll in pixels, not in UV, so a tall stage turns instead of shearing.
    float2 px = centered / u.texelSize;
    float2 camUV = float2(px.x * cr - px.y * sr, px.x * sr + px.y * cr) * u.texelSize / max(u.camZoom, 0.25) + 0.5 + u.camPan;
    float4 scene = float4(sceneTex.sample(linear, camUV));
    float3 bloom = u.bloomStrength > 0.001 ? float3(bloomTex.sample(linear, camUV).rgb) * u.bloomStrength : float3(0.0);
    float3 mapped = rolledHighlights(scene.rgb * u.exposure + bloom);
    if (u.chromaAberration > 0.0005) {
        // Fringes come after the roll-off, so a white bolt is white with coloured edges.
        float2 dir = (camUV - 0.5) * u.chromaAberration * 0.025;
        mapped.r = rolledHighlights(float3(sceneTex.sample(linear, camUV + dir).rgb) * u.exposure + bloom).r;
        mapped.b = rolledHighlights(float3(sceneTex.sample(linear, camUV - dir).rgb) * u.exposure + bloom).b;
    }
    float bloomAlpha = saturate(max(bloom.r, max(bloom.g, bloom.b)) * 0.65);
    float alpha = saturate(max(scene.a, bloomAlpha));
    return saturate(float4(mapped, alpha) + ditherStep(in.position.xy));
}

// MARK: - Blades


vertex ShapeVarying haloCompBladeVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        const device Shape *shapes [[buffer(0)]],
                                        constant float2 &viewport [[buffer(1)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[iid];
    float2 along = s.to - s.from;
    float len = max(length(along), 1e-3);
    along /= len;
    float2 across = float2(-along.y, along.x);
    // Room for the soft shadow under the blade, and for a panel's round outer edge.
    float room = 2.0 + 3.0 * s.extra.w + s.mid.a;
    float lo = min(s.pad.x, 0.0) - s.radius - room, hi = max(s.pad.x, 0.0) + s.radius + room;
    float2 corner = s.from + along * (vid & 1 ? len + room : -room) + across * (vid & 2 ? hi : lo);
    ShapeVarying out;
    out.position = float4((haloUseScene ? (corner * scene.place.x + scene.place.yz) : corner) / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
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
                                      constant LightUniforms &lights [[buffer(2)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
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
    float blur = s.mid.a;
    float pixel = max(fwidth(d), 1e-3);
    float cover = blur > 0.001 ? edgeCover(-d, max(pixel, 1.0) + blur * 2.0) : saturate(0.5 - d / pixel);
    // The shadow keeps blades of one colour apart.
    float shade = s.extra.z > 0.5 ? 0.0 : 0.32 * exp(-max(d, 0.0) / (1.3 * unit + blur)) * smoothstep(3.0 * unit + 1.0 + blur * 2.0, 0.0, d);
    if (cover <= 0.0 && shade < 0.004) { return haloUseScene ? (float4(0.0)) * sceneCut(in.position.xy, scene) : (float4(0.0)); }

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
    if (blur > 0.001) {
        mark = mix(mark, 1.0, saturate(blur / max(hw, 1.0)));
        glint *= 1.0 / (1.0 + blur / max(unit * 2.0, 1.0));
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
    if (lights.count > 0u) { rgb += col * float3(evalDynamicLights(in.pixel, half3(normal), 0.6h, lights)) * 0.85; }
    float body = cover * (form > 3.5 ? 0.92 : 1.0) * s.inner.a;
    float under = shade * s.inner.a * (1.0 - body);
    return haloUseScene ? (float4(rgb * body * max(s.extra.x, 0.0), body + under)) * sceneCut(in.position.xy, scene) : (float4(rgb * body * max(s.extra.x, 0.0), body + under));
}

// MARK: - Chains


vertex ShapeVarying haloCompChainVertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        const device Shape *shapes [[buffer(0)]],
                                        constant float2 &viewport [[buffer(1)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
    Shape s = shapes[iid];
    bool far = (vid & 1) != 0;
    float2 d = s.to - s.from;
    float len = length(d);
    d = len > 1e-4 ? d / len : float2(0.0, 1.0);
    float way = far ? s.pad.y : s.pad.x;
    float2 along = float2(cos(way), sin(way)), across = float2(-along.y, along.x);
    // Neighbouring tiles meet on one edge, so nothing is drawn twice and nothing is left open.
    float blur = s.radius;
    float reach = ((far ? s.extra.w : s.extra.z) + 1.5 + blur) / max(0.5, dot(across, float2(-d.y, d.x)));
    float ends = fract(s.kind);
    bool cap = far ? ends > 0.4 : (ends > 0.2 && ends < 0.3) || ends > 0.7;
    float2 corner = (far ? s.to : s.from) + across * (vid & 2 ? reach : -reach);
    if (cap) { corner += along * ((far ? s.extra.w : -s.extra.z) + (far ? 1.5 : -1.5) + (far ? blur : -blur)); }
    ShapeVarying out;
    out.position = float4((haloUseScene ? (corner * scene.place.x + scene.place.yz) : corner) / viewport * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    out.pixel = corner;
    out.shape = iid;
    return out;
}

fragment float4 haloCompChainFragment(ShapeVarying in [[stage_in]],
                                      const device Shape *shapes [[buffer(0)]],
                                      constant LightUniforms &lights [[buffer(2)]],
                                          constant SceneUniforms &scene [[buffer(5), function_constant(haloUseScene)]]) {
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
    float blur = s.radius;
    if (blur > 0.001) {
        mark = mix(mark, 1.0, saturate(blur / max(hw, 1.0)));
        glint *= 1.0 / (1.0 + blur / max(hw, 1.0));
    }
    float cover = blur > 0.001 ? edgeCover(-d, max(fwidth(d), 1.0) + blur * 2.0) : saturate(0.5 - d / max(fwidth(d), 1e-3));
    float key = max(dot(normal, normalize(float3(-0.45, -0.65, 0.75))), 0.0);
    float3 rgb = col * (0.62 + 0.52 * key) * mark + mix(col, float3(1.0), 0.7) * glint;
    if (lights.count > 0u) { rgb += col * float3(evalDynamicLights(in.pixel, half3(normal), 0.6h, lights)) * 0.85; }
    float a = cover * s.inner.a;
    return haloUseScene ? (float4(rgb * max(s.extra.x, 0.0) * a, a)) * sceneCut(in.position.xy, scene) : (float4(rgb * max(s.extra.x, 0.0) * a, a));
}

// MARK: - Liquids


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
    float blur = u.edge.a;
    float4 under = bends ? behind.read(uint2(p)) : float4(0.0);
    if (nearest > k * 2.0 + 2.0 + blur) { return under; }
    float weight = exp((nearest - pool) / k), sum = weight;
    float2 slope = poolSlope * weight;
    for (uint i = 0u; i < near; i++) {
        float w = exp((nearest - parts[i].x) / k);
        sum += w;
        slope += parts[i].yz * w;
    }
    float d = nearest - k * log(sum);
    slope /= sum;
    float cover = (blur > 0.001 ? edgeCover(-d, 1.0 + blur * 2.0) : saturate(0.5 - d)) * left;
    if (cover < 0.002) { return under; }

    // It bulges toward the viewer near its edge, and lies flat inside.
    float inside = max(0.0, -d), rim = 15.0 * px;
    float bulge = saturate(1.0 - inside / rim);
    float3 n = normalize(float3(slope * bulge * bulge * 1.5, 1.0));
    // Slow light moving in the body.
    float t = u.look.w;
    float2 g = p / px * 0.030;
    float sway = sin(g.x * 1.3 + sin(g.y * 1.7 + t * 0.9) * 1.3 + t * 0.6) * sin(g.y * 1.1 - sin(g.x * 1.5 - t * 0.7) * 1.2);
    float softDetail = 1.0 / (1.0 + blur / max(4.0 * px, 1.0));
    float caustic = pow(saturate(1.0 - abs(sway)), 7.0) * softDetail;

    float deep = 1.0 - exp(-inside / (70.0 * px));
    float3 body = mix(mix(u.body.rgb, u.edge.rgb, 0.42), u.body.rgb * 0.72, deep);
    body += u.edge.rgb * caustic * 0.20 * (1.0 - deep) * saturate(inside / rim);
    float facing = saturate(dot(n, normalize(float3(-0.35, -0.6, 0.72))));
    body *= 0.72 + 0.42 * facing;
    float3 lit = float3(0.0);
    for (uint i = 0u; i < min(lights.count, 8u); i++) { lit += float3(evalPointLight(lights.lights[i], p, half3(n), 0.5h)); }
    body += lit * (0.25 + 0.5 * u.body.rgb);

    // A bright line just inside the edge, and the light of a window on what faces it.
    float line = smoothstep(0.0, 1.2 * px, inside) * (1.0 - smoothstep(1.2 * px, 4.2 * px, inside));
    float up = saturate(-n.y * 0.9 + 0.35);
    float3 shine = u.edge.rgb * line * (0.35 + 0.75 * up);
    float spec = pow(saturate(dot(n, normalize(float3(-0.42, -0.62, 0.66)))), 42.0) * softDetail;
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
