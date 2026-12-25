// Kinds 15 and 16: blades and chains. Ported from figures.wgsl.
#ifdef STAGE_FRAGMENT
float bladeProfile(float u, float form) {
  if (form < 0.5) { return 1.5 * pow(max(u, 0.0), 0.7) * sqrt(max(0.0, 1.0 - pow(max(u, 0.0), 3.5))); }
  if (form < 1.5) { return pow(max(0.0, sin(3.14159265 * pow(max(u, 0.0), 0.78))), 1.15); }
  if (form < 2.5) { return (0.12 + 0.88 * ramp(0.02, 0.28, u)) * sqrt(max(0.0, 1.0 - pow(max(u, 0.0), 7.0))); }
  return u;
}

vec4 bladeColor(int idx) {
  Shape s = fetchShape(idx);
  vec2 pixel = localPos(gl_FragCoord.xy);
  float form = s.pad.y;
  float unit = max(s.extra.w, 0.5);
  float hw = max(s.radius, 0.5);
  vec2 along = s.to - s.from_;
  float len = max(length(along), 1e-3);
  along /= len;
  vec2 across = vec2(-along.y, along.x);
  vec2 q = pixel - s.from_;
  float x = dot(q, along);
  float u = sat(x / len);
  float off = dot(q, across) - 4.0 * s.pad.x * u * (1.0 - u);
  float side = abs(off);
  float breadth;
  float d;
  if (form > 3.5) {
    breadth = hw * 0.16 * (1.0 - 0.75 * u);
    d = max(side - breadth, max(-x, x - len));
    for (int i = 0; i < 4; i++) {
      float at = 0.3 + 0.18 * float(i);
      float reach = hw * (1.0 - 0.75 * abs(at - 0.48) / 0.52);
      vec2 root = vec2(at * len, 0.0);
      d = min(d, segmentDist(vec2(x, side), root, root + vec2(0.58, 1.0) * reach) - hw * 0.075);
    }
    breadth = hw * 0.16;
  } else {
    breadth = max(hw * bladeProfile(u, form), 1e-3);
    float ends = max(-x, x - len);
    if (form > 2.5) { ends = max(length(q) - len, -x); }
    d = max(side - breadth, ends);
  }
  float blur = s.mid.a;
  float fine1 = max(fwidth(d), 1e-3);
  float cover = (blur > 0.001) ? edgeCover(-d, max(fine1, 1.0) + blur * 2.0) : sat(0.5 - d / fine1);
  float shade = 0.0;
  if (s.extra.z <= 0.5) { shade = 0.32 * exp(-max(d, 0.0) / (1.3 * unit + blur)) * ramp(3.0 * unit + 1.0 + blur * 2.0, 0.0, d); }
  if (cover <= 0.0 && shade < 0.004) { return vec4(0.0); }

  float w = clamp(off / breadth, -1.0, 1.0);
  float aw = abs(w);
  float inside = max(-d, 0.0);
  vec3 col = mix(s.inner.rgb, s.mid.rgb, ramp(0.02, 0.95, u));
  float cup = 0.55;
  float mark = 1.0;
  float glint = 0.0;
  if (form < 0.5) {
    float fine = ramp(3.0, 6.0, hw * 0.3);
    mark = 1.0 - 0.07 * fine * (0.5 + 0.5 * cos(w * 19.0)) * (1.0 - u * 0.7);
    mark *= 1.0 - 0.1 * exp(-side / (hw * 0.05 + 0.4));
  } else if (form < 1.5) {
    float vein = abs(fract(u * 7.0 - aw * 1.1) - 0.5) * len / 7.0;
    mark = 1.0 + 0.16 * exp(-side / (hw * 0.05 + 0.5)) + 0.07 * exp(-vein / (0.6 * unit)) * step(0.05, u);
    cup = 0.4;
  } else if (form < 2.5) {
    float gap = 2.6 * unit;
    float fine = ramp(2.5, 5.0, gap);
    mark = 0.96 + 0.06 * fine * cos((x - side * 1.5) * 6.2832 / gap);
    mark *= (off > 0.0) ? 1.0 : 0.93;
    glint = 0.4 * exp(-side / (hw * 0.05 + 0.35)) * (1.0 - u);
    cup = 0.35;
  } else if (form < 3.5) {
    mark = (off > 0.0) ? 1.06 : 0.84;
    glint = 0.25 * exp(-max(breadth - side, 0.0) / (0.5 * unit)) + 0.18 * exp(-max(len - length(q), 0.0) / (1.2 * unit));
    cup = 0.0;
  } else {
    mark = (off > 0.0) ? 1.1 : 0.82;
    glint = 0.55 * exp(-side / (breadth * 0.35 + 0.3)) + 0.2 * exp(-inside / (0.7 * unit));
    cup = 0.2;
  }
  if (blur > 0.001) {
    mark = mix(mark, 1.0, sat(blur / max(hw, 1.0)));
    glint *= 1.0 / (1.0 + blur / max(unit * 2.0, 1.0));
  }
  vec3 normal = normalize(vec3(across * (w * cup) + along * (u - 0.45) * 0.5, 1.0));
  float key = dot(normal, normalize(vec3(-0.45, -0.65, 0.75)));
  float light = 0.66 + 0.5 * max(key, 0.0);
  if (form <= 2.5) { light *= mix(0.72, 1.0, ramp(0.0, 0.45, u)); }
  light *= mix(0.86, 1.0, sat(s.extra.y));
  float rim = 1.0 - 0.16 * exp(-inside / (0.8 * unit));
  vec3 rgb = col * light * mark * rim;
  vec3 shine = (form > 3.5) ? vec3(1.0) : mix(col, vec3(1.0), 0.6);
  rgb += shine * glint * 0.6;
  rgb += pow(max(key, 0.0), 14.0) * 0.1;
  if (u_lightsMeta.x > 0u) { rgb += col * dynamicLights(pixel, normal, 0.6) * 0.85; }
  float body = cover * ((form > 3.5) ? 0.92 : 1.0) * s.inner.a;
  float under = shade * s.inner.a * (1.0 - body);
  return vec4(rgb * body * max(s.extra.x, 0.0), body + under);
}

vec4 chainColor(int idx) {
  Shape s = fetchShape(idx);
  vec2 pixel = localPos(gl_FragCoord.xy);
  float look = s.extra.y;
  float ends = fract(s.kind);
  bool first = (ends > 0.2 && ends < 0.3) || ends > 0.7;
  bool last = ends > 0.4;
  vec2 along = s.to - s.from_;
  float len = max(length(along), 1e-3);
  along /= len;
  vec2 across = vec2(-along.y, along.x);
  vec2 q = pixel - s.from_;
  float x = dot(q, along);
  float off = dot(q, across);
  float u = sat(x / len);
  float hw = max(mix(s.extra.z, s.extra.w, u), 0.35);
  float d = abs(off) - hw;
  float w = clamp(off / hw, -1.0, 1.0);
  float far = s.mid.a + x;
  vec3 col = mix(s.inner.rgb, s.mid.rgb, u);
  vec3 normal = vec3(across * w * 0.9, sqrt(max(0.0, 1.0 - w * w * 0.81)));
  float mark = 1.0;
  float glint = 0.0;
  if (look > 2.5 && look < 3.8) {
    float wire = hw * 0.3;
    float loopRadius = (look < 3.25) ? (hw - wire) : 0.0;
    float reach = hw * 0.42 + wire;
    vec2 p = vec2(clamp(x, loopRadius - reach, max(len - loopRadius + reach, loopRadius - reach)), 0.0);
    vec2 from_p = vec2(x, off) - p;
    float fpLen = length(from_p);
    float away = fpLen - loopRadius;
    d = abs(away) - wire;
    vec2 side = (fpLen > 1e-4) ? (from_p / fpLen) : vec2(0.0, 1.0);
    float t = clamp(away / wire, -1.0, 1.0);
    normal = normalize(vec3((along * side.x + across * side.y) * t, sqrt(max(0.02, 1.0 - t * t))));
    glint = 0.9 * pow(max(dot(normal, normalize(vec3(-0.4, -0.6, 0.7))), 0.0), 9.0);
    mark = (look < 3.25) ? 1.0 : 0.88;
  } else {
    bool flat_end = look > 1.5 && look < 2.5;
    if (first && x < 0.0) { d = flat_end ? max(d, -x) : (length(q) - hw); }
    if (last && x > len) { d = flat_end ? max(d, x - len - hw * abs(w)) : (length(pixel - s.to) - hw); }
    if (look > 0.5 && look < 1.5) {
      float lay = far / (hw * 1.5) + w * 0.75;
      float strand = abs(fract(lay) - 0.5) * 2.0;
      mark = mix(1.0, 0.68 + 0.42 * sqrt(max(0.0, 1.0 - strand * strand)), ramp(1.2, 2.5, hw));
    } else if (flat_end) {
      float face = dot(along, normalize(vec2(0.8, 0.6)));
      normal = normalize(vec3(along * face * 0.7, 1.0));
      mark = 0.8 + 0.32 * face * face - 0.14 * ramp(0.72, 0.8, abs(w)) * (1.0 - ramp(0.86, 0.94, abs(w)));
      glint = 0.28 * pow(abs(face), 6.0) * exp(-pow(abs((w + 0.25) * 2.2), 2.0));
    } else if (look > 3.5) {
      float fine = ramp(1.5, 4.0, hw);
      float hair = sin(w * 13.0 + sin(far / hw * 1.7) * 1.3) * 0.5 + sin(w * 29.0 - far / hw * 2.3) * 0.5;
      mark = 1.0 + 0.1 * fine * hair;
      d += fine * hw * 0.05 * hair;
    }
  }
  float blur = s.radius;
  if (blur > 0.001) {
    mark = mix(mark, 1.0, sat(blur / max(hw, 1.0)));
    glint *= 1.0 / (1.0 + blur / max(hw, 1.0));
  }
  float fw = fwidth(d);
  float cover = (blur > 0.001) ? edgeCover(-d, max(fw, 1.0) + blur * 2.0) : sat(0.5 - d / max(fw, 1e-3));
  float key = max(dot(normal, normalize(vec3(-0.45, -0.65, 0.75))), 0.0);
  vec3 rgb = col * (0.62 + 0.52 * key) * mark + mix(col, vec3(1.0), 0.7) * glint;
  if (u_lightsMeta.x > 0u) { rgb += col * dynamicLights(pixel, normal, 0.6) * 0.85; }
  float a = cover * s.inner.a;
  return vec4(rgb * max(s.extra.x, 0.0) * a, a);
}

void main() {
#if defined(SHAPE_FAMILY_PUFF)
  vec4 c = puffColor(v_shape);
#elif defined(SHAPE_FAMILY_ELEMENTAL)
  vec4 c = elementalColor(v_shape);
#elif defined(SHAPE_FAMILY_BLADE)
  vec4 c = bladeColor(v_shape);
#elif defined(SHAPE_FAMILY_CHAIN)
  vec4 c = chainColor(v_shape);
#else
  vec4 c = shapeColor(v_shape);
#endif
  fragColor = c * sceneCut(gl_FragCoord.xy);
}
#endif
