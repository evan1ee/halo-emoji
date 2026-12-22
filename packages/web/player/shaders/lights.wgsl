// Shared by shapes.wgsl and sprites.wgsl. Ported from HaloFXVisual/Shaders/EffectCompositor.metal.
struct PointLight { posRadius: vec4f, colorIntensity: vec4f, rimPad: vec4f }
struct Lights { count: u32, pad0: u32, pad1: u32, pad2: u32, lights: array<PointLight, 8> }

fn evalPointLight(l: PointLight, pixel: vec2f, normal: vec3f, thickness: f32) -> vec3f {
  let delta = l.posRadius.xy - pixel;
  let dist = length(delta);
  let radius = max(l.posRadius.z, 1.0);
  if (dist >= radius) { return vec3f(0.0); }
  let atten = pow(saturate(1.0 - dist / radius), max(l.posRadius.w, 0.25));
  let ldir = normalize(vec3f(delta, radius * 0.35));
  let ndotl = saturate(dot(normal, ldir) * 0.65 + 0.35);
  let scatter = (1.0 - thickness * 0.45) * 0.55;
  return l.colorIntensity.rgb * (l.colorIntensity.w * atten * (ndotl + scatter));
}
