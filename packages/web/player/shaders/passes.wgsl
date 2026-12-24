// Fullscreen passes: generators, distortion, colour, bloom and tone map. Ported from EffectCompositor.metal.
struct Pass {
  viewport: vec2f, center: vec2f,
  kind: f32, radius: f32, strength: f32, width: f32, time: f32, seed: f32, scale: f32, pad0: f32,
  colorA: vec4f, colorB: vec4f,
}
struct Batch { count: u32, pad0: u32, pad1: u32, pad2: u32, passes: array<Pass, 8> }
struct Post {
  texelSize: vec2f, offset: f32, threshold: f32, bloomStrength: f32, exposure: f32, camZoom: f32, camRoll: f32,
  camPan: vec2f, chromaAberration: f32, pad1: f32,
}

@group(0) @binding(0) var<uniform> one: Pass;
@group(0) @binding(1) var<uniform> batch: Batch;
@group(0) @binding(2) var<uniform> post: Post;
@group(0) @binding(3) var src: texture_2d<f32>;
@group(0) @binding(4) var other: texture_2d<f32>;
@group(0) @binding(5) var noiseTex: texture_2d<f32>;
@group(0) @binding(6) var smp: sampler;
@group(0) @binding(7) var wrap: sampler;

struct Varying { @builtin(position) position: vec4f, @location(0) uv: vec2f }

@vertex
fn vertexMain(@builtin(vertex_index) vid: u32) -> Varying {
  let uv = vec2f(f32(vid & 1u), f32((vid & 2u) >> 1u));
  var out: Varying;
  out.position = vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
  out.uv = uv;
  return out;
}

fn noise3(p: vec3f, seed: f32) -> f32 {
  let q = p + vec3f(seed * 0.37, seed * 0.71, seed * 0.19);
  let i = floor(q);
  var f = q - i;
  f = f * f * (3.0 - 2.0 * f);
  let uv = (i.xy + vec2f(37.0, 17.0) * i.z + f.xy + 0.5) / 64.0;
  let rg = textureSampleLevel(noiseTex, wrap, uv, 0.0).rg;
  return mix(rg.x, rg.y, f.z) * 2.0 - 1.0;
}

fn fbm(p: vec3f, seed: f32) -> f32 {
  return 0.5714286 * noise3(p, seed) + 0.2857143 * noise3(p * 2.03 + 11.3, seed + 1.0) + 0.1428571 * noise3(p * 4.07 + 23.7, seed + 2.0);
}

// Generators: 0 fog, 1 ring, 2 sky.
@fragment
fn generate(v: Varying) -> @location(0) vec4f {
  let u = one;
  let pos = v.uv * u.viewport;
  if (u.kind < 0.5) {
    let cell = max(u.width, 1.0);
    var n = fbm(vec3f(pos / cell, u.time * 0.25), u.seed) * 0.5 + 0.5;
    n += 0.35 * fbm(vec3f(pos / (cell * 0.45) + 31.0, u.time * 0.4), u.seed);
    var edge = 1.0;
    if (u.radius > 0.0) { edge = smoothstep(u.radius, u.radius * 0.35, length(pos - u.center)); }
    let alpha = saturate((n - 0.35) * 1.6) * u.strength * edge * u.colorA.a;
    return vec4f(u.colorA.rgb * alpha, alpha);
  }
  if (u.kind < 1.5) {
    let d = abs(length(pos - u.center) - u.radius) - u.width * 0.5;
    let core = 1.0 - smoothstep(-1.0, 1.0, d);
    let glow = exp(-max(d, 0.0) / max(u.width * 1.5, 1.0)) * 0.6;
    let angle = atan2(pos.y - u.center.y, pos.x - u.center.x);
    let flicker = 0.75 + 0.25 * noise3(vec3f(angle * 3.0, u.time * 3.0, 0.0), u.seed);
    let alpha = saturate((core + glow) * u.strength * flicker) * u.colorA.a;
    let rgb = mix(u.colorA.rgb, vec3f(1.0), core * 0.6) * (1.0 + core * 1.4);
    return vec4f(rgb * alpha, alpha);
  }
  let c = mix(u.colorA, u.colorB, saturate(v.uv.y));
  let alpha = c.a * u.strength;
  return vec4f(c.rgb * alpha, alpha);
}

// Distortions, batched: 0 swirl, 1 lens, 2 shockwave, 3 ripple, 4 shimmer.
@fragment
fn distort(v: Varying) -> @location(0) vec4f {
  let viewport = batch.passes[0].viewport;
  var at = v.uv * viewport;
  for (var i = 0u; i < min(batch.count, 8u); i++) {
    let u = batch.passes[i];
    let d = at - u.center;
    let dist = length(d);
    var dir = vec2f(0.0);
    if (dist > 1e-3) { dir = d / dist; }
    if (u.kind < 0.5) {
      if (dist < u.radius && u.radius > 0.0) {
        let k = 1.0 - dist / u.radius;
        let a = u.strength * 3.14159265 * k * k;
        let c = cos(a);
        let s = sin(a);
        at = u.center + vec2f(d.x * c - d.y * s, d.x * s + d.y * c);
      }
    } else if (u.kind < 1.5) {
      let einstein = u.radius * sqrt(max(u.strength, 0.0));
      at = u.center + dir * (dist - einstein * einstein / max(dist, 1.0));
    } else if (u.kind < 2.5) {
      let x = (dist - u.radius) / max(u.width, 1.0);
      at -= dir * exp(-x * x) * x * u.strength * u.width;
    } else if (u.kind < 3.5) {
      let phase = (dist - u.time * u.width * 2.0) / max(u.width, 1.0) * 6.2831853;
      at += dir * sin(phase) * u.strength * u.scale * exp(-dist / max(u.radius, 1.0));
    } else {
      var mask = 1.0;
      if (u.radius > 0.0) { mask = smoothstep(u.radius, u.radius * 0.5, dist); }
      let q = at / max(u.width, 1.0);
      let nv = vec2f(fbm(vec3f(q, u.time * 2.0), u.seed), fbm(vec3f(q + 17.0, u.time * 2.0), u.seed));
      at += nv * u.strength * u.scale * mask;
    }
  }
  return textureSampleLevel(src, smp, at / viewport, 0.0);
}

// Colour: 0 tint, 1 dissolve, 2 grade.
@fragment
fn color(v: Varying) -> @location(0) vec4f {
  let u = one;
  let col = textureSampleLevel(src, smp, v.uv, 0.0);
  if (u.kind < 0.5) { return vec4f(mix(col.rgb, u.colorA.rgb * col.a, saturate(u.strength)), col.a); }
  if (u.kind > 1.5) {
    let w = vec3f(0.2126, 0.7152, 0.0722);
    let luma = dot(col.rgb, w);
    let graded = u.colorA.rgb * (luma / max(dot(u.colorA.rgb, w), 1e-3));
    return vec4f(mix(col.rgb, min(graded, vec3f(max(col.a, luma))), saturate(u.strength)), col.a);
  }
  let edge = fbm(vec3f(v.uv * u.viewport / max(u.width, 1.0), 0.0), u.seed) * 0.5 + 0.5 - u.strength;
  if (edge < 0.0) { return vec4f(0.0); }
  let rim = 1.0 - smoothstep(0.0, 0.06, edge);
  return vec4f(col.rgb + u.colorA.rgb * rim * 1.8 * col.a, col.a);
}

@fragment
fn bloomExtract(v: Varying) -> @location(0) vec4f {
  let c = textureSampleLevel(src, smp, v.uv, 0.0);
  let peak = max(c.r, max(c.g, c.b));
  let knee = 0.25;
  var soft = clamp(peak - post.threshold + knee, 0.0, 2.0 * knee);
  soft = (soft * soft) / max(4.0 * knee, 1e-4);
  let contrib = max(soft, peak - post.threshold) / max(peak, 1e-4);
  return vec4f(c.rgb * max(contrib, 0.0), 0.0);
}

fn tap(uv: vec2f, x: f32, y: f32) -> vec4f { return textureSampleLevel(src, smp, uv + vec2f(x, y), 0.0); }

// One step down the bloom chain, to half the size: 13 taps in five overlapping boxes.
@fragment
fn bloomDown(v: Varying) -> @location(0) vec4f {
  let o = post.texelSize;
  let near_ = tap(v.uv, -o.x, -o.y) + tap(v.uv, o.x, -o.y) + tap(v.uv, -o.x, o.y) + tap(v.uv, o.x, o.y);
  let f = o * 2.0;
  let corners = tap(v.uv, -f.x, -f.y) + tap(v.uv, f.x, -f.y) + tap(v.uv, -f.x, f.y) + tap(v.uv, f.x, f.y);
  let sides = tap(v.uv, -f.x, 0.0) + tap(v.uv, f.x, 0.0) + tap(v.uv, 0.0, -f.y) + tap(v.uv, 0.0, f.y);
  return tap(v.uv, 0.0, 0.0) * 0.125 + near_ * 0.125 + corners * 0.03125 + sides * 0.0625;
}

// One step back up, over the next larger level: a 3 x 3 tent. `bloomStrength` is this level's share.
@fragment
fn bloomUp(v: Varying) -> @location(0) vec4f {
  let o = post.texelSize * post.offset;
  let corners = tap(v.uv, -o.x, -o.y) + tap(v.uv, o.x, -o.y) + tap(v.uv, -o.x, o.y) + tap(v.uv, o.x, o.y);
  let sides = tap(v.uv, -o.x, 0.0) + tap(v.uv, o.x, 0.0) + tap(v.uv, 0.0, -o.y) + tap(v.uv, 0.0, o.y);
  return (tap(v.uv, 0.0, 0.0) * 4.0 + corners + sides * 2.0) / 16.0 * post.bloomStrength;
}

// Brighter than the screen, brought under white with its colour: `rolledHighlights` in EffectCompositor.metal, which explains it.
const KNEE = 0.85;
const KEEP = 0.6;
fn highlightRoll(light: vec3f) -> vec3f {
  let x = clamp(light, vec3f(0.0), vec3f(4096.0));
  let top = max(x.r, max(x.g, x.b));
  let low = min(x.r, min(x.g, x.b));
  if (top <= KNEE) { return x; }
  let room = 1.0 - KNEE;
  let heat = top - KNEE;
  let over = max(x - KNEE, vec3f(0.0));
  let rolled = min(x, vec3f(KNEE)) + room * over / (over + room);
  let kept = (KNEE + room * heat / (heat + room)) * pow(x / top, vec3f(1.0 / (1.0 + log(1.0 + heat * heat / (heat + 0.3)))));
  let weak = 1.0 - (x - low) / max(top - low, 1e-4);
  return mix(rolled, kept, KEEP * weak * weak);
}

// Under half a step of 8-bit colour, against bands in slow gradients: `ditherStep` in EffectCompositor.metal.
fn ditherStep(pixel: vec2f) -> f32 {
  return (fract(52.9829189 * fract(dot(floor(pixel), vec2f(0.06711056, 0.00583715)))) - 0.5) * 0.998 / 255.0;
}

// `smp` mirrors here: past its edge a shaken or pulled-back camera sees the stage run on.
fn scene(uv: vec2f) -> vec4f { return textureSampleLevel(src, smp, uv, 0.0); }

// Camera (zoom, roll, pan, colour fringe), bloom added, highlights rolled off.
@fragment
fn toneMap(v: Varying) -> @location(0) vec4f {
  let cr = cos(-post.camRoll);
  let sr = sin(-post.camRoll);
  // Roll in pixels, not in UV, so a tall stage turns instead of shearing.
  let px = (v.uv - 0.5) / post.texelSize;
  let cam = vec2f(px.x * cr - px.y * sr, px.x * sr + px.y * cr) * post.texelSize / max(post.camZoom, 0.25) + 0.5 + post.camPan;
  let s = scene(cam);
  var bloom = vec3f(0.0);
  if (post.bloomStrength > 0.001) { bloom = textureSampleLevel(other, smp, cam, 0.0).rgb * post.bloomStrength; }
  var mapped = highlightRoll(s.rgb * post.exposure + bloom);
  if (post.chromaAberration > 0.0005) {
    // Fringes come after the roll-off, so a white bolt is white with coloured edges.
    let dir = (cam - 0.5) * post.chromaAberration * 0.025;
    mapped.r = highlightRoll(scene(cam + dir).rgb * post.exposure + bloom).r;
    mapped.b = highlightRoll(scene(cam - dir).rgb * post.exposure + bloom).b;
  }
  let bloomAlpha = saturate(max(bloom.r, max(bloom.g, bloom.b)) * 0.65);
  return saturate(vec4f(mapped, saturate(max(s.a, bloomAlpha))) + ditherStep(v.position.xy));
}
