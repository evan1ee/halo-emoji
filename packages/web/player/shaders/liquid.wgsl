// `visual.liquid`: the surface and the drops as one distance field over the picture so far. Ported from
// `haloLiquidFragment` in EffectCompositor.metal. Appended to scene.wgsl and lights.wgsl.
struct LiquidUniforms { viewport: vec2f, span: vec2f, counts: vec2f, join: vec2f, look: vec4f, body: vec4f, edge: vec4f }

@group(0) @binding(0) var<uniform> u: LiquidUniforms;
@group(0) @binding(1) var<storage, read> tops: array<f32>;
@group(0) @binding(2) var<storage, read> drops: array<vec4f>;
@group(0) @binding(3) var<uniform> lights: Lights;
@group(0) @binding(4) var<uniform> scene: SceneUniforms;
@group(0) @binding(5) var behind: texture_2d<f32>;
@group(0) @binding(6) var smp: sampler;

@vertex
fn vertexMain(@builtin(vertex_index) vid: u32) -> @builtin(position) vec4f {
  return vec4f(select(-1.0, 3.0, (vid & 1u) != 0u), select(-1.0, 3.0, (vid & 2u) != 0u), 0.0, 1.0);
}

// Distance to a drop drawn out behind itself: wide at the head `a`, a third as wide at the tail `b`. Gradient in yz.
fn liquidDrop(p: vec2f, a: vec2f, b: vec2f, r: f32) -> vec3f {
  let e = b - a;
  let w = p - a;
  let h = saturate(dot(w, e) / max(dot(e, e), 1e-4));
  let q = w - e * h;
  let len = max(length(q), 1e-4);
  return vec3f(len - r * (1.0 - 0.66 * h), q / len);
}

fn ramp(low: f32, high: f32, x: f32) -> f32 {
  let t = saturate((x - low) / (high - low));
  return t * t * (3.0 - 2.0 * t);
}

fn edgeCover(inside: f32, width: f32) -> f32 {
  if (width <= 1.0) { return clamp(inside + 0.5, 0.0, 1.0); }
  let u = clamp(inside / width + 0.5, 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

@fragment
fn fragmentMain(@builtin(position) position: vec4f) -> @location(0) vec4f {
  let p = position.xy;
  let px = u.join.y;
  let k = u.join.x;
  let bends = u.look.z > 0.5;
  let kept = sceneCut(p, scene);
  var under = vec4f(0.0);
  if (bends) { under = textureLoad(behind, vec2u(p), 0); }
  if (kept < 0.002) { return under; }
  let heights = u32(u.counts.x);
  let count = u32(u.counts.y);

  // Everything liquid as one soft union: the nearer a part, the more it says about the distance and its direction.
  var nearest = 1e9;
  var pool = 1e9;
  var poolSlope = vec2f(0.0, -1.0);
  if (heights > 1u) {
    let s = clamp((p.x - u.span.x) / max(u.span.y - u.span.x, 1.0), 0.0, 1.0) * f32(heights - 1u);
    let i = min(u32(s), heights - 2u);
    let y = mix(tops[i], tops[i + 1u], s - f32(i));
    let before = tops[i] - tops[max(i, 1u) - 1u];
    let here = tops[i + 1u] - tops[i];
    let after = tops[min(i + 2u, heights - 1u)] - tops[i + 1u];
    let f = s - f32(i);
    let spacing = (u.span.y - u.span.x) / f32(heights - 1u);
    var slope = mix(here, (here + after) * 0.5, f * 2.0 - 1.0);
    if (f < 0.5) { slope = mix((before + here) * 0.5, here, f * 2.0); }
    slope /= spacing;
    let turn = 1.0 / sqrt(1.0 + slope * slope);
    // Across the surface near it, straight down further in, where the waves no longer tell.
    pool = (y - p.y) * mix(turn, 1.0, saturate((p.y - y) / (36.0 * px)));
    poolSlope = vec2f(slope, -1.0) * turn;
    let side = max(u.span.x - p.x, p.x - u.span.y);
    if (side > pool) {
      pool = side;
      poolSlope = vec2f(select(1.0, -1.0, p.x < u.span.x), 0.0);
    }
    nearest = pool;
  }
  // Deep under the surface no drop tells any more, and elsewhere only the near ones do.
  var parts: array<vec3f, 24>;
  var near = 0u;
  for (var i = 0u; i < count && pool > -(drops[1].x * 3.0 + k * 8.0); i++) {
    let ends = drops[i * 2u];
    let drop = drops[i * 2u + 1u];
    let away = p - ends.xy;
    if (dot(away, away) > drop.y) { continue; }
    parts[near] = liquidDrop(p, ends.xy, ends.zw, drop.x);
    nearest = min(nearest, parts[near].x);
    near++;
  }
  let blur = u.edge.a;
  if (nearest > k * 2.0 + 2.0 + blur) { return under; }
  let weight = exp((nearest - pool) / k);
  var sum = weight;
  var slope = poolSlope * weight;
  for (var i = 0u; i < near; i++) {
    let w = exp((nearest - parts[i].x) / k);
    sum += w;
    slope += parts[i].yz * w;
  }
  let d = nearest - k * log(sum);
  slope /= sum;
  let cover = select(saturate(0.5 - d), edgeCover(-d, 1.0 + blur * 2.0), blur > 0.001) * kept;
  if (cover < 0.002) { return under; }

  // It bulges toward the viewer near its edge, and lies flat inside.
  let inside = max(0.0, -d);
  let rim = 15.0 * px;
  let bulge = saturate(1.0 - inside / rim);
  let n = normalize(vec3f(slope * bulge * bulge * 1.5, 1.0));
  // Slow light moving in the body.
  let t = u.look.w;
  let g = p / px * 0.030;
  let sway = sin(g.x * 1.3 + sin(g.y * 1.7 + t * 0.9) * 1.3 + t * 0.6) * sin(g.y * 1.1 - sin(g.x * 1.5 - t * 0.7) * 1.2);
  let softDetail = 1.0 / (1.0 + blur / max(4.0 * px, 1.0));
  let caustic = pow(saturate(1.0 - abs(sway)), 7.0) * softDetail;

  let deep = 1.0 - exp(-inside / (70.0 * px));
  var body = mix(mix(u.body.rgb, u.edge.rgb, 0.42), u.body.rgb * 0.72, deep);
  body += u.edge.rgb * caustic * 0.20 * (1.0 - deep) * saturate(inside / rim);
  let facing = saturate(dot(n, normalize(vec3f(-0.35, -0.6, 0.72))));
  body *= 0.72 + 0.42 * facing;
  var lit = vec3f(0.0);
  for (var i = 0u; i < min(lights.count, 8u); i++) { lit += evalPointLight(lights.lights[i], p, n, 0.5); }
  body += lit * (0.25 + 0.5 * u.body.rgb);

  // A bright line just inside the edge, and the light of a window on what faces it.
  let line = ramp(0.0, 1.2 * px, inside) * (1.0 - ramp(1.2 * px, 4.2 * px, inside));
  let up = saturate(-n.y * 0.9 + 0.35);
  var shine = u.edge.rgb * line * (0.35 + 0.75 * up);
  let spec = pow(saturate(dot(n, normalize(vec3f(-0.42, -0.62, 0.66)))), 42.0) * softDetail;
  shine += vec3f(1.0) * spec * 1.25 * ramp(0.02, 0.2, bulge);

  let opacity = u.look.x * u.body.a;
  let dense = saturate(opacity + (1.0 - opacity) * bulge * 0.35);
  let rgb = body * dense + shine;
  let alpha = saturate(dense + max(max(shine.r, shine.g), shine.b) * 0.6);
  if (!bends) { return vec4f(rgb, alpha) * cover; }
  let bend = -n.xy * u.look.y * 30.0 * px + vec2f(sway, -sway) * u.look.y * 1.6 * px * saturate(inside / rim);
  var seen = textureSampleLevel(behind, smp, (p + bend) / u.viewport, 0.0);
  seen = vec4f(seen.rgb * mix(vec3f(1.0), u.body.rgb + 0.25, 0.45), seen.a);
  let mixed = vec4f(rgb + seen.rgb * (1.0 - dense), alpha + seen.a * (1.0 - alpha));
  return mix(under, mixed, cover);
}
