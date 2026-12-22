// Masks and depth (`visual.masks`, `stage.camera.depth`): `SceneUniforms` of EffectCompositor.metal. `place` is (scale,
// x, y, corners); `more` is (cos, sin, softness, kind), negative keeping the outside. Shared by every module that draws.
struct SceneUniforms { place: vec4f, shape: vec4f, more: vec4f, corners: array<vec4f, 8> }

fn sceneCorner(m: SceneUniforms, i: u32) -> vec2f {
  let pair = m.corners[i / 2u];
  return select(pair.xy, pair.zw, (i & 1u) != 0u);
}

fn sceneCut(p: vec2f, m: SceneUniforms) -> f32 {
  let kind = abs(m.more.w);
  if (kind < 0.5) { return 1.0; }
  let q = p - m.shape.xy;
  var d: f32;
  if (kind < 1.5) { d = length(q) - m.shape.z; }
  else if (kind < 2.5) { d = abs(length(q) - m.shape.z) - m.shape.w; }
  else if (kind < 3.5) { d = m.shape.z - dot(q, m.more.xy); }
  else {
    let n = u32(m.place.w);
    var best = 1e12;
    var inside = false;
    var b = sceneCorner(m, n - 1u);
    for (var i = 0u; i < n; i++) {
      let a = sceneCorner(m, i);
      let e = b - a;
      let w = p - a;
      let r = w - e * saturate(dot(w, e) / max(dot(e, e), 1e-6));
      best = min(best, dot(r, r));
      if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) { inside = !inside; }
      b = a;
    }
    d = select(sqrt(best), -sqrt(best), inside);
  }
  let left = saturate(0.5 - d / m.more.z);
  return select(left, 1.0 - left, m.more.w < 0.0);
}
