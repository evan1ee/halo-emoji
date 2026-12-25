// Kinds 15 and 16: blades (petals, leaves, feathers, pleats, ice arms) and chains. Ported from EffectCompositor.metal.
// Appended to shapes.wgsl.
fn figureVarying(corner: vec2f, iid: u32) -> Varying {
  var out: Varying;
  out.position = vec4f((corner * scene.place.x + scene.place.yz) / viewport * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0);
  out.shape = iid;
  return out;
}

@vertex
fn bladeVertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varying {
  let s = shapes[iid];
  var along = s.to - s.from_;
  let len = max(length(along), 1e-3);
  along /= len;
  let across = vec2f(-along.y, along.x);
  // Room for the soft shadow under the blade, and for a panel's round outer edge.
  let room = 2.0 + 3.0 * s.extra.w + s.mid.a;
  let lo = min(s.pad.x, 0.0) - s.radius - room;
  let hi = max(s.pad.x, 0.0) + s.radius + room;
  let corner = s.from_ + along * select(-room, len + room, (vid & 1u) != 0u) + across * select(lo, hi, (vid & 2u) != 0u);
  return figureVarying(corner, iid);
}

// Half the breadth at `u`, 1 at its widest.
fn bladeProfile(u: f32, form: f32) -> f32 {
  if (form < 0.5) { return 1.5 * pow(u, 0.7) * sqrt(max(0.0, 1.0 - pow(u, 3.5))); }
  if (form < 1.5) { return pow(max(0.0, sin(3.14159265 * pow(u, 0.78))), 1.15); }
  if (form < 2.5) { return (0.12 + 0.88 * ramp(0.02, 0.28, u)) * sqrt(max(0.0, 1.0 - pow(u, 7.0))); }
  return u;
}

fn bladeColor(v: Varying) -> vec4f {
  let s = shapes[v.shape];
  let pixel = local(v.position.xy);
  let form = s.pad.y;
  let unit = max(s.extra.w, 0.5);
  let hw = max(s.radius, 0.5);
  var along = s.to - s.from_;
  let len = max(length(along), 1e-3);
  along /= len;
  let across = vec2f(-along.y, along.x);
  let q = pixel - s.from_;
  let x = dot(q, along);
  let u = saturate(x / len);
  let off = dot(q, across) - 4.0 * s.pad.x * u * (1.0 - u);
  let side = abs(off);
  var breadth: f32;
  var d: f32;
  if (form > 3.5) {
    // An ice arm: a tapering needle with side branches at sixty degrees.
    breadth = hw * 0.16 * (1.0 - 0.75 * u);
    d = max(side - breadth, max(-x, x - len));
    for (var i = 0; i < 4; i++) {
      let at = 0.3 + 0.18 * f32(i);
      let reach = hw * (1.0 - 0.75 * abs(at - 0.48) / 0.52);
      let root = vec2f(at * len, 0.0);
      d = min(d, segmentDist(vec2f(x, side), root, root + vec2f(0.58, 1.0) * reach) - hw * 0.075);
    }
    breadth = hw * 0.16;
  } else {
    breadth = max(hw * bladeProfile(u, form), 1e-3);
    var ends = max(-x, x - len);
    if (form > 2.5) { ends = max(length(q) - len, -x); }
    d = max(side - breadth, ends);
  }
  let blur = s.mid.a;
  let fine1 = max(fwidth(d), 1e-3);
  let cover = select(saturate(0.5 - d / fine1), edgeCover(-d, max(fine1, 1.0) + blur * 2.0), blur > 0.001);
  // The shadow keeps blades of one colour apart.
  var shade = 0.0;
  if (s.extra.z <= 0.5) { shade = 0.32 * exp(-max(d, 0.0) / (1.3 * unit + blur)) * ramp(3.0 * unit + 1.0 + blur * 2.0, 0.0, d); }
  if (cover <= 0.0 && shade < 0.004) { return vec4f(0.0); }

  let w = clamp(off / breadth, -1.0, 1.0);
  let aw = abs(w);
  let inside = max(-d, 0.0);
  let col = mix(s.inner.rgb, s.mid.rgb, ramp(0.02, 0.95, u));
  var cup = 0.55;
  var mark = 1.0;
  var glint = 0.0;
  // Detail finer than about three pixels is left out, so nothing shimmers.
  if (form < 0.5) {
    let fine = ramp(3.0, 6.0, hw * 0.3);
    mark = 1.0 - 0.07 * fine * (0.5 + 0.5 * cos(w * 19.0)) * (1.0 - u * 0.7);
    mark *= 1.0 - 0.1 * exp(-side / (hw * 0.05 + 0.4));
  } else if (form < 1.5) {
    let vein = abs(fract(u * 7.0 - aw * 1.1) - 0.5) * len / 7.0;
    mark = 1.0 + 0.16 * exp(-side / (hw * 0.05 + 0.5)) + 0.07 * exp(-vein / (0.6 * unit)) * step(0.05, u);
    cup = 0.4;
  } else if (form < 2.5) {
    let gap = 2.6 * unit;
    let fine = ramp(2.5, 5.0, gap);
    mark = 0.96 + 0.06 * fine * cos((x - side * 1.5) * 6.2832 / gap);
    mark *= select(0.93, 1.0, off > 0.0);
    glint = 0.4 * exp(-side / (hw * 0.05 + 0.35)) * (1.0 - u);
    cup = 0.35;
  } else if (form < 3.5) {
    // A pleat: one half of the panel faces the light.
    mark = select(0.84, 1.06, off > 0.0);
    glint = 0.25 * exp(-max(breadth - side, 0.0) / (0.5 * unit)) + 0.18 * exp(-max(len - length(q), 0.0) / (1.2 * unit));
    cup = 0.0;
  } else {
    mark = select(0.82, 1.1, off > 0.0);
    glint = 0.55 * exp(-side / (breadth * 0.35 + 0.3)) + 0.2 * exp(-inside / (0.7 * unit));
    cup = 0.2;
  }
  if (blur > 0.001) {
    mark = mix(mark, 1.0, saturate(blur / max(hw, 1.0)));
    glint *= 1.0 / (1.0 + blur / max(unit * 2.0, 1.0));
  }
  let normal = normalize(vec3f(across * (w * cup) + along * (u - 0.45) * 0.5, 1.0));
  let key = dot(normal, normalize(vec3f(-0.45, -0.65, 0.75)));
  var light = 0.66 + 0.5 * max(key, 0.0);
  // Deep in the middle little light arrives.
  if (form <= 2.5) { light *= mix(0.72, 1.0, ramp(0.0, 0.45, u)); }
  light *= mix(0.86, 1.0, saturate(s.extra.y));
  let rim = 1.0 - 0.16 * exp(-inside / (0.8 * unit));
  var rgb = col * light * mark * rim;
  var shine = mix(col, vec3f(1.0), 0.6);
  if (form > 3.5) { shine = vec3f(1.0); }
  rgb += shine * glint * 0.6;
  rgb += pow(max(key, 0.0), 14.0) * 0.1;
  if (lights.count > 0u) { rgb += col * dynamicLights(pixel, normal, 0.6) * 0.85; }
  let body = cover * select(1.0, 0.92, form > 3.5) * s.inner.a;
  let under = shade * s.inner.a * (1.0 - body);
  return vec4f(rgb * body * max(s.extra.x, 0.0), body + under);
}
@fragment
fn bladeMain(v: Varying) -> @location(0) vec4f { return bladeColor(v) * sceneCut(v.position.xy, scene); }

@vertex
fn chainVertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varying {
  let s = shapes[iid];
  let far = (vid & 1u) != 0u;
  var d = s.to - s.from_;
  let len = length(d);
  if (len > 1e-4) { d /= len; } else { d = vec2f(0.0, 1.0); }
  let way = select(s.pad.x, s.pad.y, far);
  let along = vec2f(cos(way), sin(way));
  let across = vec2f(-along.y, along.x);
  // Neighbouring tiles meet on one edge, so nothing is drawn twice and nothing is left open.
  let blur = s.radius;
  let reach = (select(s.extra.z, s.extra.w, far) + 1.5 + blur) / max(0.5, dot(across, vec2f(-d.y, d.x)));
  let ends = fract(s.kind);
  var cap = (ends > 0.2 && ends < 0.3) || ends > 0.7;
  if (far) { cap = ends > 0.4; }
  var corner = select(s.from_, s.to, far) + across * select(-reach, reach, (vid & 2u) != 0u);
  if (cap) { corner += along * (select(-s.extra.z, s.extra.w, far) + select(-1.5, 1.5, far) + select(-blur, blur, far)); }
  return figureVarying(corner, iid);
}

fn chainColor(v: Varying) -> vec4f {
  let s = shapes[v.shape];
  let pixel = local(v.position.xy);
  let look = s.extra.y;
  let ends = fract(s.kind);
  let first = (ends > 0.2 && ends < 0.3) || ends > 0.7;
  let last = ends > 0.4;
  var along = s.to - s.from_;
  let len = max(length(along), 1e-3);
  along /= len;
  let across = vec2f(-along.y, along.x);
  let q = pixel - s.from_;
  let x = dot(q, along);
  let off = dot(q, across);
  let u = saturate(x / len);
  let hw = max(mix(s.extra.z, s.extra.w, u), 0.35);
  var d = abs(off) - hw;
  let w = clamp(off / hw, -1.0, 1.0);
  let far = s.mid.a + x;
  let col = mix(s.inner.rgb, s.mid.rgb, u);
  var normal = vec3f(across * w * 0.9, sqrt(max(0.0, 1.0 - w * w * 0.81)));
  var mark = 1.0;
  var glint = 0.0;
  if (look > 2.5 && look < 3.8) {
    // A link of metal: a loop seen from the front, then one seen edge on, through it.
    let wire = hw * 0.3;
    let loopRadius = select(0.0, hw - wire, look < 3.25);
    let reach = hw * 0.42 + wire;
    let p = vec2f(clamp(x, loopRadius - reach, max(len - loopRadius + reach, loopRadius - reach)), 0.0);
    let from_p = vec2f(x, off) - p;
    let away = length(from_p) - loopRadius;
    d = abs(away) - wire;
    var side = vec2f(0.0, 1.0);
    if (length(from_p) > 1e-4) { side = from_p / length(from_p); }
    let t = clamp(away / wire, -1.0, 1.0);
    normal = normalize(vec3f((along * side.x + across * side.y) * t, sqrt(max(0.02, 1.0 - t * t))));
    glint = 0.9 * pow(max(dot(normal, normalize(vec3f(-0.4, -0.6, 0.7))), 0.0), 9.0);
    mark = select(0.88, 1.0, look < 3.25);
  } else {
    let flat_end = look > 1.5 && look < 2.5;
    if (first && x < 0.0) { d = select(length(q) - hw, max(d, -x), flat_end); }
    if (last && x > len) { d = select(length(pixel - s.to) - hw, max(d, x - len - hw * abs(w)), flat_end); }
    if (look > 0.5 && look < 1.5) {
      // Twisted strands.
      let lay = far / (hw * 1.5) + w * 0.75;
      let strand = abs(fract(lay) - 0.5) * 2.0;
      mark = mix(1.0, 0.68 + 0.42 * sqrt(1.0 - strand * strand), ramp(1.2, 2.5, hw));
    } else if (flat_end) {
      // Satin catches the light where it faces it, and is hemmed.
      let face = dot(along, normalize(vec2f(0.8, 0.6)));
      normal = normalize(vec3f(along * face * 0.7, 1.0));
      mark = 0.8 + 0.32 * face * face - 0.14 * ramp(0.72, 0.8, abs(w)) * (1.0 - ramp(0.86, 0.94, abs(w)));
      glint = 0.28 * pow(abs(face), 6.0) * exp(-pow(abs((w + 0.25) * 2.2), 2.0));
    } else if (look > 3.5) {
      // Hair, lying toward the tip.
      let fine = ramp(1.5, 4.0, hw);
      let hair = sin(w * 13.0 + sin(far / hw * 1.7) * 1.3) * 0.5 + sin(w * 29.0 - far / hw * 2.3) * 0.5;
      mark = 1.0 + 0.1 * fine * hair;
      d += fine * hw * 0.05 * hair;
    }
  }
  let blur = s.radius;
  if (blur > 0.001) {
    mark = mix(mark, 1.0, saturate(blur / max(hw, 1.0)));
    glint *= 1.0 / (1.0 + blur / max(hw, 1.0));
  }
  let cover = select(saturate(0.5 - d / max(fwidth(d), 1e-3)), edgeCover(-d, max(fwidth(d), 1.0) + blur * 2.0), blur > 0.001);
  let key = max(dot(normal, normalize(vec3f(-0.45, -0.65, 0.75))), 0.0);
  var rgb = col * (0.62 + 0.52 * key) * mark + mix(col, vec3f(1.0), 0.7) * glint;
  if (lights.count > 0u) { rgb += col * dynamicLights(pixel, normal, 0.6) * 0.85; }
  let a = cover * s.inner.a;
  return vec4f(rgb * max(s.extra.x, 0.0) * a, a);
}
@fragment
fn chainMain(v: Varying) -> @location(0) vec4f { return chainColor(v) * sceneCut(v.position.xy, scene); }
