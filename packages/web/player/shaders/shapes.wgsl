// Instanced shapes and particles: kinds 0 to 9 of `ShapeInstance` (10 to 14 are in elemental.wgsl). Ported from
// EffectCompositor.metal. Blades and chains are in figures.wgsl.
struct Shape { from_: vec2f, to: vec2f, radius: f32, kind: f32, pad: vec2f, inner: vec4f, mid: vec4f, extra: vec4f }

@group(0) @binding(0) var<uniform> viewport: vec2f;
@group(0) @binding(1) var<storage, read> shapes: array<Shape>;
@group(0) @binding(2) var<storage, read> points: array<vec2f>;
@group(0) @binding(3) var<uniform> lights: Lights;
@group(0) @binding(4) var puffs: texture_2d_array<f32>;
@group(0) @binding(5) var flames: texture_2d_array<f32>;
@group(0) @binding(6) var puffNormals: texture_2d_array<f32>;
@group(0) @binding(7) var smp: sampler;
@group(0) @binding(10) var<uniform> scene: SceneUniforms;

// The drawable pixel before depth moved the thing.
fn local(position: vec2f) -> vec2f { return (position - scene.place.yz) / scene.place.x; }

struct Varying { @builtin(position) position: vec4f, @location(0) @interpolate(flat) shape: u32 }

@vertex
fn vertexMain(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varying {
  let s = shapes[iid];
  // `extra.y` of a solid shape: how many pixels wide its edge is, more than 1 when it is out of focus (FocusRules.swift).
  let pad = s.radius + 2.0 + select(0.0, max(s.extra.y - 1.0, 0.0) * 0.5, s.kind < 0.5);
  let lo = min(s.from_, s.to) - pad;
  let hi = max(s.from_, s.to) + pad;
  var corner = vec2f(select(lo.x, hi.x, (vid & 1u) != 0u), select(lo.y, hi.y, (vid & 2u) != 0u));
  // Lines and polygons get a box turned along their longest edge when it is smaller.
  if (s.kind < 4.5 || (s.kind > 8.5 && s.kind < 9.5)) {
    let count = u32(s.pad.y);
    let first = u32(s.pad.x);
    var axis = s.to - s.from_;
    if (count > 1u) {
      axis = vec2f(0.0);
      for (var i = 0u; i + 1u < count; i++) {
        let e = points[first + i + 1u] - points[first + i];
        if (dot(e, e) > dot(axis, axis)) { axis = e; }
      }
    }
    let reach = length(axis);
    if (reach > 1.0) {
      let u = axis / reach;
      let v = vec2f(-u.y, u.x);
      let a = vec2f(dot(s.from_, u), dot(s.from_, v));
      let b = vec2f(dot(s.to, u), dot(s.to, v));
      var tlo = min(a, b);
      var thi = max(a, b);
      if (count > 1u) {
        tlo = vec2f(1e9);
        thi = vec2f(-1e9);
        for (var i = 0u; i < count; i++) {
          let q = vec2f(dot(points[first + i], u), dot(points[first + i], v));
          tlo = min(tlo, q);
          thi = max(thi, q);
        }
      }
      tlo -= vec2f(pad);
      thi += vec2f(pad);
      let tight = thi - tlo;
      let upright = hi - lo;
      if (tight.x * tight.y < upright.x * upright.y * 0.9) {
        corner = u * select(tlo.x, thi.x, (vid & 1u) != 0u) + v * select(tlo.y, thi.y, (vid & 2u) != 0u);
      }
    }
    // A ray or a cone of light is a triangle: draw that and not its box, half of which it leaves empty.
    if (s.kind > 8.5 && count == 3u) {
      let k = min(vid, 2u);
      let p = points[first + k];
      let before = p - points[first + (k + 2u) % 3u];
      let after = points[first + (k + 1u) % 3u] - p;
      let turn = before.x * after.y - before.y * after.x;
      if (abs(turn) > 1e-3) {
        let way = select(-1.0, 1.0, turn > 0.0);
        let n = way * vec2f(before.y, -before.x) / length(before);
        let m = way * vec2f(after.y, -after.x) / length(after);
        corner = p + (n + m) * pad / max(1.0 + dot(n, m), 0.02);
      }
    }
  }
  var out: Varying;
  out.position = vec4f((corner * scene.place.x + scene.place.yz) / viewport * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0);
  out.shape = iid;
  return out;
}

fn dynamicLights(pixel: vec2f, normal: vec3f, thickness: f32) -> vec3f {
  var accum = vec3f(0.0);
  for (var i = 0u; i < min(lights.count, 8u); i++) { accum += evalPointLight(lights.lights[i], pixel, normal, thickness); }
  return accum;
}

// Four smooth noises, 0 to 1, in one read.
fn smoothNoise4(p: vec2f) -> vec4f {
  let i = floor(p);
  let f = p - i;
  return textureSampleLevel(noise, wrap, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0, 0.0);
}

// Kind 5: puff sprite with a tangent-space normal under the dynamic lights.
fn puffColor(v: Varying) -> vec4f {
  let s = shapes[v.shape];
  let pixel = local(v.position.xy);
  let gain = max(s.extra.x, 0.0);
  let q = pixel - s.from_;
  let cr = cos(s.mid.y);
  let sr = sin(s.mid.y);
  let local = vec2f(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
  var uv = local / max(2.0 * s.radius, 1e-4) + 0.5;
  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4f(0.0); }
  // Rolling, wearing and wisps: EffectCompositor.metal explains them.
  let wear = s.mid.z;
  let roll = uv + vec2f(s.mid.x * 5.3, s.mid.w * 0.17);
  let simple = s.extra.z > 0.5;
  let broad = smoothNoise4(roll * 2.6);
  var fine = vec4f(0.5);
  var n4 = broad * 2.0 - 1.0;
  if (!simple) {
    fine = smoothNoise4((roll + broad.xy * 0.18) * 7.0 + 17.0);
    n4 = (broad * 0.62 + fine.gbra * 0.38) * 2.0 - 1.0;
  }
  let out = uv * 2.0 - 1.0;
  uv += n4.xy * (0.09 + 0.12 * wear) * saturate(1.15 - dot(out, out));
  var t = textureSampleLevel(puffs, smp, uv, u32(s.mid.x), 0.0);
  t *= smoothstep(-0.5, 0.15 + 0.75 * wear, t.a + n4.z * (0.5 + 0.4 * wear) - wear * (0.35 + 1.1 * dot(out, out)));
  t = min(t * (1.0 + wear * 1.1 * n4.w), vec4f(1.0));
  if (!simple) { t = vec4f(t.rgb * (1.0 + 0.5 * (fine.a * 1.2 + broad.r * 0.8 - 1.0)), t.a); }
  if (s.extra.w > 0.0) {
    let off = (pixel - s.pad) / s.extra.y;
    t *= s.extra.w * (1.0 - smoothstep(0.2, 1.0, length(off * vec2f(1.0, 3.2)) + 0.25 * n4.z));
  }
  if (t.a < 0.002) { return vec4f(0.0); }
  var dyn = vec3f(0.0);
  if (lights.count > 0u) {
    let n = textureSampleLevel(puffNormals, smp, uv, u32(s.mid.x), 0.0);
    let nl = n.rgb * 2.0 - 1.0;
    let world = normalize(vec3f(nl.x * cr - nl.y * sr, nl.x * sr + nl.y * cr, max(nl.z, 0.2)));
    dyn = dynamicLights(pixel, world, n.a);
  }
  // A light shows the smoke's own colour and folds: soot stays dark next to a fire, steam does not.
  // Light bounces around inside pale smoke and fills its folds; soot swallows it. So steam stays white on a white page.
  let pale = dot(s.inner.rgb, vec3f(0.2126, 0.7152, 0.0722));
  let body = mix(t.rgb, vec3f(t.a), 0.72 * pale * pale);
  let lit = (body + dyn * (0.3 * t.a + 0.8 * t.rgb)) * s.inner.rgb * s.inner.a * gain;
  return vec4f(lit, t.a * s.inner.a);
}

fn segmentDist(p: vec2f, a: vec2f, b: vec2f) -> f32 {
  let ab = b - a;
  var h = 0.0;
  if (dot(ab, ab) > 0.0) { h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0); }
  return length(p - (a + ab * h));
}

// Whether a pixel at the joint `j` of a-j-b belongs to j-b.
fn pastJoint(p: vec2f, a: vec2f, j: vec2f, b: vec2f) -> bool {
  let before = segmentDist(p, a, j);
  let after = segmentDist(p, j, b);
  if (abs(before - after) > 0.01) { return after < before; }
  let u = j - a;
  let v = b - j;
  return dot(p - j, u / max(length(u), 1e-4) + v / max(length(v), 1e-4)) >= 0.0137;
}

// How much of a pixel `inside` pixels within the edge is covered, for an edge `width` pixels wide.
fn edgeCover(inside: f32, width: f32) -> f32 {
  if (width <= 1.0) { return clamp(inside + 0.5, 0.0, 1.0); }
  let u = clamp(inside / width + 0.5, 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

// A flame picture, read once, or nine times over `reach` when it is out of focus.
fn softFlame(uv: vec2f, reach: vec2f, frame: u32) -> vec4f {
  var sum = textureSampleLevel(flames, smp, uv, frame, 0.0);
  if (max(reach.x, reach.y) < 0.02) { return sum; }
  for (var i = 0u; i < 8u; i++) {
    let a = f32(i) * 0.785398;
    let at = uv + vec2f(cos(a), sin(a)) * reach * select(0.6, 1.0, i % 2u == 0u);
    if (at.x >= 0.0 && at.x <= 1.0 && at.y >= 0.0 && at.y <= 1.0) { sum += textureSampleLevel(flames, smp, at, frame, 0.0); }
  }
  return sum / 9.0;
}

fn premultiplied(rgb: vec3f, a: f32) -> vec4f { return vec4f(rgb * a, a); }

fn shapeColor(v: Varying) -> vec4f {
  let s = shapes[v.shape];
  let pixel = local(v.position.xy);
  let gain = max(s.extra.x, 0.0);

  // Kind 6: expanding ring.
  if (s.kind > 5.5 && s.kind < 6.5) {
    let halfW = max(s.pad.y * 0.5, 0.75);
    let d = abs(length(pixel - s.from_) - s.pad.x) - halfW;
    let edge = max(s.extra.y * 0.5, 1.0);
    let core = 1.0 - smoothstep(-0.75 * edge, edge, d);
    let glow = exp(-max(d, 0.0) / max(halfW * 2.4, edge)) * 0.5;
    let a = saturate((core + glow) * s.inner.a);
    return premultiplied(mix(s.inner.rgb, vec3f(1.0), core * 0.45) * gain, a);
  }
  // Kind 7: four-point glowing star.
  if (s.kind > 6.5 && s.kind < 7.5) {
    let q = pixel - s.from_;
    let cr = cos(s.pad.x);
    let sr = sin(s.pad.x);
    let p = vec2f(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.pad.y, 1e-3);
    // Out of focus its rays and its core spread, and thin by as much.
    let w = max(s.extra.y - 1.0, 0.0) * 0.5 / max(s.pad.y, 1e-3);
    let across = 7.0 / (1.0 + 7.0 * w);
    let along = 1.4 / (1.0 + 1.4 * w);
    let round = 6.5 / (1.0 + 4.7 * w * w);
    let spike = max(exp(-abs(p.x) * across) * exp(-abs(p.y) * along), exp(-abs(p.y) * across) * exp(-abs(p.x) * along)) * across * along / 9.8;
    let core = exp(-dot(p, p) * round) * round / 6.5;
    // Gone before the tile ends, or the rays stop in a square.
    let a = saturate((spike * 0.75 + core) * s.inner.a) * (1.0 - smoothstep(0.65, 1.0, length(q) / max(s.radius, 1e-3)));
    return premultiplied(mix(s.inner.rgb, vec3f(1.0), saturate(core * 0.8)) * gain, a);
  }
  // Kind 8: flame sprite.
  if (s.kind > 7.5 && s.kind < 8.5) {
    let q = pixel - s.from_;
    if (s.mid.w > 0.5) {
      let cuv = vec2f((q.x - s.mid.z * q.y) / max(s.mid.x, 1e-4) + 0.5, q.y / max(s.mid.y, 1e-4) + 0.5);
      if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) { return vec4f(0.0); }
      let c = softFlame(cuv, s.extra.y * 0.45 / s.mid.xy, u32(s.pad.y) & 15u);
      return vec4f(c.rgb * s.inner.rgb * s.inner.a * gain, c.a * s.inner.a);
    }
    let cr = cos(s.pad.x);
    let sr = sin(s.pad.x);
    let local = vec2f(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
    let uv = vec2f(local.x / max(s.radius * 1.15, 1e-4) + 0.5, local.y / max(s.radius * 2.1, 1e-4) + 0.5);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4f(0.0); }
    let t = softFlame(uv, s.extra.y * 0.45 / (s.radius * vec2f(1.15, 2.1)), u32(s.pad.y) & 7u);
    if (t.a < 0.002) { return vec4f(0.0); }
    return vec4f(t.rgb * mix(vec3f(1.0), s.inner.rgb, 0.35) * s.inner.a * gain, t.a * s.inner.a);
  }

  // Kinds 0 to 4 and 9: distance fields (solid, radial, profile, night, polygon, polyline, gradient polygon).
  var d: f32;
  let count = u32(s.pad.y);
  let first = u32(s.pad.x);
  if (count > 0u && s.kind > 3.5) {
    let v0 = points[first];
    var nearest = dot(pixel - v0, pixel - v0);
    var winding = 1.0;
    var j = count - 1u;
    for (var i = 0u; i < count; i++) {
      let a = points[first + i];
      let b = points[first + j];
      let e = b - a;
      let w = pixel - a;
      let q = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
      nearest = min(nearest, dot(q, q));
      let c1 = pixel.y >= a.y;
      let c2 = pixel.y < b.y;
      let c3 = e.x * w.y > e.y * w.x;
      if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { winding = -winding; }
      j = i;
    }
    d = winding * sqrt(nearest);
  } else if (count > 0u) {
    d = 1e9;
    for (var i = 0u; i + 1u < count; i++) { d = min(d, segmentDist(pixel, points[first + i], points[first + i + 1u])); }
  } else {
    d = segmentDist(pixel, s.from_, s.to);
  }

  if (s.kind > 8.5) {
    // Gradient polygon: a four-stop profile along the ramp axis stored after the outline.
    let cov = edgeCover(-d, s.extra.y);
    if (cov <= 0.0) { return vec4f(0.0); }
    let ra = points[first + count];
    let rb = points[first + count + 1u];
    let radial = points[first + count + 2u].x > 0.5;
    let ab = rb - ra;
    var t = dot(pixel - ra, ab) / max(dot(ab, ab), 1e-6);
    if (radial) { t = length(pixel - ra) / max(length(ab), 1e-4); }
    t = clamp(t, 0.0, 1.0);
    return premultiplied(s.inner.rgb * gain, profile(t, s.inner.a, s.mid) * cov);
  }
  // One quad of a longer line: pixels nearer to the neighbouring quad's segment are that quad's to draw.
  let links = u32(s.extra.w);
  if (s.kind < 3.5 && count > 0u && links > 0u) {
    if (d > s.radius + select(0.5, max(s.extra.y, 1.0) * 0.5, s.kind < 0.5)) { return vec4f(0.0); }
    let last = first + count - 1u;
    if ((links & 1u) != 0u) {
      if (segmentDist(pixel, points[first - 1u], points[first]) <= d + 0.01 && !pastJoint(pixel, points[first - 1u], points[first], points[first + 1u])) { return vec4f(0.0); }
    }
    if ((links & 2u) != 0u) {
      if (segmentDist(pixel, points[last], points[last + 1u]) <= d + 0.01 && pastJoint(pixel, points[last - 1u], points[last], points[last + 1u])) { return vec4f(0.0); }
    }
  }
  if (s.kind > 3.5 || s.kind < 0.5) {
    let cov = edgeCover(select(0.0, s.radius, s.kind < 0.5) - d, s.extra.y);
    if (cov <= 0.0) { return vec4f(0.0); }
    var lit = s.inner.rgb;
    if (s.extra.z > 0.5 && lights.count > 0u) {
      let q = pixel - (s.from_ + s.to) * 0.5;
      let reach = max(length(s.to - s.from_) * 0.5 + s.radius, 1.0);
      lit += dynamicLights(pixel, normalize(vec3f(q / reach, 0.75)), 0.6) * 0.7;
    }
    return premultiplied(lit * gain, s.inner.a * cov);
  }
  if (d >= s.radius) { return vec4f(0.0); }
  let t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
  if (s.kind > 2.5) {
    let s0 = s.mid.w;
    var a: f32;
    if (t < s0) { a = s.inner.a; }
    else if (t < 0.42) { a = mix(s.inner.a, s.mid.x, (t - s0) / (0.42 - s0)); }
    else if (t < 0.72) { a = mix(s.mid.x, s.mid.y, (t - 0.42) / 0.30); }
    else { a = mix(s.mid.y, s.mid.z, (t - 0.72) / 0.28); }
    return premultiplied(s.inner.rgb * gain, a);
  }
  if (s.kind > 1.5) {
    var a = profile(t, s.inner.a, s.mid);
    if (t >= s.mid.z) { a = s.mid.w * easeOut((t - s.mid.z) / max(1.0 - s.mid.z, 1e-4)); }
    return premultiplied(s.inner.rgb * gain, a);
  }
  var c: vec4f;
  if (t < 0.48) { c = mix(s.inner, s.mid, t / 0.48); }
  else { c = vec4f(s.mid.rgb, s.mid.a * easeOut((t - 0.48) / 0.52)); }
  return premultiplied(c.rgb * gain, c.a);
}

// The last stretch of a glow, 1 to 0, arriving level: a straight ramp ends in a corner, which reads as the rim of a disc.
fn easeOut(u: f32) -> f32 { return (1.0 - u) * (1.0 - u); }

// Alpha through two movable stops (`mid` = position, alpha, position, alpha), ending at zero.
fn profile(t: f32, a0: f32, mid: vec4f) -> f32 {
  if (t < mid.x) { return mix(a0, mid.y, t / max(mid.x, 1e-4)); }
  if (t < mid.z) { return mix(mid.y, mid.w, (t - mid.x) / max(mid.z - mid.x, 1e-4)); }
  return mix(mid.w, 0.0, (t - mid.z) / max(1.0 - mid.z, 1e-4));
}

@fragment
fn puffMain(v: Varying) -> @location(0) vec4f { return puffColor(v) * sceneCut(v.position.xy, scene); }
@fragment
fn shapeMain(v: Varying) -> @location(0) vec4f { return shapeColor(v) * sceneCut(v.position.xy, scene); }
