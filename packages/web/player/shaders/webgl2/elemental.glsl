// Kinds 10 to 14: elemental materials (fire, plasma, water, ice, light shafts). Ported from elemental.wgsl.
#ifdef STAGE_FRAGMENT
float noise3(vec3 p, float seed) {
  vec3 q = p + vec3(seed * 0.37, seed * 0.71, seed * 0.19);
  vec3 i = floor(q);
  vec3 f = q - i;
  f = f * f * (3.0 - 2.0 * f);
  vec2 uv = (i.xy + vec2(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
  vec2 rg = textureLod(u_noise, uv, 0.0).rg;
  return mix(rg.x, rg.y, f.z) * 2.0 - 1.0;
}

float fbm3(vec3 p, float seed) {
  return 0.5714286 * noise3(p, seed) + 0.2857143 * noise3(p * 2.03 + 11.3, seed + 1.0)
    + 0.1428571 * noise3(p * 4.07 + 23.7, seed + 2.0);
}

float fbm2(vec3 p, float seed) {
  return 0.6666667 * noise3(p, seed) + 0.3333333 * noise3(p * 2.03 + 11.3, seed + 1.0);
}

vec4 elementalColor(int idx) {
  Shape s = fetchShape(idx);
  vec2 pixel = localPos(gl_FragCoord.xy);
  float gain = max(s.extra.x, 0.0);
  float blur = max(s.extra.y - 1.0, 0.0) * 0.5;
  float bf = sat(blur / max(s.radius, 1e-3));
  vec2 q = pixel - s.from_;
  float cr = cos(s.pad.x);
  float sr = sin(s.pad.x);
  vec2 p = vec2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
  float r = length(p);
  float t = s.pad.y;
  float seed = s.mid.y;

  if (s.kind > 13.5) {
    if (abs(p.x) > 1.0 || abs(p.y) > 1.0) { return vec4(0.0); }
    float axial = sat(1.0 - abs(p.y));
    if (bf > 0.0) { axial *= ramp(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.y)) * ramp(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.x)); }
    float widthFade = exp(-abs(p.x) * (3.2 - axial * 1.4));
    float rays = 0.55 + 0.45 * fbm3(vec3(p.x * 7.5, p.y * 1.2 - t * 0.4, t * 0.25), seed);
    if (bf > 0.0) { rays = mix(rays, 0.78, bf * 0.7); }
    float a = sat(axial * widthFade * rays * s.inner.a);
    vec3 col = mix(s.inner.rgb, vec3(1.0), sat(widthFade * 0.45)) * gain;
    return vec4(col * a, a);
  }
  if (r > 1.0) { return vec4(0.0); }

  if (s.kind < 10.5) {
    vec2 warp = vec2(
      fbm2(vec3(p * 2.4 + vec2(0.0, t * 2.6), t * 0.8), seed),
      fbm2(vec3(p * 2.4 + vec2(5.2, t * 2.9), t * 0.8), seed + 7.0));
    float f = fbm3(vec3((p + warp * 0.42) * 3.0 + vec2(0.0, t * 3.4), t * 1.1), seed + 13.0) * 0.5 + 0.5;
    if (bf > 0.0) { f = mix(f, 0.5, bf * 0.5); }
    float mask = ramp(1.0, 0.12, r + (0.5 - f) * (0.7 + s.mid.x * 1.1) + s.mid.x * 0.12);
    if (bf > 0.0) {
      mask = ramp(1.0, max(0.02, 0.12 - bf * 0.12), r + (0.5 - f) * (0.7 + s.mid.x * 1.1) + s.mid.x * 0.12) * ramp(1.0, max(0.0, 1.0 - bf * 1.5), r);
    }
    float temp = sat(mask * (0.42 + 1.02 * f) * (1.18 - s.mid.x * 0.72));
    vec3 col = mix(vec3(0.45, 0.05, 0.01), vec3(1.0, 0.36, 0.04), ramp(0.08, 0.45, temp));
    col = mix(col, vec3(1.0, 0.86, 0.35), ramp(0.45, 0.78, temp));
    col = mix(col, vec3(1.8, 1.75, 1.55), ramp(0.78, 1.0, temp));
    col = mix(col, col * s.inner.rgb * 1.6, 0.25);
    float a = sat(mask * ramp(0.08, 0.32, temp) * s.inner.a);
    return vec4(col * gain * a, a);
  }
  float angle = atan(p.y, p.x);
  if (s.kind < 11.5) {
    float swirl = fbm3(vec3(cos(angle * 2.0 + t * 2.4) * 1.8, sin(angle * 2.0 + t * 2.4) * 1.8, r * 4.5 - t * 1.8), seed) * 0.5 + 0.5;
    float ringDist = abs(r - 0.62);
    float photonRing = (bf > 0.0) ? exp(-ringDist * (16.0 / (1.0 + bf * 10.0))) : exp(-ringDist * 16.0);
    float disk = ((bf > 0.0) ? exp(-ringDist * (4.8 / (1.0 + bf * 4.0))) : exp(-ringDist * 4.8)) * (0.45 + 0.85 * swirl);
    float doppler = 0.72 + 0.45 * cos(angle - 0.6);
    vec3 warm = s.inner.rgb * vec3(1.15, 0.85, 0.55);
    vec3 hot = mix(s.inner.rgb, vec3(1.5, 1.6, 1.9), 0.7);
    vec3 col = mix(warm, hot, sat(photonRing * 1.2 + doppler * 0.35)) * doppler;
    float fade = (bf > 0.0) ? ramp(1.0, max(0.0, 1.0 - bf * 1.5), r) : 1.0;
    float a = sat((disk + photonRing * 1.1) * fade * s.inner.a);
    return vec4(col * gain * a, a);
  }
  if (s.kind < 12.5) {
    float n1 = fbm3(vec3(p * 3.8 + vec2(t * 1.2, -t * 0.9), t * 0.7), seed);
    float n2 = fbm3(vec3(p * 4.6 - vec2(t * 1.1, t * 1.4), t * 0.7), seed + 9.0);
    float caustic = pow(sat(1.0 - abs(n1 + n2) * 1.7), 3.0);
    if (bf > 0.0) { caustic = mix(caustic, 0.35, bf * 0.65); }
    float fresnel = pow(sat(r), 2.2) * 0.55;
    float edge = (bf > 0.0)
      ? ramp(1.0, max(0.0, 0.55 - bf * 0.55), r + n1 * 0.18 * (1.0 - bf * 0.5))
      : ramp(1.0, 0.55, r + n1 * 0.18);
    vec3 col = mix(s.inner.rgb, vec3(0.82, 0.98, 1.0), sat(caustic * 0.85 + fresnel));
    col += dynamicLights(pixel, normalize(vec3(n1, n2, 0.8)), 0.4) * 0.65;
    float a = sat(edge * (0.45 + 0.55 * caustic + fresnel * 0.4) * s.inner.a);
    return vec4(col * gain * a, a);
  }
  float hex = abs(cos(angle * 3.0)) * 0.16;
  float facet = noise3(vec3(floor(p * 5.0), 0.0), seed) * 0.5 + 0.5;
  if (bf > 0.0) { facet = mix(facet, 0.5, bf * 0.65); }
  float edge = (bf > 0.0)
    ? ramp(1.0, max(0.0, 0.68 - bf * 0.65), r + hex * (1.0 - bf * 0.5))
    : ramp(1.0, 0.68, r + hex);
  float rim = ramp(0.55, 0.92, r + hex) * edge;
  float spec = pow(sat(facet), 2.5) * 0.85 * ((bf > 0.0) ? (1.0 - bf * 0.6) : 1.0);
  vec3 col = mix(s.inner.rgb, vec3(0.92, 0.98, 1.0), sat(spec + rim * 0.8));
  col += dynamicLights(pixel, normalize(vec3(p.x, p.y, 0.6)), 0.3) * 0.8;
  float a = sat(edge * (0.55 + 0.45 * facet + rim * 0.5) * s.inner.a);
  return vec4(col * gain * a, a);
}
#endif
