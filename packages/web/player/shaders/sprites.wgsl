// Emoji quads: characters, their shadows and glyph particles. Ported from EffectCompositor.metal.
struct Sprite {
  viewport: vec2f, center: vec2f, size: vec2f, anchor: vec2f, scale: vec2f,
  rotation: f32, opacity: f32,
  tint: vec4f, uvRect: vec4f,
  look0: vec4f, look1: vec4f, look2: vec4f,
  tintColor: vec4f, glowColor: vec4f,
  smear0: vec4f, smear1: vec4f,
  texture_: u32, unlit: u32, pad0: u32, pad1: u32,
}

@group(0) @binding(0) var<storage, read> sprites: array<Sprite>;
@group(0) @binding(1) var<uniform> lights: Lights;
@group(0) @binding(2) var smp: sampler;
@group(0) @binding(3) var<uniform> scene: SceneUniforms;
@group(1) @binding(0) var sprite: texture_2d<f32>;

struct Varying {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
  @location(1) pixel: vec2f,
  @location(2) @interpolate(flat) index: u32,
}

@vertex
fn vertexMain(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varying {
  let u = sprites[iid];
  let m = u.look0.z + u.smear1.w;
  let quad = vec2f(f32(vid & 1u), f32((vid & 2u) >> 1u)) * (1.0 + 2.0 * m) - m;
  // Shear about the glyph's middle, in its own box, before scale and turn.
  var box = (quad - u.anchor) * u.size;
  let mid = (vec2f(0.5) - u.anchor) * u.size;
  let d = box - mid;
  box = mid + vec2f(d.x + u.look0.x * d.y, d.y + u.look0.y * d.x);
  let local = box * u.scale;
  let cr = cos(u.rotation);
  let sr = sin(u.rotation);
  let pixel = u.center + vec2f(local.x * cr - local.y * sr, local.x * sr + local.y * cr);
  var out: Varying;
  out.position = vec4f((pixel * scene.place.x + scene.place.yz) / u.viewport * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0);
  out.uv = mix(u.uvRect.xy, u.uvRect.zw, quad);
  out.pixel = pixel;
  out.index = iid;
  return out;
}

// The level of the picture to read for its size on screen: `drawnGlyph` in EffectCompositor.metal, which explains it.
fn drawnLevel(uv: vec2f) -> f32 {
  let wide = max(length(dpdx(uv)), length(dpdy(uv)));
  let finer = mix(-1.0, -0.5, smoothstep(1.0, 2.0, wide * 160.0 / 0.78));
  return max(log2(max(wide * f32(textureDimensions(sprite).x), 1e-6)) + finer, 0.0);
}

fn drawn(uv: vec2f, level: f32) -> vec4f {
  let size = vec2f(textureDimensions(sprite)) / exp2(level);
  let kept = saturate(min(uv, 1.0 - uv) * size + 0.5);
  return textureSampleLevel(sprite, smp, uv, level) * kept.x * kept.y;
}

// Where in the picture a pixel of the bent glyph comes from: `unflexed` in EffectCompositor.metal, which explains it.
fn unflexed(at: vec2f, curl: f32, bulge: f32) -> vec2f {
  var uv = at;
  if (abs(curl) > 0.002) {
    let radius = 1.0 / abs(curl);
    let side = sign(curl);
    let from_ = vec2f(radius - (uv.x - 0.5) * side, 0.89 - uv.y);
    uv = vec2f(0.5 + side * (radius - length(from_)), 0.89 - radius * atan2(from_.y, from_.x));
  }
  let row = cos(3.14159265 * clamp(uv.y - 0.5, -0.5, 0.5));
  uv.x = 0.5 + (uv.x - 0.5) / (1.0 + 0.35 * bulge * row);
  return uv;
}

// A glyph seen all along its way while the shutter is open: `smearedGlyph` in EffectCompositor.metal, which explains it.
fn smeared(uv: vec2f, way: vec2f, pixels: f32, wide: f32) -> vec4f {
  let width = f32(textureDimensions(sprite).x);
  let reads = i32(clamp(ceil(pixels / 3.0), 4.0, 24.0));
  let usual = log2(max(wide * width, 1e-6)) - 1.0;
  let apart = log2(max(length(way) / f32(reads) * width, 1e-6));
  let level = max(max(usual, apart), 0.0);
  var sum = vec4f(0.0);
  for (var i = 0; i < reads; i++) { sum += drawn(uv + way * ((f32(i) + 0.5) / f32(reads) - 0.5), level); }
  return sum / f32(reads);
}

// The glyph's alpha in one of its smaller copies, fading to nothing past its box as clamp-to-zero does.
fn blurred(uv: vec2f, lod: f32) -> f32 {
  let size = vec2f(textureDimensions(sprite)) / exp2(lod);
  let kept = saturate(min(uv, 1.0 - uv) * size + 0.5);
  return textureSampleLevel(sprite, smp, uv, lod).a * kept.x * kept.y;
}

// An emoji under the lights: an even bounce over its face plus each light's own rim along its outline.
fn emojiLights(pixel: vec2f, normal: vec3f, edge: f32) -> vec3f {
  var accum = vec3f(0.0);
  for (var i = 0u; i < min(lights.count, 8u); i++) {
    let rim = lights.lights[i].rimPad.x / 0.65;
    accum += evalPointLight(lights.lights[i], pixel, normal, 0.7) * (0.22 + edge * 0.75 * rim);
  }
  return accum;
}

fn spriteColor(v: Varying) -> vec4f {
  let u = sprites[v.index];
  var uv = v.uv;
  let finer = drawnLevel(v.uv);
  let wide = max(length(dpdx(v.uv)), length(dpdy(v.uv)));
  let fast = u.smear1.z > 0.0;
  let way = select(vec2f(0.0), u.smear0.xy + u.smear0.zw * v.uv.x + u.smear1.xy * v.uv.y, fast);
  var tex: vec4f;
  var aura = vec4f(0.0);
  if (any(u.look1 != vec4f(0.0)) || any(u.look2 != vec4f(0.0))) {
    let tintK = u.look1.x;
    let glow = u.look1.y;
    let blur = u.look1.z;
    let wave = u.look1.w;
    let melt = u.look2.x;
    if (u.look2.y != 0.0 || u.look2.z != 0.0) { uv = unflexed(uv, u.look2.y, u.look2.z); }
    // Wave: rows slide sideways. Melt: below 35 % each column stretches down by its own amount.
    uv.x -= wave * 0.07 * sin(uv.y * 14.0 + u.look0.w * 9.0);
    if (melt > 0.0) {
      let top = 0.35;
      uv.y -= melt * 0.08;
      let col = floor(saturate(uv.x) * 18.0);
      let h = fract(sin(col * 12.9898) * 43758.5453);
      if (uv.y > top) { uv.y = top + (uv.y - top) / (1.0 + melt * (0.35 + 0.9 * h)); }
    }
    if (blur > 0.0) {
      // Read from a copy about as soft as the reads are far apart: of the crisp picture, each read shows as an outline.
      let r = blur * 0.06;
      let soft = max(log2(0.55 * r * f32(textureDimensions(sprite).x)), 0.0);
      tex = vec4f(0.0);
      for (var i = 0; i < 16; i++) {
        let a = f32(i) * 2.399963;
        let at = vec2f(cos(a), sin(a)) * r * 1.25 * sqrt((f32(i) + 0.5) / 16.0);
        tex += drawn(uv + at + way * ((f32(i * 7 % 16) + 0.5) / 16.0 - 0.5), soft) / 16.0;
      }
    } else if (fast) {
      tex = smeared(uv, way, u.smear1.z, wide);
    } else {
      tex = drawn(uv, finer);
    }
    let reach = 0.06 + glow * 0.16;
    let far = reach + 0.5 * abs(way);
    let near_ = all(uv > -far) && all(uv < 1.0 + far);
    if (glow > 0.0 && near_ && tex.a < 0.9995) {
      // Taps on a sunflower, each reading a small copy of the glyph already blurred to about their spacing.
      let r = 0.05 + glow * 0.17;
      let lod = clamp(log2(r * 0.42 * f32(textureDimensions(sprite).x)), 0.0, 8.0);
      var acc = 0.0;
      var wsum = 0.0;
      for (var i = 0; i < 20; i++) {
        let at = (f32(i) + 0.5) / 20.0;
        let a = f32(i) * 2.399963;
        let w = exp(-1.4 * at);
        let along = way * ((f32(i * 7 % 20) + 0.5) / 20.0 - 0.5);
        acc += blurred(uv + along + vec2f(cos(a), sin(a)) * r * sqrt(at), lod) * w;
        wsum += w;
      }
      let n = acc / wsum;
      let aa = (1.0 - exp(-1.6 * n * n - 1.9 * n)) * min(1.0, glow * 1.3) * u.glowColor.a;
      aura = vec4f(u.glowColor.rgb * aa, aa);
    }
    if (tintK > 0.0) {
      let lum = dot(tex.rgb, vec3f(0.299, 0.587, 0.114));
      tex = vec4f(mix(tex.rgb, u.tintColor.rgb * lum * 1.25, tintK), tex.a);
    }
  } else if (fast) {
    tex = smeared(uv, way, u.smear1.z, wide);
  } else {
    tex = drawn(uv, finer);
  }
  if (tex.a < 0.002 && aura.a < 0.002) { return vec4f(0.0); }
  var rgb = tex.rgb * u.tint.rgb;
  if (lights.count > 0u) {
    // A soft surface normal from the glyph's alpha gradient, for rim and bounce light.
    // Read from a copy whose pixels are half a step wide: on the crisp edge itself the four reads jump, and the rim beads.
    // A fast glyph's outline is read at four moments, each soft enough to reach the next.
    let e = max(0.015, length(way) / 6.0);
    let soft = log2(0.5 * e * f32(textureDimensions(sprite).x));
    var ax = 0.0;
    var ay = 0.0;
    let moments = select(1, 4, fast);
    for (var i = 0; i < moments; i++) {
      let at = uv + way * ((f32(i) + 0.5) / f32(moments) - 0.5);
      ax += blurred(at + vec2f(e, 0.0), soft) - blurred(at - vec2f(e, 0.0), soft);
      ay += blurred(at + vec2f(0.0, e), soft) - blurred(at - vec2f(0.0, e), soft);
    }
    ax /= f32(moments);
    ay /= f32(moments);
    let n = normalize(vec3f(-ax * 2.5, -ay * 2.5, 0.65));
    let edge = saturate(length(vec2f(ax, ay)) * 2.2);
    rgb += emojiLights(v.pixel, n, edge) * tex.a;
  }
  // The aura sits behind the glyph (premultiplied "over").
  return (vec4f(rgb, tex.a) + aura * (1.0 - tex.a)) * u.opacity;
}

@fragment
fn fragmentMain(v: Varying) -> @location(0) vec4f { return spriteColor(v) * sceneCut(v.position.xy, scene); }
