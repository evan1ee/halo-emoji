// Enlarges an emoji's artwork once, with its edges rebuilt. Ported from glyph.wgsl.
const float SIDE = 256.0;
const float BOX = 160.0 / 0.78;
const float REACH = 1.1;
const float SPREAD = 0.65;
const float SHADING = 0.66;
const float EDGE = 0.82;
const float ALONG = 1.0;
const float FAINT = 0.10;
const float STRONG = 0.30;

#ifdef STAGE_VERTEX
out vec2 v_uv;
void main() {
  vec2 uv = vec2(float(gl_VertexID & 1), float((gl_VertexID & 2) >> 1));
  gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0);
  v_uv = uv;
}
#endif

#ifdef STAGE_FRAGMENT
uniform sampler2D u_artwork;
in vec2 v_uv;
out vec4 fragColor;

vec4 texel(ivec2 at) {
  bool inside = at.x >= 0 && at.y >= 0 && at.x < int(SIDE) && at.y < int(SIDE);
  if (!inside) { return vec4(0.0); }
  return texelFetch(u_artwork, clamp(at, ivec2(0), ivec2(int(SIDE) - 1)), 0);
}

vec4 cubic(vec2 at) {
  vec2 s = at - 0.5;
  vec2 f = fract(s);
  ivec2 i = ivec2(floor(s));
  vec2 w0 = ((-0.5 * f + 1.0) * f - 0.5) * f;
  vec2 w1 = (1.5 * f - 2.5) * f * f + 1.0;
  vec2 w2 = ((-1.5 * f + 2.0) * f + 0.5) * f;
  vec2 w3 = (0.5 * f - 0.5) * f * f;
  vec2 w[4] = vec2[4](w0, w1, w2, w3);
  vec4 sum = vec4(0.0);
  vec4 low = vec4(1.0);
  vec4 high = vec4(0.0);
  for (int y = 0; y < 4; y++) {
    for (int x = 0; x < 4; x++) {
      vec4 c = texel(i + ivec2(x, y) - 1);
      sum += c * w[x].x * w[y].y;
      if ((x == 1 || x == 2) && (y == 1 || y == 2)) {
        low = min(low, c);
        high = max(high, c);
      }
    }
  }
  return clamp(sum, low, high);
}

vec4 smooth_(vec2 at) { return textureLod(u_artwork, at, 0.0); }

vec4 rebuilt(vec2 at, float step_) {
  vec2 s = at - 0.5;
  vec2 f = fract(s);
  vec2 u = 1.0 - f;
  ivec2 i = ivec2(floor(s));
  vec2 value[4] = vec2[4](
    u * u * u / 6.0,
    (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0,
    (3.0 * u * u * u - 6.0 * u * u + 4.0) / 6.0,
    f * f * f / 6.0
  );
  vec2 slope[4] = vec2[4](
    -0.5 * u * u,
    1.5 * f * f - 2.0 * f,
    2.0 * u - 1.5 * u * u,
    0.5 * f * f
  );
  vec2 curve[4] = vec2[4](u, 3.0 * f - 2.0, 1.0 - 3.0 * f, f);
  vec4 gx = vec4(0.0);
  vec4 gy = vec4(0.0);
  vec4 xx = vec4(0.0);
  vec4 xy = vec4(0.0);
  vec4 yy = vec4(0.0);
  for (int y = 0; y < 4; y++) {
    for (int x = 0; x < 4; x++) {
      vec4 c = texel(i + ivec2(x, y) - 1);
      gx += c * slope[x].x * value[y].y;
      gy += c * value[x].x * slope[y].y;
      xx += c * curve[x].x * value[y].y;
      xy += c * slope[x].x * slope[y].y;
      yy += c * value[x].x * curve[y].y;
    }
  }
  float a = dot(gx, gx);
  float b = dot(gx, gy);
  float d = dot(gy, gy);
  float most = 0.5 * (a + d + sqrt((a - d) * (a - d) + 4.0 * b * b));
  if (most < 1e-6) { return cubic(at); }
  vec2 n = (a > d) ? vec2(most - d, b) : vec2(b, most - a);
  n /= max(length(n), 1e-9);
  vec4 g = gx * n.x + gy * n.y;
  vec4 h = xx * n.x * n.x + 2.0 * xy * n.x * n.y + yy * n.y * n.y;
  float away = -SPREAD * dot(g, h) / max(dot(g, g), 1e-9);
  if (abs(away) >= REACH) { return cubic(at); }
  float wanted = REACH * clamp(away / (0.5 * step_), -1.0, 1.0);
  vec2 middle = (at - n * away) / SIDE;
  vec2 one = n / SIDE;
  float near_ = length(smooth_(middle + one) - smooth_(middle - one));
  float far_ = length(smooth_(middle + 2.0 * one) - smooth_(middle - 2.0 * one));
  float t1 = clamp((sqrt(most) - FAINT) / (STRONG - FAINT), 0.0, 1.0);
  float t2 = clamp((near_ / max(far_, 1e-4) - SHADING) / (EDGE - SHADING), 0.0, 1.0);
  float sure = (t1 * t1 * (3.0 - 2.0 * t1)) * (t2 * t2 * (3.0 - 2.0 * t2));
  vec2 to = at + n * (wanted - away) * sure;
  vec2 along = vec2(-n.y, n.x) * ALONG * sure;
  return 0.25 * (cubic(to - along) + 2.0 * cubic(to) + cubic(to + along));
}

void main() {
#ifdef GLYPH_HALVE
  fragColor = textureLod(u_artwork, v_uv, 0.0);
#else
  fragColor = rebuilt((v_uv - 0.5) * BOX + 0.5 * SIDE, dFdx(v_uv.x) * BOX);
#endif
}
#endif
