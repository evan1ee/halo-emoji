// Masks and depth (`visual.masks`, `stage.camera.depth`). Ported from scene.wgsl.
layout(std140) uniform SceneBlock {
  vec4 u_scenePlace;   // scale, x, y, corners
  vec4 u_sceneShape;
  vec4 u_sceneMore;    // cos, sin, softness, kind (negative keeps outside)
  vec4 u_sceneCorners[8];
};

vec2 sceneCorner(int i) {
  vec4 pair = u_sceneCorners[i >> 1];
  return ((i & 1) != 0) ? pair.zw : pair.xy;
}

float sceneCut(vec2 p) {
  float kind = abs(u_sceneMore.w);
  if (kind < 0.5) { return 1.0; }
  vec2 q = p - u_sceneShape.xy;
  float d;
  if (kind < 1.5) { d = length(q) - u_sceneShape.z; }
  else if (kind < 2.5) { d = abs(length(q) - u_sceneShape.z) - u_sceneShape.w; }
  else if (kind < 3.5) { d = u_sceneShape.z - dot(q, u_sceneMore.xy); }
  else {
    int n = int(u_scenePlace.w);
    float best = 1e12;
    bool inside = false;
    vec2 b = sceneCorner(n - 1);
    for (int i = 0; i < 16; i++) {
      if (i >= n) { break; }
      vec2 a = sceneCorner(i);
      vec2 e = b - a;
      vec2 w = p - a;
      vec2 r = w - e * sat(dot(w, e) / max(dot(e, e), 1e-6));
      best = min(best, dot(r, r));
      if ((a.y > p.y) != (b.y > p.y) && p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
        inside = !inside;
      }
      b = a;
    }
    d = inside ? -sqrt(best) : sqrt(best);
  }
  float left = sat(0.5 - d / u_sceneMore.z);
  return (u_sceneMore.w < 0.0) ? (1.0 - left) : left;
}
