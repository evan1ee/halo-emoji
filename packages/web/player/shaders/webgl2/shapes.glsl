// Instanced shapes and particles (kinds 0 to 9). Ported from shapes.wgsl.
struct Shape {
  vec2 from_;
  vec2 to;
  float radius;
  float kind;
  vec2 pad;
  vec4 inner;
  vec4 mid;
  vec4 extra;
};

uniform vec2 u_viewport;
uniform sampler2D u_shapes;
uniform sampler2D u_points;
uniform sampler2DArray u_puffs;
uniform sampler2DArray u_flames;
uniform sampler2DArray u_puffNormals;
uniform sampler2D u_noise;
uniform int u_baseInstance;

Shape fetchShape(int iid) {
  int base = iid * 5;
  vec4 t0 = texelFetch(u_shapes, ivec2(base & 1023, base >> 10), 0);
  int i1 = base + 1;
  vec4 t1 = texelFetch(u_shapes, ivec2(i1 & 1023, i1 >> 10), 0);
  int i2 = base + 2;
  vec4 t2 = texelFetch(u_shapes, ivec2(i2 & 1023, i2 >> 10), 0);
  int i3 = base + 3;
  vec4 t3 = texelFetch(u_shapes, ivec2(i3 & 1023, i3 >> 10), 0);
  int i4 = base + 4;
  vec4 t4 = texelFetch(u_shapes, ivec2(i4 & 1023, i4 >> 10), 0);
  return Shape(t0.xy, t0.zw, t1.x, t1.y, t1.zw, t2, t3, t4);
}

vec2 fetchPoint(int idx) {
  int t = idx >> 1;
  vec4 pair = texelFetch(u_points, ivec2(t & 1023, t >> 10), 0);
  return ((idx & 1) != 0) ? pair.zw : pair.xy;
}

vec2 localPos(vec2 position) { return (position - u_scenePlace.yz) / u_scenePlace.x; }

float segmentDist(vec2 p, vec2 a, vec2 b) {
  vec2 ab = b - a;
  float h = 0.0;
  float len2 = dot(ab, ab);
  if (len2 > 0.0) { h = clamp(dot(p - a, ab) / len2, 0.0, 1.0); }
  return length(p - (a + ab * h));
}

float edgeCover(float inside, float width) {
  if (width <= 1.0) { return clamp(inside + 0.5, 0.0, 1.0); }
  float u = clamp(inside / width + 0.5, 0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

#ifdef STAGE_VERTEX
flat out int v_shape;

vec4 toClip(vec2 corner) {
  return vec4((corner * u_scenePlace.x + u_scenePlace.yz) / u_viewport * 2.0 - 1.0, 0.0, 1.0);
}

void main() {
  int vid = gl_VertexID;
  int iid = u_baseInstance + gl_InstanceID;
  Shape s = fetchShape(iid);

#if defined(SHAPE_FAMILY_BLADE)
  vec2 along = s.to - s.from_;
  float len = max(length(along), 1e-3);
  along /= len;
  vec2 across = vec2(-along.y, along.x);
  float room = 2.0 + 3.0 * s.extra.w + s.mid.a;
  float lo = min(s.pad.x, 0.0) - s.radius - room;
  float hi = max(s.pad.x, 0.0) + s.radius + room;
  vec2 corner = s.from_ + along * (((vid & 1) != 0) ? (len + room) : -room) + across * (((vid & 2) != 0) ? hi : lo);
  gl_Position = toClip(corner);
  v_shape = iid;
#elif defined(SHAPE_FAMILY_CHAIN)
  bool far = (vid & 1) != 0;
  vec2 d = s.to - s.from_;
  float len = length(d);
  if (len > 1e-4) { d /= len; } else { d = vec2(0.0, 1.0); }
  float way = far ? s.pad.y : s.pad.x;
  vec2 along = vec2(cos(way), sin(way));
  vec2 across = vec2(-along.y, along.x);
  float blur = s.radius;
  float reach = ((far ? s.extra.w : s.extra.z) + 1.5 + blur) / max(0.5, dot(across, vec2(-d.y, d.x)));
  float ends = fract(s.kind);
  bool cap = far ? (ends > 0.4) : ((ends > 0.2 && ends < 0.3) || ends > 0.7);
  vec2 corner = (far ? s.to : s.from_) + across * (((vid & 2) != 0) ? reach : -reach);
  if (cap) {
    corner += along * ((far ? s.extra.w : -s.extra.z) + (far ? 1.5 : -1.5) + (far ? blur : -blur));
  }
  gl_Position = toClip(corner);
  v_shape = iid;
#else
  float pad = s.radius + 2.0 + ((s.kind < 0.5) ? max(s.extra.y - 1.0, 0.0) * 0.5 : 0.0);
  vec2 lo = min(s.from_, s.to) - pad;
  vec2 hi = max(s.from_, s.to) + pad;
  vec2 corner = vec2(((vid & 1) != 0) ? hi.x : lo.x, ((vid & 2) != 0) ? hi.y : lo.y);
  if (s.kind < 4.5 || (s.kind > 8.5 && s.kind < 9.5)) {
    int count = int(s.pad.y);
    int first = int(s.pad.x);
    vec2 axis = s.to - s.from_;
    if (count > 1) {
      axis = vec2(0.0);
      for (int i = 0; i + 1 < count; i++) {
        vec2 e = fetchPoint(first + i + 1) - fetchPoint(first + i);
        if (dot(e, e) > dot(axis, axis)) { axis = e; }
      }
    }
    float reach = length(axis);
    if (reach > 1.0) {
      vec2 u = axis / reach;
      vec2 v = vec2(-u.y, u.x);
      vec2 a = vec2(dot(s.from_, u), dot(s.from_, v));
      vec2 b = vec2(dot(s.to, u), dot(s.to, v));
      vec2 tlo = min(a, b);
      vec2 thi = max(a, b);
      if (count > 1) {
        tlo = vec2(1e9);
        thi = vec2(-1e9);
        for (int i = 0; i < count; i++) {
          vec2 pt = fetchPoint(first + i);
          vec2 q = vec2(dot(pt, u), dot(pt, v));
          tlo = min(tlo, q);
          thi = max(thi, q);
        }
      }
      tlo -= vec2(pad);
      thi += vec2(pad);
      vec2 tight = thi - tlo;
      vec2 upright = hi - lo;
      if (tight.x * tight.y < upright.x * upright.y * 0.9) {
        corner = u * (((vid & 1) != 0) ? thi.x : tlo.x) + v * (((vid & 2) != 0) ? thi.y : tlo.y);
      }
    }
    if (s.kind > 8.5 && count == 3) {
      int k = min(vid, 2);
      vec2 p = fetchPoint(first + k);
      vec2 before = p - fetchPoint(first + (k + 2) % 3);
      vec2 after = fetchPoint(first + (k + 1) % 3) - p;
      float turn = before.x * after.y - before.y * after.x;
      if (abs(turn) > 1e-3) {
        float way = (turn > 0.0) ? 1.0 : -1.0;
        vec2 n = way * vec2(before.y, -before.x) / length(before);
        vec2 m = way * vec2(after.y, -after.x) / length(after);
        corner = p + (n + m) * pad / max(1.0 + dot(n, m), 0.02);
      }
    }
  }
  gl_Position = toClip(corner);
  v_shape = iid;
#endif
}
#endif

#ifdef STAGE_FRAGMENT
flat in int v_shape;
out vec4 fragColor;

vec3 dynamicLights(vec2 pixel, vec3 normal, float thickness) {
  vec3 accum = vec3(0.0);
  uint n = min(u_lightsMeta.x, 8u);
  for (uint i = 0u; i < n; i++) {
    accum += evalPointLight(u_lights[i], pixel, normal, thickness);
  }
  return accum;
}

vec4 smoothNoise4(vec2 p) {
  vec2 i = floor(p);
  vec2 f = p - i;
  return textureLod(u_noise, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 64.0, 0.0);
}

bool pastJoint(vec2 p, vec2 a, vec2 j, vec2 b) {
  float before = segmentDist(p, a, j);
  float after = segmentDist(p, j, b);
  if (abs(before - after) > 0.01) { return after < before; }
  vec2 u = j - a;
  vec2 v = b - j;
  return dot(p - j, u / max(length(u), 1e-4) + v / max(length(v), 1e-4)) >= 0.0137;
}

vec4 softFlame(vec2 uv, vec2 reach, float frame) {
  vec4 sum = textureLod(u_flames, vec3(uv, frame), 0.0);
  if (max(reach.x, reach.y) < 0.02) { return sum; }
  for (int i = 0; i < 8; i++) {
    float a = float(i) * 0.785398;
    float k = ((i & 1) == 0) ? 1.0 : 0.6;
    vec2 at = uv + vec2(cos(a), sin(a)) * reach * k;
    if (at.x >= 0.0 && at.x <= 1.0 && at.y >= 0.0 && at.y <= 1.0) {
      sum += textureLod(u_flames, vec3(at, frame), 0.0);
    }
  }
  return sum / 9.0;
}

vec4 premultiplied(vec3 rgb, float a) { return vec4(rgb * a, a); }
float easeOut(float u) { return (1.0 - u) * (1.0 - u); }

float profile(float t, float a0, vec4 mid) {
  if (t < mid.x) { return mix(a0, mid.y, t / max(mid.x, 1e-4)); }
  if (t < mid.z) { return mix(mid.y, mid.w, (t - mid.x) / max(mid.z - mid.x, 1e-4)); }
  return mix(mid.w, 0.0, (t - mid.z) / max(1.0 - mid.z, 1e-4));
}

vec4 puffColor(int idx) {
  Shape s = fetchShape(idx);
  vec2 pixel = localPos(gl_FragCoord.xy);
  float gain = max(s.extra.x, 0.0);
  vec2 q = pixel - s.from_;
  float cr = cos(s.mid.y);
  float sr = sin(s.mid.y);
  vec2 lp = vec2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
  vec2 uv = lp / max(2.0 * s.radius, 1e-4) + 0.5;
  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4(0.0); }
  float wear = s.mid.z;
  vec2 roll = uv + vec2(s.mid.x * 5.3, s.mid.w * 0.17);
  bool simple = s.extra.z > 0.5;
  vec4 broad = smoothNoise4(roll * 2.6);
  vec4 fine = vec4(0.5);
  vec4 n4 = broad * 2.0 - 1.0;
  if (!simple) {
    fine = smoothNoise4((roll + broad.xy * 0.18) * 7.0 + 17.0);
    n4 = (broad * 0.62 + fine.gbra * 0.38) * 2.0 - 1.0;
  }
  vec2 out_ = uv * 2.0 - 1.0;
  uv += n4.xy * (0.09 + 0.12 * wear) * sat(1.15 - dot(out_, out_));
  float layer = floor(s.mid.x + 0.5);
  vec4 t = textureLod(u_puffs, vec3(uv, layer), 0.0);
  t *= ramp(-0.5, 0.15 + 0.75 * wear, t.a + n4.z * (0.5 + 0.4 * wear) - wear * (0.35 + 1.1 * dot(out_, out_)));
  t = min(t * (1.0 + wear * 1.1 * n4.w), vec4(1.0));
  if (!simple) { t = vec4(t.rgb * (1.0 + 0.5 * (fine.a * 1.2 + broad.r * 0.8 - 1.0)), t.a); }
  if (s.extra.w > 0.0) {
    vec2 off = (pixel - s.pad) / s.extra.y;
    t *= s.extra.w * (1.0 - ramp(0.2, 1.0, length(off * vec2(1.0, 3.2)) + 0.25 * n4.z));
  }
  if (t.a < 0.002) { return vec4(0.0); }
  vec3 dyn = vec3(0.0);
  if (u_lightsMeta.x > 0u) {
    vec4 n = textureLod(u_puffNormals, vec3(uv, layer), 0.0);
    vec3 nl = n.rgb * 2.0 - 1.0;
    vec3 world = normalize(vec3(nl.x * cr - nl.y * sr, nl.x * sr + nl.y * cr, max(nl.z, 0.2)));
    dyn = dynamicLights(pixel, world, n.a);
  }
  float pale = dot(s.inner.rgb, vec3(0.2126, 0.7152, 0.0722));
  vec3 body = mix(t.rgb, vec3(t.a), 0.72 * pale * pale);
  vec3 lit = (body + dyn * (0.3 * t.a + 0.8 * t.rgb)) * s.inner.rgb * s.inner.a * gain;
  return vec4(lit, t.a * s.inner.a);
}

vec4 shapeColor(int idx) {
  Shape s = fetchShape(idx);
  vec2 pixel = localPos(gl_FragCoord.xy);
  float gain = max(s.extra.x, 0.0);

  if (s.kind > 5.5 && s.kind < 6.5) {
    float halfW = max(s.pad.y * 0.5, 0.75);
    float d = abs(length(pixel - s.from_) - s.pad.x) - halfW;
    float edge = max(s.extra.y * 0.5, 1.0);
    float core = 1.0 - ramp(-0.75 * edge, edge, d);
    float glow = exp(-max(d, 0.0) / max(halfW * 2.4, edge)) * 0.5;
    float a = sat((core + glow) * s.inner.a);
    return premultiplied(mix(s.inner.rgb, vec3(1.0), core * 0.45) * gain, a);
  }
  if (s.kind > 6.5 && s.kind < 7.5) {
    vec2 q = pixel - s.from_;
    float cr = cos(s.pad.x);
    float sr = sin(s.pad.x);
    vec2 p = vec2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr) / max(s.pad.y, 1e-3);
    float w = max(s.extra.y - 1.0, 0.0) * 0.5 / max(s.pad.y, 1e-3);
    float across = 7.0 / (1.0 + 7.0 * w);
    float along = 1.4 / (1.0 + 1.4 * w);
    float round_ = 6.5 / (1.0 + 4.7 * w * w);
    float spike = max(exp(-abs(p.x) * across) * exp(-abs(p.y) * along), exp(-abs(p.y) * across) * exp(-abs(p.x) * along)) * across * along / 9.8;
    float core = exp(-dot(p, p) * round_) * round_ / 6.5;
    float a = sat((spike * 0.75 + core) * s.inner.a) * (1.0 - ramp(0.65, 1.0, length(q) / max(s.radius, 1e-3)));
    return premultiplied(mix(s.inner.rgb, vec3(1.0), sat(core * 0.8)) * gain, a);
  }
  if (s.kind > 7.5 && s.kind < 8.5) {
    vec2 q = pixel - s.from_;
    if (s.mid.w > 0.5) {
      vec2 cuv = vec2((q.x - s.mid.z * q.y) / max(s.mid.x, 1e-4) + 0.5, q.y / max(s.mid.y, 1e-4) + 0.5);
      if (cuv.x < 0.0 || cuv.x > 1.0 || cuv.y < 0.0 || cuv.y > 1.0) { return vec4(0.0); }
      vec4 c = softFlame(cuv, s.extra.y * 0.45 / s.mid.xy, float(uint(s.pad.y) & 15u));
      return vec4(c.rgb * s.inner.rgb * s.inner.a * gain, c.a * s.inner.a);
    }
    float cr = cos(s.pad.x);
    float sr = sin(s.pad.x);
    vec2 lp = vec2(q.x * cr + q.y * sr, -q.x * sr + q.y * cr);
    vec2 uv = vec2(lp.x / max(s.radius * 1.15, 1e-4) + 0.5, lp.y / max(s.radius * 2.1, 1e-4) + 0.5);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) { return vec4(0.0); }
    vec4 t = softFlame(uv, s.extra.y * 0.45 / (s.radius * vec2(1.15, 2.1)), float(uint(s.pad.y) & 7u));
    if (t.a < 0.002) { return vec4(0.0); }
    return vec4(t.rgb * mix(vec3(1.0), s.inner.rgb, 0.35) * s.inner.a * gain, t.a * s.inner.a);
  }

  float d;
  int count = int(s.pad.y);
  int first = int(s.pad.x);
  if (count > 0 && s.kind > 3.5) {
    vec2 v0 = fetchPoint(first);
    float nearest = dot(pixel - v0, pixel - v0);
    float winding = 1.0;
    int j = count - 1;
    for (int i = 0; i < count; i++) {
      vec2 a = fetchPoint(first + i);
      vec2 b = fetchPoint(first + j);
      vec2 e = b - a;
      vec2 w = pixel - a;
      vec2 q = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
      nearest = min(nearest, dot(q, q));
      bool c1 = pixel.y >= a.y;
      bool c2 = pixel.y < b.y;
      bool c3 = e.x * w.y > e.y * w.x;
      if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) { winding = -winding; }
      j = i;
    }
    d = winding * sqrt(nearest);
  } else if (count > 0) {
    d = 1e9;
    for (int i = 0; i + 1 < count; i++) {
      d = min(d, segmentDist(pixel, fetchPoint(first + i), fetchPoint(first + i + 1)));
    }
  } else {
    d = segmentDist(pixel, s.from_, s.to);
  }

  if (s.kind > 8.5) {
    float cov = edgeCover(-d, s.extra.y);
    if (cov <= 0.0) { return vec4(0.0); }
    vec2 ra = fetchPoint(first + count);
    vec2 rb = fetchPoint(first + count + 1);
    bool radial = fetchPoint(first + count + 2).x > 0.5;
    vec2 ab = rb - ra;
    float t = dot(pixel - ra, ab) / max(dot(ab, ab), 1e-6);
    if (radial) { t = length(pixel - ra) / max(length(ab), 1e-4); }
    t = clamp(t, 0.0, 1.0);
    return premultiplied(s.inner.rgb * gain, profile(t, s.inner.a, s.mid) * cov);
  }
  uint links = uint(s.extra.w);
  if (s.kind < 3.5 && count > 0 && links > 0u) {
    if (d > s.radius + ((s.kind < 0.5) ? max(s.extra.y, 1.0) * 0.5 : 0.5)) { return vec4(0.0); }
    int last = first + count - 1;
    if ((links & 1u) != 0u) {
      if (segmentDist(pixel, fetchPoint(first - 1), fetchPoint(first)) <= d + 0.01 &&
          !pastJoint(pixel, fetchPoint(first - 1), fetchPoint(first), fetchPoint(first + 1))) {
        return vec4(0.0);
      }
    }
    if ((links & 2u) != 0u) {
      if (segmentDist(pixel, fetchPoint(last), fetchPoint(last + 1)) <= d + 0.01 &&
          pastJoint(pixel, fetchPoint(last - 1), fetchPoint(last), fetchPoint(last + 1))) {
        return vec4(0.0);
      }
    }
  }
  if (s.kind > 3.5 || s.kind < 0.5) {
    float cov = edgeCover(((s.kind < 0.5) ? s.radius : 0.0) - d, s.extra.y);
    if (cov <= 0.0) { return vec4(0.0); }
    vec3 lit = s.inner.rgb;
    if (s.extra.z > 0.5 && u_lightsMeta.x > 0u) {
      vec2 q = pixel - (s.from_ + s.to) * 0.5;
      float reach = max(length(s.to - s.from_) * 0.5 + s.radius, 1.0);
      lit += dynamicLights(pixel, normalize(vec3(q / reach, 0.75)), 0.6) * 0.7;
    }
    return premultiplied(lit * gain, s.inner.a * cov);
  }
  if (d >= s.radius) { return vec4(0.0); }
  float t = clamp(d / max(s.radius, 1e-4), 0.0, 1.0);
  if (s.kind > 2.5) {
    float s0 = s.mid.w;
    float a;
    if (t < s0) { a = s.inner.a; }
    else if (t < 0.42) { a = mix(s.inner.a, s.mid.x, (t - s0) / (0.42 - s0)); }
    else if (t < 0.72) { a = mix(s.mid.x, s.mid.y, (t - 0.42) / 0.30); }
    else { a = mix(s.mid.y, s.mid.z, (t - 0.72) / 0.28); }
    return premultiplied(s.inner.rgb * gain, a);
  }
  if (s.kind > 1.5) {
    float a = profile(t, s.inner.a, s.mid);
    if (t >= s.mid.z) { a = s.mid.w * easeOut((t - s.mid.z) / max(1.0 - s.mid.z, 1e-4)); }
    return premultiplied(s.inner.rgb * gain, a);
  }
  vec4 c;
  if (t < 0.48) { c = mix(s.inner, s.mid, t / 0.48); }
  else { c = vec4(s.mid.rgb, s.mid.a * easeOut((t - 0.48) / 0.52)); }
  return premultiplied(c.rgb * gain, c.a);
}
#endif
