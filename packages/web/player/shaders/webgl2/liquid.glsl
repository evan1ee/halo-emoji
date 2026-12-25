// `visual.liquid`: the surface and drops as one distance field over the picture so far. Ported from liquid.wgsl.
layout(std140) uniform LiquidBlock {
  vec4 u_viewportSpan; // xy = viewport, zw = span
  vec4 u_countsJoin;   // xy = counts, zw = join
  vec4 u_look;
  vec4 u_body;
  vec4 u_edge;
};

#ifdef STAGE_VERTEX
void main() {
  int vid = gl_VertexID;
  gl_Position = vec4(((vid & 1) != 0) ? 3.0 : -1.0, ((vid & 2) != 0) ? 3.0 : -1.0, 0.0, 1.0);
}
#endif

#ifdef STAGE_FRAGMENT
uniform sampler2D u_tops;
uniform sampler2D u_drops;
uniform sampler2D u_behind;
out vec4 fragColor;

vec3 liquidDrop(vec2 p, vec2 a, vec2 b, float r) {
  vec2 e = b - a;
  vec2 w = p - a;
  float h = sat(dot(w, e) / max(dot(e, e), 1e-4));
  vec2 q = w - e * h;
  float len = max(length(q), 1e-4);
  return vec3(len - r * (1.0 - 0.66 * h), q / len);
}

float edgeCover(float inside, float width) {
  if (width <= 1.0) { return clamp(inside + 0.5, 0.0, 1.0); }
  float u = clamp(inside / width + 0.5, 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

float fetchTop(int i) { return texelFetch(u_tops, ivec2(i, 0), 0).r; }
vec4 fetchDrop(int i) { return texelFetch(u_drops, ivec2(i, 0), 0); }

void main() {
  vec2 viewport = u_viewportSpan.xy;
  vec2 span = u_viewportSpan.zw;
  vec2 counts = u_countsJoin.xy;
  vec2 join = u_countsJoin.zw;
  vec2 p = gl_FragCoord.xy;
  float px = join.y;
  float k = join.x;
  bool bends = u_look.z > 0.5;
  float kept = sceneCut(p);
  vec4 under = vec4(0.0);
  if (bends) {
    ivec2 ip = ivec2(clamp(p, vec2(0.0), viewport - 1.0));
    under = texelFetch(u_behind, ip, 0);
  }
  if (kept < 0.002) {
    fragColor = under;
    return;
  }
  int heights = int(counts.x);
  int count = int(counts.y);

  float nearest = 1e9;
  float pool = 1e9;
  vec2 poolSlope = vec2(0.0, -1.0);
  if (heights > 1) {
    float s = clamp((p.x - span.x) / max(span.y - span.x, 1.0), 0.0, 1.0) * float(heights - 1);
    int i = min(int(s), heights - 2);
    float ti = fetchTop(i);
    float ti1 = fetchTop(i + 1);
    float y = mix(ti, ti1, s - float(i));
    float before = ti - fetchTop(max(i, 1) - 1);
    float here = ti1 - ti;
    float after = fetchTop(min(i + 2, heights - 1)) - ti1;
    float f = s - float(i);
    float spacing = (span.y - span.x) / float(heights - 1);
    float slope = (f < 0.5)
      ? mix((before + here) * 0.5, here, f * 2.0)
      : mix(here, (here + after) * 0.5, f * 2.0 - 1.0);
    slope /= spacing;
    float turn = 1.0 / sqrt(1.0 + slope * slope);
    pool = (y - p.y) * mix(turn, 1.0, sat((p.y - y) / (36.0 * px)));
    poolSlope = vec2(slope, -1.0) * turn;
    float side = max(span.x - p.x, p.x - span.y);
    if (side > pool) {
      pool = side;
      poolSlope = vec2((p.x < span.x) ? -1.0 : 1.0, 0.0);
    }
    nearest = pool;
  }
  vec3 parts[24];
  int near = 0;
  float dropLimit = (count > 0) ? (fetchDrop(1).x * 3.0 + k * 8.0) : 0.0;
  for (int i = 0; i < 24; i++) {
    if (i >= count || pool <= -dropLimit) { break; }
    vec4 ends = fetchDrop(i * 2);
    vec4 drop = fetchDrop(i * 2 + 1);
    vec2 away = p - ends.xy;
    if (dot(away, away) > drop.y) { continue; }
    parts[near] = liquidDrop(p, ends.xy, ends.zw, drop.x);
    nearest = min(nearest, parts[near].x);
    near++;
  }
  float blur = u_edge.a;
  if (nearest > k * 2.0 + 2.0 + blur) {
    fragColor = under;
    return;
  }
  float weight = exp((nearest - pool) / k);
  float sum = weight;
  vec2 slope = poolSlope * weight;
  for (int i = 0; i < 24; i++) {
    if (i >= near) { break; }
    float w = exp((nearest - parts[i].x) / k);
    sum += w;
    slope += parts[i].yz * w;
  }
  float d = nearest - k * log(sum);
  slope /= sum;
  float cover = ((blur > 0.001) ? edgeCover(-d, 1.0 + blur * 2.0) : sat(0.5 - d)) * kept;
  if (cover < 0.002) {
    fragColor = under;
    return;
  }

  float inside = max(0.0, -d);
  float rim = 15.0 * px;
  float bulge = sat(1.0 - inside / rim);
  vec3 n = normalize(vec3(slope * bulge * bulge * 1.5, 1.0));
  float t = u_look.w;
  vec2 g = p / px * 0.030;
  float sway = sin(g.x * 1.3 + sin(g.y * 1.7 + t * 0.9) * 1.3 + t * 0.6) * sin(g.y * 1.1 - sin(g.x * 1.5 - t * 0.7) * 1.2);
  float softDetail = 1.0 / (1.0 + blur / max(4.0 * px, 1.0));
  float caustic = pow(sat(1.0 - abs(sway)), 7.0) * softDetail;

  float deep = 1.0 - exp(-inside / (70.0 * px));
  vec3 body = mix(mix(u_body.rgb, u_edge.rgb, 0.42), u_body.rgb * 0.72, deep);
  body += u_edge.rgb * caustic * 0.20 * (1.0 - deep) * sat(inside / rim);
  float facing = sat(dot(n, normalize(vec3(-0.35, -0.6, 0.72))));
  body *= 0.72 + 0.42 * facing;
  vec3 lit = vec3(0.0);
  uint lc = min(u_lightsMeta.x, 8u);
  for (uint i = 0u; i < lc; i++) { lit += evalPointLight(u_lights[i], p, n, 0.5); }
  body += lit * (0.25 + 0.5 * u_body.rgb);

  float line = ramp(0.0, 1.2 * px, inside) * (1.0 - ramp(1.2 * px, 4.2 * px, inside));
  float up = sat(-n.y * 0.9 + 0.35);
  vec3 shine = u_edge.rgb * line * (0.35 + 0.75 * up);
  float spec = pow(sat(dot(n, normalize(vec3(-0.42, -0.62, 0.66)))), 42.0) * softDetail;
  shine += vec3(1.0) * spec * 1.25 * ramp(0.02, 0.2, bulge);

  float opacity = u_look.x * u_body.a;
  float dense = sat(opacity + (1.0 - opacity) * bulge * 0.35);
  vec3 rgb = body * dense + shine;
  float alpha = sat(dense + max(max(shine.r, shine.g), shine.b) * 0.6);
  if (!bends) {
    fragColor = vec4(rgb, alpha) * cover;
    return;
  }
  vec2 bend = -n.xy * u_look.y * 30.0 * px + vec2(sway, -sway) * u_look.y * 1.6 * px * sat(inside / rim);
  vec4 seen = textureLod(u_behind, (p + bend) / viewport, 0.0);
  seen = vec4(seen.rgb * mix(vec3(1.0), u_body.rgb + 0.25, 0.45), seen.a);
  vec4 mixed = vec4(rgb + seen.rgb * (1.0 - dense), alpha + seen.a * (1.0 - alpha));
  fragColor = mix(under, mixed, cover);
}
#endif
