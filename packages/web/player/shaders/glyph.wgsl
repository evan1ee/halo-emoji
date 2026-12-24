// Enlarges an emoji's artwork once, with its edges rebuilt. Ported from `haloCompGlyphFragment` in EffectCompositor.metal, which
// explains it; the numbers are the same.
@group(0) @binding(0) var artwork: texture_2d<f32>;
@group(0) @binding(1) var smp: sampler;

const SIDE = 256.0;
const BOX = 160.0 / 0.78;
const REACH = 1.1;
const SPREAD = 0.65;
const SHADING = 0.66;
const EDGE = 0.82;
const ALONG = 1.0;
const FAINT = 0.10;
const STRONG = 0.30;

struct Varying { @builtin(position) position: vec4f, @location(0) uv: vec2f }

@vertex
fn vertexMain(@builtin(vertex_index) vid: u32) -> Varying {
  let uv = vec2f(f32(vid & 1u), f32((vid & 2u) >> 1u));
  return Varying(vec4f(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0), uv);
}

// Reads past the edge are transparent.
fn texel(at: vec2i) -> vec4f {
  let inside = all(at >= vec2i(0)) && all(at < vec2i(i32(SIDE)));
  return select(vec4f(0.0), textureLoad(artwork, clamp(at, vec2i(0), vec2i(i32(SIDE) - 1)), 0), inside);
}

// Catmull-Rom, kept within the four nearest pixels so that no edge rings.
fn cubic(at: vec2f) -> vec4f {
  let s = at - 0.5;
  let f = fract(s);
  let i = vec2i(floor(s));
  let w = array<vec2f, 4>(((-0.5 * f + 1.0) * f - 0.5) * f, (1.5 * f - 2.5) * f * f + 1.0, ((-1.5 * f + 2.0) * f + 0.5) * f, (0.5 * f - 0.5) * f * f);
  var sum = vec4f(0.0);
  var low = vec4f(1.0);
  var high = vec4f(0.0);
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < 4; x++) {
      let c = texel(i + vec2i(x, y) - 1);
      sum += c * w[x].x * w[y].y;
      if ((x == 1 || x == 2) && (y == 1 || y == 2)) { low = min(low, c); high = max(high, c); }
    }
  }
  return clamp(sum, low, high);
}

fn smooth_(at: vec2f) -> vec4f { return textureSampleLevel(artwork, smp, at, 0.0); }

fn rebuilt(at: vec2f, step_: f32) -> vec4f {
  let s = at - 0.5;
  let f = fract(s);
  let u = 1.0 - f;
  let i = vec2i(floor(s));
  let value = array<vec2f, 4>(u * u * u / 6.0, (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0, (3.0 * u * u * u - 6.0 * u * u + 4.0) / 6.0, f * f * f / 6.0);
  let slope = array<vec2f, 4>(-0.5 * u * u, 1.5 * f * f - 2.0 * f, 2.0 * u - 1.5 * u * u, 0.5 * f * f);
  let curve = array<vec2f, 4>(u, 3.0 * f - 2.0, 1.0 - 3.0 * f, f);
  var gx = vec4f(0.0);
  var gy = vec4f(0.0);
  var xx = vec4f(0.0);
  var xy = vec4f(0.0);
  var yy = vec4f(0.0);
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < 4; x++) {
      let c = texel(i + vec2i(x, y) - 1);
      gx += c * slope[x].x * value[y].y;
      gy += c * value[x].x * slope[y].y;
      xx += c * curve[x].x * value[y].y;
      xy += c * slope[x].x * slope[y].y;
      yy += c * value[x].x * curve[y].y;
    }
  }
  // The direction in which the four channels together change most.
  let a = dot(gx, gx);
  let b = dot(gx, gy);
  let d = dot(gy, gy);
  let most = 0.5 * (a + d + sqrt((a - d) * (a - d) + 4.0 * b * b));
  if (most < 1e-6) { return cubic(at); }
  var n = select(vec2f(b, most - a), vec2f(most - d, b), a > d);
  n /= max(length(n), 1e-9);
  let g = gx * n.x + gy * n.y;
  let h = xx * n.x * n.x + 2.0 * xy * n.x * n.y + yy * n.y * n.y;
  let away = -SPREAD * dot(g, h) / max(dot(g, g), 1e-9);
  if (abs(away) >= REACH) { return cubic(at); }
  let wanted = REACH * clamp(away / (0.5 * step_), -1.0, 1.0);
  let middle = (at - n * away) / SIDE;
  let one = n / SIDE;
  let near_ = length(smooth_(middle + one) - smooth_(middle - one));
  let far_ = length(smooth_(middle + 2.0 * one) - smooth_(middle - 2.0 * one));
  let sure = smoothstep(FAINT, STRONG, sqrt(most)) * smoothstep(SHADING, EDGE, near_ / max(far_, 1e-4));
  let to = at + n * (wanted - away) * sure;
  let along = vec2f(-n.y, n.x) * ALONG * sure;
  return 0.25 * (cubic(to - along) + 2.0 * cubic(to) + cubic(to + along));
}

@fragment
fn enlarge(v: Varying) -> @location(0) vec4f {
  return rebuilt((v.uv - 0.5) * BOX + 0.5 * SIDE, dpdx(v.uv.x) * BOX);
}

// The mean of the four pixels each one covers, for the smaller copies.
@fragment
fn halve(v: Varying) -> @location(0) vec4f { return textureSampleLevel(artwork, smp, v.uv, 0.0); }
