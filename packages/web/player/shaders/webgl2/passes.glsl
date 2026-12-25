// Fullscreen passes: generators, distortion, colour, bloom, and tone map. Ported from passes.wgsl.
struct Pass {
  vec4 viewportCenter; // xy = viewport, zw = center
  vec4 params0;        // kind, radius, strength, width
  vec4 params1;        // time, seed, scale, pad0
  vec4 colorA;
  vec4 colorB;
};

#ifdef STAGE_VERTEX
out vec2 v_uv;
void main() {
  vec2 uv = vec2(float(gl_VertexID & 1), float((gl_VertexID & 2) >> 1));
#ifdef PASS_TONEMAP
  gl_Position = vec4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
#else
  gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0);
#endif
  v_uv = uv;
}
#endif

#ifdef STAGE_FRAGMENT
in vec2 v_uv;
out vec4 fragColor;

#if defined(PASS_GENERATE) || defined(PASS_COLOR)
layout(std140) uniform PassBlock {
  Pass u_one;
};
#endif

#if defined(PASS_DISTORT)
layout(std140) uniform BatchBlock {
  uvec4 u_batchMeta; // x = count
  Pass u_batch[8];
};
#endif

#if defined(PASS_BLOOM_EXTRACT) || defined(PASS_BLOOM_DOWN) || defined(PASS_BLOOM_UP) || defined(PASS_TONEMAP)
layout(std140) uniform PostBlock {
  vec4 u_post0; // texelSize.xy, offset, threshold
  vec4 u_post1; // bloomStrength, exposure, camZoom, camRoll
  vec4 u_post2; // camPan.xy, chromaAberration, pad1
};
#endif

#if !defined(PASS_GENERATE)
uniform sampler2D u_src;
#endif
#if defined(PASS_TONEMAP)
uniform sampler2D u_other;
#endif
#if defined(PASS_GENERATE) || defined(PASS_DISTORT) || defined(PASS_COLOR)
uniform sampler2D u_noise;
#endif

float sat(float x) { return clamp(x, 0.0, 1.0); }
vec3 sat(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }
vec4 sat(vec4 x) { return clamp(x, vec4(0.0), vec4(1.0)); }

float ramp(float low, float high, float x) {
  float t = clamp((x - low) / (high - low), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

#if defined(PASS_GENERATE) || defined(PASS_DISTORT) || defined(PASS_COLOR)
float noise3(vec3 p, float seed) {
  vec3 q = p + vec3(seed * 0.37, seed * 0.71, seed * 0.19);
  vec3 i = floor(q);
  vec3 f = q - i;
  f = f * f * (3.0 - 2.0 * f);
  vec2 uv = (i.xy + vec2(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
  vec2 rg = textureLod(u_noise, uv, 0.0).rg;
  return mix(rg.x, rg.y, f.z) * 2.0 - 1.0;
}

float fbm(vec3 p, float seed) {
  return 0.5714286 * noise3(p, seed) + 0.2857143 * noise3(p * 2.03 + 11.3, seed + 1.0)
    + 0.1428571 * noise3(p * 4.07 + 23.7, seed + 2.0);
}
#endif

#if !defined(PASS_GENERATE)
vec4 tap(vec2 uv, float x, float y) { return textureLod(u_src, uv + vec2(x, y), 0.0); }
#endif

const float KNEE = 0.85;
const float KEEP = 0.6;
vec3 highlightRoll(vec3 light) {
  vec3 x = clamp(light, vec3(0.0), vec3(4096.0));
  float top = max(x.r, max(x.g, x.b));
  float low = min(x.r, min(x.g, x.b));
  if (top <= KNEE) { return x; }
  float room = 1.0 - KNEE;
  float heat = top - KNEE;
  vec3 over = max(x - KNEE, vec3(0.0));
  vec3 rolled = min(x, vec3(KNEE)) + room * over / (over + room);
  vec3 ratio = max(x / top, vec3(0.0));
  float exponent = 1.0 / (1.0 + log(1.0 + heat * heat / (heat + 0.3)));
  vec3 kept = (KNEE + room * heat / (heat + room)) * pow(ratio, vec3(exponent));
  vec3 weak = 1.0 - (x - low) / max(top - low, 1e-4);
  return mix(rolled, kept, KEEP * weak * weak);
}

float ditherStep(vec2 pixel) {
  return (fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715)))) - 0.5) * 0.998 / 255.0;
}

void main() {
#if defined(PASS_GENERATE)
  Pass u = u_one;
  vec2 viewport = u.viewportCenter.xy;
  vec2 center = u.viewportCenter.zw;
  float kind = u.params0.x;
  float radius = u.params0.y;
  float strength = u.params0.z;
  float width = u.params0.w;
  float time = u.params1.x;
  float seed = u.params1.y;
  vec2 pos = v_uv * viewport;
  if (kind < 0.5) {
    float cell = max(width, 1.0);
    float n = fbm(vec3(pos / cell, time * 0.25), seed) * 0.5 + 0.5;
    n += 0.35 * fbm(vec3(pos / (cell * 0.45) + 31.0, time * 0.4), seed);
    float edge = 1.0;
    if (radius > 0.0) { edge = ramp(radius, radius * 0.35, length(pos - center)); }
    float alpha = sat((n - 0.35) * 1.6) * strength * edge * u.colorA.a;
    fragColor = vec4(u.colorA.rgb * alpha, alpha);
  } else if (kind < 1.5) {
    float d = abs(length(pos - center) - radius) - width * 0.5;
    float core = 1.0 - ramp(-1.0, 1.0, d);
    float glow = exp(-max(d, 0.0) / max(width * 1.5, 1.0)) * 0.6;
    float angle = atan(pos.y - center.y, pos.x - center.x);
    float flicker = 0.75 + 0.25 * noise3(vec3(angle * 3.0, time * 3.0, 0.0), seed);
    float alpha = sat((core + glow) * strength * flicker) * u.colorA.a;
    vec3 rgb = mix(u.colorA.rgb, vec3(1.0), core * 0.6) * (1.0 + core * 1.4);
    fragColor = vec4(rgb * alpha, alpha);
  } else {
    vec4 c = mix(u.colorA, u.colorB, sat(v_uv.y));
    float alpha = c.a * strength;
    fragColor = vec4(c.rgb * alpha, alpha);
  }
#elif defined(PASS_DISTORT)
  vec2 viewport = u_batch[0].viewportCenter.xy;
  vec2 at = v_uv * viewport;
  uint count = min(u_batchMeta.x, 8u);
  for (uint i = 0u; i < count; i++) {
    Pass u = u_batch[i];
    vec2 center = u.viewportCenter.zw;
    float kind = u.params0.x;
    float radius = u.params0.y;
    float strength = u.params0.z;
    float width = u.params0.w;
    float time = u.params1.x;
    float seed = u.params1.y;
    float scale = u.params1.z;
    vec2 d = at - center;
    float dist = length(d);
    vec2 dir = (dist > 1e-3) ? (d / dist) : vec2(0.0);
    if (kind < 0.5) {
      if (dist < radius && radius > 0.0) {
        float k = 1.0 - dist / radius;
        float a = strength * 3.14159265 * k * k;
        float c = cos(a);
        float s = sin(a);
        at = center + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
      }
    } else if (kind < 1.5) {
      float einstein = radius * sqrt(max(strength, 0.0));
      at = center + dir * (dist - einstein * einstein / max(dist, 1.0));
    } else if (kind < 2.5) {
      float x = (dist - radius) / max(width, 1.0);
      at -= dir * exp(-x * x) * x * strength * width;
    } else if (kind < 3.5) {
      float phase = (dist - time * width * 2.0) / max(width, 1.0) * 6.2831853;
      at += dir * sin(phase) * strength * scale * exp(-dist / max(radius, 1.0));
    } else {
      float mask = (radius > 0.0) ? ramp(radius, radius * 0.5, dist) : 1.0;
      vec2 q = at / max(width, 1.0);
      vec2 nv = vec2(fbm(vec3(q, time * 2.0), seed), fbm(vec3(q + 17.0, time * 2.0), seed));
      at += nv * strength * scale * mask;
    }
  }
  fragColor = textureLod(u_src, at / viewport, 0.0);
#elif defined(PASS_COLOR)
  Pass u = u_one;
  vec2 viewport = u.viewportCenter.xy;
  float kind = u.params0.x;
  float strength = u.params0.z;
  float width = u.params0.w;
  float seed = u.params1.y;
  vec4 col = textureLod(u_src, v_uv, 0.0);
  if (kind < 0.5) {
    fragColor = vec4(mix(col.rgb, u.colorA.rgb * col.a, sat(strength)), col.a);
  } else if (kind > 1.5) {
    vec3 w = vec3(0.2126, 0.7152, 0.0722);
    float luma = dot(col.rgb, w);
    vec3 graded = u.colorA.rgb * (luma / max(dot(u.colorA.rgb, w), 1e-3));
    fragColor = vec4(mix(col.rgb, min(graded, vec3(max(col.a, luma))), sat(strength)), col.a);
  } else {
    float edge = fbm(vec3(v_uv * viewport / max(width, 1.0), 0.0), seed) * 0.5 + 0.5 - strength;
    if (edge < 0.0) { fragColor = vec4(0.0); }
    else {
      float rim = 1.0 - ramp(0.0, 0.06, edge);
      fragColor = vec4(col.rgb + u.colorA.rgb * rim * 1.8 * col.a, col.a);
    }
  }
#elif defined(PASS_BLOOM_EXTRACT)
  vec4 c = textureLod(u_src, v_uv, 0.0);
  float threshold = u_post0.w;
  float peak = max(c.r, max(c.g, c.b));
  float knee = 0.25;
  float soft = clamp(peak - threshold + knee, 0.0, 2.0 * knee);
  soft = (soft * soft) / max(4.0 * knee, 1e-4);
  float contrib = max(soft, peak - threshold) / max(peak, 1e-4);
  fragColor = vec4(c.rgb * max(contrib, 0.0), 0.0);
#elif defined(PASS_BLOOM_DOWN)
  vec2 o = u_post0.xy;
  vec4 near_ = tap(v_uv, -o.x, -o.y) + tap(v_uv, o.x, -o.y) + tap(v_uv, -o.x, o.y) + tap(v_uv, o.x, o.y);
  vec2 f = o * 2.0;
  vec4 corners = tap(v_uv, -f.x, -f.y) + tap(v_uv, f.x, -f.y) + tap(v_uv, -f.x, f.y) + tap(v_uv, f.x, f.y);
  vec4 sides = tap(v_uv, -f.x, 0.0) + tap(v_uv, f.x, 0.0) + tap(v_uv, 0.0, -f.y) + tap(v_uv, 0.0, f.y);
  fragColor = tap(v_uv, 0.0, 0.0) * 0.125 + near_ * 0.125 + corners * 0.03125 + sides * 0.0625;
#elif defined(PASS_BLOOM_UP)
  vec2 o = u_post0.xy * u_post0.z;
  vec4 corners = tap(v_uv, -o.x, -o.y) + tap(v_uv, o.x, -o.y) + tap(v_uv, -o.x, o.y) + tap(v_uv, o.x, o.y);
  vec4 sides = tap(v_uv, -o.x, 0.0) + tap(v_uv, o.x, 0.0) + tap(v_uv, 0.0, -o.y) + tap(v_uv, 0.0, o.y);
  fragColor = (tap(v_uv, 0.0, 0.0) * 4.0 + corners + sides * 2.0) / 16.0 * u_post1.x;
#elif defined(PASS_TONEMAP)
  vec2 texelSize = u_post0.xy;
  float bloomStrength = u_post1.x;
  float exposure = u_post1.y;
  float camZoom = u_post1.z;
  float camRoll = u_post1.w;
  vec2 camPan = u_post2.xy;
  float chromaAberration = u_post2.z;
  float cr = cos(-camRoll);
  float sr = sin(-camRoll);
  vec2 px = (v_uv - 0.5) / texelSize;
  vec2 cam = vec2(px.x * cr - px.y * sr, px.x * sr + px.y * cr) * texelSize / max(camZoom, 0.25) + 0.5 + camPan;
  vec4 s = textureLod(u_src, cam, 0.0);
  vec3 bloom = vec3(0.0);
  if (bloomStrength > 0.001) { bloom = textureLod(u_other, cam, 0.0).rgb * bloomStrength; }
  vec3 mapped = highlightRoll(s.rgb * exposure + bloom);
  if (chromaAberration > 0.0005) {
    vec2 dir = (cam - 0.5) * chromaAberration * 0.025;
    mapped.r = highlightRoll(textureLod(u_src, cam + dir, 0.0).rgb * exposure + bloom).r;
    mapped.b = highlightRoll(textureLod(u_src, cam - dir, 0.0).rgb * exposure + bloom).b;
  }
  float bloomAlpha = sat(max(bloom.r, max(bloom.g, bloom.b)) * 0.65);
  // Top-down pixel coordinate matches WebGPU @builtin(position).xy for identical dither pattern.
  vec2 pixelTopDown = v_uv / texelSize;
  fragColor = sat(vec4(mapped, sat(max(s.a, bloomAlpha))) + ditherStep(pixelTopDown));
#endif
}
#endif
