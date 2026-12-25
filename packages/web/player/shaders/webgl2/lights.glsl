// Shared by shapes.glsl, sprites.glsl, and liquid.glsl. Ported from lights.wgsl.
struct PointLight {
  vec4 posRadius;
  vec4 colorIntensity;
  vec4 rimPad;
};

layout(std140) uniform Lights {
  uvec4 u_lightsMeta; // x = count
  PointLight u_lights[8];
};

vec3 evalPointLight(PointLight l, vec2 pixel, vec3 normal, float thickness) {
  vec2 delta = l.posRadius.xy - pixel;
  float dist = length(delta);
  float radius = max(l.posRadius.z, 1.0);
  if (dist >= radius) { return vec3(0.0); }
  float atten = pow(clamp(1.0 - dist / radius, 0.0, 1.0), max(l.posRadius.w, 0.25));
  vec3 ldir = normalize(vec3(delta, radius * 0.35));
  float ndotl = clamp(dot(normal, ldir) * 0.65 + 0.35, 0.0, 1.0);
  float scatter = (1.0 - thickness * 0.45) * 0.55;
  return l.colorIntensity.rgb * (l.colorIntensity.w * atten * (ndotl + scatter));
}

float ramp(float low, float high, float x) {
  float t = clamp((x - low) / (high - low), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
vec2 sat(vec2 x) { return clamp(x, vec2(0.0), vec2(1.0)); }
vec3 sat(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }
vec4 sat(vec4 x) { return clamp(x, vec4(0.0), vec4(1.0)); }
