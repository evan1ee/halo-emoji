// Kinds 10 to 14, the elemental materials: fire, plasma ring, water, ice and light shafts. Ported from
// `haloCompElementalFragment` in EffectCompositor.metal. Appended to shapes.wgsl.
@group(0) @binding(8) var noise: texture_2d<f32>;
@group(0) @binding(9) var wrap: sampler;

fn noise3(p: vec3f, seed: f32) -> f32 {
  let q = p + vec3f(seed * 0.37, seed * 0.71, seed * 0.19);
  let i = floor(q);
  var f = q - i;
  f = f * f * (3.0 - 2.0 * f);
  let uv = (i.xy + vec2f(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
  let rg = textureSampleLevel(noise, wrap, uv, 0.0).rg;
  return mix(rg.x, rg.y, f.z) * 2.0 - 1.0;
}
fn fbm3(p: vec3f, seed: f32) -> f32 {
  return 0.5714286 * noise3(p, seed) + 0.2857143 * noise3(p * 2.03 + 11.3, seed + 1.0)
    + 0.1428571 * noise3(p * 4.07 + 23.7, seed + 2.0);
}
fn fbm2(p: vec3f, seed: f32) -> f32 {
  return 0.6666667 * noise3(p, seed) + 0.3333333 * noise3(p * 2.03 + 11.3, seed + 1.0);
}
// `smoothstep` as Metal computes it, edges in either order.
fn ramp(low: f32, high: f32, x: f32) -> f32 {
  let t = saturate((x - low) / (high - low));
  return t * t * (3.0 - 2.0 * t);
}

fn elementalColor(v: Varying) -> vec4f {
  let s = shapes[v.shape];
  let pixel = local(v.position.xy);
  let gain = max(s.extra.x, 0.0);
  let blur = max(s.extra.y - 1.0, 0.0) * 0.5;
  let bf = saturate(blur / max(s.radius, 1e-3));
  let q = pixel - s.from_;
  let cr = cos(s.pad.x);
  let sr = sin(s.pad.x);
  let p = vec2f(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.radius, 1e-3);
  let r = length(p);
  let t = s.pad.y;
  let seed = s.mid.y;

  if (s.kind > 13.5) {
    // Volumetric light shafts.
    if (abs(p.x) > 1.0 || abs(p.y) > 1.0) { return vec4f(0.0); }
    var axial = saturate(1.0 - abs(p.y));
    if (bf > 0.0) { axial *= ramp(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.y)) * ramp(1.0, max(0.0, 1.0 - bf * 1.4), abs(p.x)); }
    let widthFade = exp(-abs(p.x) * (3.2 - axial * 1.4));
    var rays = 0.55 + 0.45 * fbm3(vec3f(p.x * 7.5, p.y * 1.2 - t * 0.4, t * 0.25), seed);
    if (bf > 0.0) { rays = mix(rays, 0.78, bf * 0.7); }
    let a = saturate(axial * widthFade * rays * s.inner.a);
    let col = mix(s.inner.rgb, vec3f(1.0), saturate(widthFade * 0.45)) * gain;
    return vec4f(col * a, a);
  }
  if (r > 1.0) { return vec4f(0.0); }

  if (s.kind < 10.5) {
    // Domain-warped fire.
    let warp = vec2f(
      fbm2(vec3f(p * 2.4 + vec2f(0.0, t * 2.6), t * 0.8), seed),
      fbm2(vec3f(p * 2.4 + vec2f(5.2, t * 2.9), t * 0.8), seed + 7.0));
    var f = fbm3(vec3f((p + warp * 0.42) * 3.0 + vec2f(0.0, t * 3.4), t * 1.1), seed + 13.0) * 0.5 + 0.5;
    if (bf > 0.0) { f = mix(f, 0.5, bf * 0.5); }
    // Fire eats into its own edge, more as it burns out: a ball first, then torn licks around holes.
    var mask = ramp(1.0, 0.12, r + (0.5 - f) * (0.7 + s.mid.x * 1.1) + s.mid.x * 0.12);
    if (bf > 0.0) {
      mask = ramp(1.0, max(0.02, 0.12 - bf * 0.12), r + (0.5 - f) * (0.7 + s.mid.x * 1.1) + s.mid.x * 0.12) * ramp(1.0, max(0.0, 1.0 - bf * 1.5), r);
    }
    let temp = saturate(mask * (0.42 + 1.02 * f) * (1.18 - s.mid.x * 0.72));
    // Black-body ramp: deep red, orange, gold, white.
    var col = mix(vec3f(0.45, 0.05, 0.01), vec3f(1.0, 0.36, 0.04), ramp(0.08, 0.45, temp));
    col = mix(col, vec3f(1.0, 0.86, 0.35), ramp(0.45, 0.78, temp));
    col = mix(col, vec3f(1.8, 1.75, 1.55), ramp(0.78, 1.0, temp));
    col = mix(col, col * s.inner.rgb * 1.6, 0.25);
    let a = saturate(mask * ramp(0.08, 0.32, temp) * s.inner.a);
    return vec4f(col * gain * a, a);
  }
  let angle = atan2(p.y, p.x);
  if (s.kind < 11.5) {
    // Plasma ring.
    let swirl = fbm3(vec3f(cos(angle * 2.0 + t * 2.4) * 1.8, sin(angle * 2.0 + t * 2.4) * 1.8, r * 4.5 - t * 1.8), seed) * 0.5 + 0.5;
    let ringDist = abs(r - 0.62);
    let photonRing = select(exp(-ringDist * 16.0), exp(-ringDist * (16.0 / (1.0 + bf * 10.0))), bf > 0.0);
    let disk = select(exp(-ringDist * 4.8), exp(-ringDist * (4.8 / (1.0 + bf * 4.0))), bf > 0.0) * (0.45 + 0.85 * swirl);
    let doppler = 0.72 + 0.45 * cos(angle - 0.6);
    let warm = s.inner.rgb * vec3f(1.15, 0.85, 0.55);
    let hot = mix(s.inner.rgb, vec3f(1.5, 1.6, 1.9), 0.7);
    let col = mix(warm, hot, saturate(photonRing * 1.2 + doppler * 0.35)) * doppler;
    let fade = select(1.0, ramp(1.0, max(0.0, 1.0 - bf * 1.5), r), bf > 0.0);
    let a = saturate((disk + photonRing * 1.1) * fade * s.inner.a);
    return vec4f(col * gain * a, a);
  }
  if (s.kind < 12.5) {
    // Caustic water.
    let n1 = fbm3(vec3f(p * 3.8 + vec2f(t * 1.2, -t * 0.9), t * 0.7), seed);
    let n2 = fbm3(vec3f(p * 4.6 - vec2f(t * 1.1, t * 1.4), t * 0.7), seed + 9.0);
    var caustic = pow(saturate(1.0 - abs(n1 + n2) * 1.7), 3.0);
    if (bf > 0.0) { caustic = mix(caustic, 0.35, bf * 0.65); }
    let fresnel = pow(saturate(r), 2.2) * 0.55;
    let edge = select(
      ramp(1.0, 0.55, r + n1 * 0.18),
      ramp(1.0, max(0.0, 0.55 - bf * 0.55), r + n1 * 0.18 * (1.0 - bf * 0.5)),
      bf > 0.0);
    var col = mix(s.inner.rgb, vec3f(0.82, 0.98, 1.0), saturate(caustic * 0.85 + fresnel));
    col += dynamicLights(pixel, normalize(vec3f(n1, n2, 0.8)), 0.4) * 0.65;
    let a = saturate(edge * (0.45 + 0.55 * caustic + fresnel * 0.4) * s.inner.a);
    return vec4f(col * gain * a, a);
  }
  // Crystalline ice.
  let hex = abs(cos(angle * 3.0)) * 0.16;
  var facet = noise3(vec3f(floor(p * 5.0), 0.0), seed) * 0.5 + 0.5;
  if (bf > 0.0) { facet = mix(facet, 0.5, bf * 0.65); }
  let edge = select(
    ramp(1.0, 0.68, r + hex),
    ramp(1.0, max(0.0, 0.68 - bf * 0.65), r + hex * (1.0 - bf * 0.5)),
    bf > 0.0);
  let rim = ramp(0.55, 0.92, r + hex) * edge;
  let spec = pow(saturate(facet), 2.5) * 0.85 * select(1.0, 1.0 - bf * 0.6, bf > 0.0);
  var col = mix(s.inner.rgb, vec3f(0.92, 0.98, 1.0), saturate(spec + rim * 0.8));
  col += dynamicLights(pixel, normalize(vec3f(p.x, p.y, 0.6)), 0.3) * 0.8;
  let a = saturate(edge * (0.55 + 0.45 * facet + rim * 0.5) * s.inner.a);
  return vec4f(col * gain * a, a);
}
@fragment
fn elementalMain(v: Varying) -> @location(0) vec4f { return elementalColor(v) * sceneCut(v.position.xy, scene); }
