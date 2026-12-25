// Emoji quads: characters, their shadows, and glyph particles. Ported from sprites.wgsl.
struct Sprite {
  vec2 viewport;
  vec2 center;
  vec2 size;
  vec2 anchor;
  vec2 scale;
  float rotation;
  float opacity;
  vec4 tint;
  vec4 uvRect;
  vec4 look0;
  vec4 look1;
  vec4 look2;
  vec4 tintColor;
  vec4 glowColor;
  vec4 smear0;
  vec4 smear1;
};

uniform sampler2D u_sprites;
uniform sampler2D u_sprite;
uniform int u_baseInstance;

vec4 spriteTexel(int base, int offset) {
  int t = base + offset;
  return texelFetch(u_sprites, ivec2(t & 1023, t >> 10), 0);
}

Sprite fetchSprite(int iid) {
  int base = iid * 13;
  vec4 t0 = spriteTexel(base, 0);
  vec4 t1 = spriteTexel(base, 1);
  vec4 t2 = spriteTexel(base, 2);
  vec4 t3 = spriteTexel(base, 3);
  vec4 t4 = spriteTexel(base, 4);
  vec4 t5 = spriteTexel(base, 5);
  vec4 t6 = spriteTexel(base, 6);
  vec4 t7 = spriteTexel(base, 7);
  vec4 t8 = spriteTexel(base, 8);
  vec4 t9 = spriteTexel(base, 9);
  vec4 t10 = spriteTexel(base, 10);
  vec4 t11 = spriteTexel(base, 11);
  return Sprite(t0.xy, t0.zw, t1.xy, t1.zw, t2.xy, t2.z, t2.w, t3, t4, t5, t6, t7, t8, t9, t10, t11);
}

#ifdef STAGE_VERTEX
out vec2 v_uv;
out vec2 v_pixel;
flat out int v_index;

void main() {
  int vid = gl_VertexID;
  int iid = u_baseInstance + gl_InstanceID;
  Sprite u = fetchSprite(iid);
  float m = u.look0.z + u.smear1.w;
  vec2 quad = vec2(float(vid & 1), float((vid & 2) >> 1)) * (1.0 + 2.0 * m) - m;
  vec2 box = (quad - u.anchor) * u.size;
  vec2 mid = (vec2(0.5) - u.anchor) * u.size;
  vec2 d = box - mid;
  box = mid + vec2(d.x + u.look0.x * d.y, d.y + u.look0.y * d.x);
  vec2 lp = box * u.scale;
  float cr = cos(u.rotation);
  float sr = sin(u.rotation);
  vec2 pixel = u.center + vec2(lp.x * cr - lp.y * sr, lp.x * sr + lp.y * cr);
  gl_Position = vec4((pixel * u_scenePlace.x + u_scenePlace.yz) / u.viewport * 2.0 - 1.0, 0.0, 1.0);
  v_uv = mix(u.uvRect.xy, u.uvRect.zw, quad);
  v_pixel = pixel;
  v_index = iid;
}
#endif

#ifdef STAGE_FRAGMENT
in vec2 v_uv;
in vec2 v_pixel;
flat in int v_index;
out vec4 fragColor;

float drawnLevel(vec2 uv) {
  float wide = max(length(dFdx(uv)), length(dFdy(uv)));
  float finer = mix(-1.0, -0.5, ramp(1.0, 2.0, wide * 160.0 / 0.78));
  return max(log2(max(wide * float(textureSize(u_sprite, 0).x), 1e-6)) + finer, 0.0);
}

vec4 drawn(vec2 uv, float level) {
  vec2 size = vec2(textureSize(u_sprite, 0)) / exp2(level);
  vec2 kept = sat(min(uv, 1.0 - uv) * size + 0.5);
  return textureLod(u_sprite, uv, level) * kept.x * kept.y;
}

vec2 unflexed(vec2 at, float curl, float bulge) {
  vec2 uv = at;
  if (abs(curl) > 0.002) {
    float radius = 1.0 / abs(curl);
    float side = sign(curl);
    vec2 from_ = vec2(radius - (uv.x - 0.5) * side, 0.89 - uv.y);
    uv = vec2(0.5 + side * (radius - length(from_)), 0.89 - radius * atan(from_.y, from_.x));
  }
  float row = cos(3.14159265 * clamp(uv.y - 0.5, -0.5, 0.5));
  uv.x = 0.5 + (uv.x - 0.5) / (1.0 + 0.35 * bulge * row);
  return uv;
}

vec4 smeared(vec2 uv, vec2 way, float pixels, float wide) {
  float width = float(textureSize(u_sprite, 0).x);
  int reads = int(clamp(ceil(pixels / 3.0), 4.0, 24.0));
  float usual = log2(max(wide * width, 1e-6)) - 1.0;
  float apart = log2(max(length(way) / float(reads) * width, 1e-6));
  float level = max(max(usual, apart), 0.0);
  vec4 sum = vec4(0.0);
  for (int i = 0; i < 24; i++) {
    if (i >= reads) { break; }
    sum += drawn(uv + way * ((float(i) + 0.5) / float(reads) - 0.5), level);
  }
  return sum / float(reads);
}

float blurred(vec2 uv, float lod) {
  vec2 size = vec2(textureSize(u_sprite, 0)) / exp2(lod);
  vec2 kept = sat(min(uv, 1.0 - uv) * size + 0.5);
  return textureLod(u_sprite, uv, lod).a * kept.x * kept.y;
}

vec3 emojiLights(vec2 pixel, vec3 normal, float edge) {
  vec3 accum = vec3(0.0);
  uint n = min(u_lightsMeta.x, 8u);
  for (uint i = 0u; i < n; i++) {
    float rim = u_lights[i].rimPad.x / 0.65;
    accum += evalPointLight(u_lights[i], pixel, normal, 0.7) * (0.22 + edge * 0.75 * rim);
  }
  return accum;
}

void main() {
  Sprite u = fetchSprite(v_index);
  vec2 uv = v_uv;
  float finer = drawnLevel(v_uv);
  float wide = max(length(dFdx(v_uv)), length(dFdy(v_uv)));
  bool fast = u.smear1.z > 0.0;
  vec2 way = fast ? (u.smear0.xy + u.smear0.zw * v_uv.x + u.smear1.xy * v_uv.y) : vec2(0.0);
  vec4 tex;
  vec4 aura = vec4(0.0);
  float spriteW = float(textureSize(u_sprite, 0).x);
  if (any(notEqual(u.look1, vec4(0.0))) || any(notEqual(u.look2, vec4(0.0)))) {
    float tintK = u.look1.x;
    float glow = u.look1.y;
    float blur = u.look1.z;
    float wave = u.look1.w;
    float melt = u.look2.x;
    if (u.look2.y != 0.0 || u.look2.z != 0.0) { uv = unflexed(uv, u.look2.y, u.look2.z); }
    uv.x -= wave * 0.07 * sin(uv.y * 14.0 + u.look0.w * 9.0);
    if (melt > 0.0) {
      float top = 0.35;
      uv.y -= melt * 0.08;
      float col = floor(sat(uv.x) * 18.0);
      float h = fract(sin(col * 12.9898) * 43758.5453);
      if (uv.y > top) { uv.y = top + (uv.y - top) / (1.0 + melt * (0.35 + 0.9 * h)); }
    }
    if (blur > 0.0) {
      float r = blur * 0.06;
      float soft = max(log2(0.55 * r * spriteW), 0.0);
      tex = vec4(0.0);
      for (int i = 0; i < 16; i++) {
        float a = float(i) * 2.399963;
        vec2 at = vec2(cos(a), sin(a)) * r * 1.25 * sqrt((float(i) + 0.5) / 16.0);
        tex += drawn(uv + at + way * ((float((i * 7) % 16) + 0.5) / 16.0 - 0.5), soft) / 16.0;
      }
    } else if (fast) {
      tex = smeared(uv, way, u.smear1.z, wide);
    } else {
      tex = drawn(uv, finer);
    }
    float reach = 0.06 + glow * 0.16;
    vec2 far = vec2(reach) + 0.5 * abs(way);
    bool near_ = uv.x > -far.x && uv.y > -far.y && uv.x < 1.0 + far.x && uv.y < 1.0 + far.y;
    if (glow > 0.0 && near_ && tex.a < 0.9995) {
      float r = 0.05 + glow * 0.17;
      float lod = clamp(log2(r * 0.42 * spriteW), 0.0, 8.0);
      float acc = 0.0;
      float wsum = 0.0;
      for (int i = 0; i < 20; i++) {
        float at = (float(i) + 0.5) / 20.0;
        float a = float(i) * 2.399963;
        float w = exp(-1.4 * at);
        vec2 along = way * ((float((i * 7) % 20) + 0.5) / 20.0 - 0.5);
        acc += blurred(uv + along + vec2(cos(a), sin(a)) * r * sqrt(at), lod) * w;
        wsum += w;
      }
      float n = acc / wsum;
      float aa = (1.0 - exp(-1.6 * n * n - 1.9 * n)) * min(1.0, glow * 1.3) * u.glowColor.a;
      aura = vec4(u.glowColor.rgb * aa, aa);
    }
    if (tintK > 0.0) {
      float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
      tex = vec4(mix(tex.rgb, u.tintColor.rgb * lum * 1.25, tintK), tex.a);
    }
  } else if (fast) {
    tex = smeared(uv, way, u.smear1.z, wide);
  } else {
    tex = drawn(uv, finer);
  }
  if (tex.a < 0.002 && aura.a < 0.002) {
    fragColor = vec4(0.0);
    return;
  }
  vec3 rgb = tex.rgb * u.tint.rgb;
  if (u_lightsMeta.x > 0u) {
    float e = max(0.015, length(way) / 6.0);
    float soft = log2(0.5 * e * spriteW);
    float ax = 0.0;
    float ay = 0.0;
    int moments = fast ? 4 : 1;
    for (int i = 0; i < 4; i++) {
      if (i >= moments) { break; }
      vec2 at = uv + way * ((float(i) + 0.5) / float(moments) - 0.5);
      ax += blurred(at + vec2(e, 0.0), soft) - blurred(at - vec2(e, 0.0), soft);
      ay += blurred(at + vec2(0.0, e), soft) - blurred(at - vec2(0.0, e), soft);
    }
    ax /= float(moments);
    ay /= float(moments);
    vec3 n = normalize(vec3(-ax * 2.5, -ay * 2.5, 0.65));
    float edge = sat(length(vec2(ax, ay)) * 2.2);
    rgb += emojiLights(v_pixel, n, edge) * tex.a;
  }
  fragColor = (vec4(rgb, tex.a) + aura * (1.0 - tex.a)) * u.opacity * sceneCut(gl_FragCoord.xy);
}
#endif
