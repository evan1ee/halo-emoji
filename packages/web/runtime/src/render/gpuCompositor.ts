/**
 * WebGPU-first, WebGL2-fallback GPU Post-Processing & Compositor.
 * Ports EffectPasses.metal (bloom, shockwave, ripple, swirl, lens, shimmer,
 * fog, ring, sky, tint, dissolve, grade, and camera chromatic aberration) to WGSL + GLSL ES 3.00.
 */
import { clamp, evaluateCurve } from '../recipe/curves.ts';
import type { CompiledPass, CompiledScript, RGBA } from '../recipe/types.ts';

export type GPUBackendKind = 'webgpu' | 'webgl2' | 'canvas2d';

export interface PostProcessUniforms {
  width: number;
  height: number;
  time: number;
  bloomRadius: number;
  bloomStrength: number;
  chromaSpread: number;
  distortKind: number; // -1 none, 0 swirl, 1 lens, 2 shockwave, 3 ripple, 4 shimmer
  distortCenterX: number;
  distortCenterY: number;
  distortRadius: number;
  distortStrength: number;
  distortWidth: number;
  distortSeed: number;
  colorKind: number; // -1 none, 0 tint, 1 dissolve, 2 grade
  colorStrength: number;
  colorWidth: number;
  colorSeed: number;
  tint: RGBA;
  genKind: number; // -1 none, 0 fog, 1 ring, 2 sky
  genCenterX: number;
  genCenterY: number;
  genRadius: number;
  genStrength: number;
  genWidth: number;
  genSeed: number;
  colorA: RGBA;
  colorB: RGBA;
}

export function extractPostProcessUniforms(script: CompiledScript, time: number, width: number, height: number): PostProcessUniforms {
  const scaleX = width / Math.max(script.width, 1);
  const scaleY = height / Math.max(script.height, 1);
  const u: PostProcessUniforms = {
    width,
    height,
    time,
    bloomRadius: 0,
    bloomStrength: 0,
    chromaSpread: script.camera ? clamp(evaluateCurve(script.camera.chromaticAberration, time, 0), 0, 0.05) : 0,
    distortKind: -1,
    distortCenterX: width * 0.5,
    distortCenterY: height * 0.5,
    distortRadius: 120,
    distortStrength: 0,
    distortWidth: 30,
    distortSeed: 1,
    colorKind: -1,
    colorStrength: 0,
    colorWidth: 30,
    colorSeed: 1,
    tint: { r: 1, g: 1, b: 1, a: 1 },
    genKind: -1,
    genCenterX: width * 0.5,
    genCenterY: height * 0.5,
    genRadius: 120,
    genStrength: 0,
    genWidth: 30,
    genSeed: 1,
    colorA: { r: 1, g: 1, b: 1, a: 1 },
    colorB: { r: 0.1, g: 0.15, b: 0.35, a: 1 },
  };

  for (const pass of script.passes as CompiledPass[]) {
    if (time < pass.start || time > pass.end) continue;
    const strength = evaluateCurve(pass.strength, time, 0);
    const radius = evaluateCurve(pass.radius, time, 120) * Math.min(scaleX, scaleY);
    if (strength <= 0.001) continue;

    switch (pass.kind) {
      case 'bloom':
        u.bloomRadius = Math.max(u.bloomRadius, radius);
        u.bloomStrength = Math.max(u.bloomStrength, strength);
        break;
      case 'swirl':
      case 'lens':
      case 'shockwave':
      case 'ripple':
      case 'shimmer': {
        const map: Record<string, number> = { swirl: 0, lens: 1, shockwave: 2, ripple: 3, shimmer: 4 };
        u.distortKind = map[pass.kind]!;
        u.distortCenterX = pass.x * scaleX;
        u.distortCenterY = pass.y * scaleY;
        u.distortRadius = radius;
        u.distortStrength = strength;
        u.distortWidth = Math.max(4, pass.width * Math.min(scaleX, scaleY));
        u.distortSeed = pass.seed;
        break;
      }
      case 'tint':
      case 'dissolve':
      case 'grade': {
        const map: Record<string, number> = { tint: 0, dissolve: 1, grade: 2 };
        u.colorKind = map[pass.kind]!;
        u.colorStrength = strength;
        u.colorWidth = Math.max(4, pass.width * Math.min(scaleX, scaleY));
        u.colorSeed = pass.seed;
        u.tint = pass.colorA;
        break;
      }
      case 'fog':
      case 'ring':
      case 'sky': {
        const map: Record<string, number> = { fog: 0, ring: 1, sky: 2 };
        u.genKind = map[pass.kind]!;
        u.genCenterX = pass.x * scaleX;
        u.genCenterY = pass.y * scaleY;
        u.genRadius = radius;
        u.genStrength = strength;
        u.genWidth = Math.max(4, pass.width * Math.min(scaleX, scaleY));
        u.genSeed = pass.seed;
        u.colorA = pass.colorA;
        u.colorB = pass.colorB;
        break;
      }
    }
  }
  return u;
}

// WGSL shader ported directly from EffectPasses.metal
const WGSL_SHADER = /* wgsl */ `
struct Uniforms {
  size: vec2f,
  time: f32,
  bloomRadius: f32,
  bloomStrength: f32,
  chromaSpread: f32,
  distortKind: f32,
  distortSeed: f32,
  distortCenter: vec2f,
  distortRadius: f32,
  distortStrength: f32,
  distortWidth: f32,
  colorKind: f32,
  colorStrength: f32,
  colorWidth: f32,
  tint: vec4f,
  genKind: f32,
  genRadius: f32,
  genStrength: f32,
  genWidth: f32,
  genCenter: vec2f,
  genSeed: f32,
  pad0: f32,
  colorA: vec4f,
  colorB: vec4f,
};

@group(0) @binding(0) var uSampler: sampler;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var lightTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> u: Uniforms;

struct VSOut {
  @builtin(position) pos: vec4f,
  @location(0) uv: vec2f,
};

@vertex
fn vs(@builtin(vertex_index) vid: u32) -> VSOut {
  var p = array<vec2f, 3>(vec2f(-1.0, -1.0), vec2f(3.0, -1.0), vec2f(-1.0, 3.0));
  var out: VSOut;
  let xy = p[vid];
  out.pos = vec4f(xy, 0.0, 1.0);
  out.uv = vec2f(xy.x * 0.5 + 0.5, 0.5 - xy.y * 0.5);
  return out;
}

fn haloHash(p: vec3f, seed: f32) -> f32 {
  let i = vec3i(floor(p));
  var h = ((bitcast<u32>(i.x) * 0x8da6b343u) ^ (bitcast<u32>(i.y) * 0xd8163841u)) ^ ((bitcast<u32>(i.z) * 0xcb1ab31fu) ^ u32(seed));
  h ^= h >> 15u; h *= 0x2c1b3c6du; h ^= h >> 12u; h *= 0x297a2d39u; h ^= h >> 15u;
  return f32(h) / 4294967295.0 * 2.0 - 1.0;
}

fn haloNoise(p: vec3f, seed: f32) -> f32 {
  let i = floor(p);
  let f = p - i;
  let q = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  let x00 = mix(haloHash(i, seed), haloHash(i + vec3f(1,0,0), seed), q.x);
  let x10 = mix(haloHash(i + vec3f(0,1,0), seed), haloHash(i + vec3f(1,1,0), seed), q.x);
  let x01 = mix(haloHash(i + vec3f(0,0,1), seed), haloHash(i + vec3f(1,0,1), seed), q.x);
  let x11 = mix(haloHash(i + vec3f(0,1,1), seed), haloHash(i + vec3f(1,1,1), seed), q.x);
  return mix(mix(x00, x10, q.y), mix(x01, x11, q.y), q.z);
}

fn haloFbm(pIn: vec3f, seed: f32) -> f32 {
  var p = pIn;
  var sum = 0.0; var amp = 0.5; var norm = 0.0;
  for (var o = 0; o < 4; o++) {
    sum += amp * haloNoise(p, seed + f32(o));
    norm += amp; amp *= 0.5; p *= 2.0;
  }
  return sum / norm;
}

fn distortPos(position: vec2f) -> vec2f {
  if (u.distortKind < -0.5) { return position; }
  let d = position - u.distortCenter;
  let dist = length(d);
  let dir = select(vec2f(0.0), d / dist, dist > 1e-3);
  if (u.distortKind < 0.5) {
    if (dist >= u.distortRadius || u.distortRadius <= 0.0) { return position; }
    let k = 1.0 - dist / u.distortRadius;
    let a = u.distortStrength * 3.14159265 * k * k;
    let c = cos(a); let s = sin(a);
    return u.distortCenter + vec2f(d.x * c - d.y * s, d.x * s + d.y * c);
  } else if (u.distortKind < 1.5) {
    let einstein = u.distortRadius * sqrt(max(u.distortStrength, 0.0));
    let src = dist - einstein * einstein / max(dist, 1.0);
    return u.distortCenter + dir * src;
  } else if (u.distortKind < 2.5) {
    let x = (dist - u.distortRadius) / max(u.distortWidth, 1.0);
    let push = exp(-x * x) * x;
    return position - dir * push * u.distortStrength * u.distortWidth;
  } else if (u.distortKind < 3.5) {
    let phase = (dist - u.time * u.distortWidth * 2.0) / max(u.distortWidth, 1.0) * 6.2831853;
    let amp = u.distortStrength * exp(-dist / max(u.distortRadius, 1.0));
    return position + dir * sin(phase) * amp;
  } else {
    let mask = select(1.0, smoothstep(u.distortRadius, u.distortRadius * 0.5, dist), u.distortRadius > 0.0);
    let q = position / max(u.distortWidth, 1.0);
    let n = vec2f(haloFbm(vec3f(q, u.time * 2.0), u.distortSeed), haloFbm(vec3f(q + 17.0, u.time * 2.0), u.distortSeed));
    return position + n * u.distortStrength * mask;
  }
}

@fragment
fn fs(in: VSOut) -> @location(0) vec4f {
  let px = distortPos(in.uv * u.size);
  let uv = clamp(px / max(u.size, vec2f(1.0)), vec2f(0.0), vec2f(1.0));

  var base = textureSampleLevel(sceneTex, uSampler, uv, 0.0);
  if (u.chromaSpread > 0.0005) {
    let shift = (uv - vec2f(0.5)) * u.chromaSpread;
    let r = textureSampleLevel(sceneTex, uSampler, clamp(uv + shift, vec2f(0.0), vec2f(1.0)), 0.0).r;
    let b = textureSampleLevel(sceneTex, uSampler, clamp(uv - shift, vec2f(0.0), vec2f(1.0)), 0.0).b;
    base = vec4f(r, base.g, b, base.a);
  }

  let light = textureSampleLevel(lightTex, uSampler, uv, 0.0);
  var col = base.rgb + light.rgb * light.a;

  // Radial multi-tap GPU Bloom halo on the light layer (respecting straight alpha)
  if (u.bloomStrength > 0.005 && u.bloomRadius > 0.5) {
    let texel = (u.bloomRadius / max(u.size, vec2f(1.0))) * 0.85;
    var halo = vec3f(0.0);
    var dirs = array<vec2f, 8>(
      vec2f(1.0, 0.0), vec2f(-1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, -1.0),
      vec2f(0.707, 0.707), vec2f(-0.707, 0.707), vec2f(0.707, -0.707), vec2f(-0.707, -0.707)
    );
    for (var i = 0; i < 8; i++) {
      let s1 = textureSampleLevel(lightTex, uSampler, clamp(uv + dirs[i] * texel * 0.5, vec2f(0.0), vec2f(1.0)), 0.0);
      let s2 = textureSampleLevel(lightTex, uSampler, clamp(uv + dirs[i] * texel, vec2f(0.0), vec2f(1.0)), 0.0);
      halo += s1.rgb * s1.a * 0.65 + s2.rgb * s2.a * 0.35;
    }
    col += (halo / 8.0) * min(u.bloomStrength, 1.2) * 0.85;
  }

  // Generators (fog, plasma ring, sky)
  if (u.genKind > -0.5) {
    if (u.genKind < 0.5) {
      let cell = max(u.genWidth, 1.0);
      var n = haloFbm(vec3f(px / cell, u.time * 0.25), u.genSeed) * 0.5 + 0.5;
      let edge = select(1.0, smoothstep(u.genRadius, u.genRadius * 0.35, length(px - u.genCenter)), u.genRadius > 0.0);
      let a = clamp((n - 0.35) * 1.6, 0.0, 1.0) * u.genStrength * edge * u.colorA.a;
      col = mix(col, u.colorA.rgb, a);
    } else if (u.genKind < 1.5) {
      let d = abs(length(px - u.genCenter) - u.genRadius) - u.genWidth * 0.5;
      let core = 1.0 - smoothstep(-1.0, 1.0, d);
      let glow = exp(-max(d, 0.0) / max(u.genWidth * 1.5, 1.0)) * 0.6;
      let a = clamp((core + glow) * u.genStrength, 0.0, 1.0);
      col += mix(u.colorA.rgb, vec3f(1.0), core * 0.6) * a;
    } else {
      let sky = mix(u.colorA.rgb, u.colorB.rgb, uv.y);
      col = mix(col, sky, clamp(u.genStrength, 0.0, 1.0));
    }
  }

  // Color pass (tint, dissolve, grade)
  if (u.colorKind > -0.5) {
    if (u.colorKind < 0.5) {
      col = mix(col, u.tint.rgb, clamp(u.colorStrength, 0.0, 1.0));
    } else if (u.colorKind > 1.5) {
      let w = vec3f(0.2126, 0.7152, 0.0722);
      let luma = dot(col, w);
      let graded = u.tint.rgb * (luma / max(dot(u.tint.rgb, w), 1e-3));
      col = mix(col, min(graded, vec3f(1.0)), clamp(u.colorStrength, 0.0, 1.0));
    }
  }

  return vec4f(clamp(col, vec3f(0.0), vec3f(1.0)), 1.0);
}
`;

// GLSL ES 3.00 equivalent for WebGL2 fallback
const GLSL_VERT = `#version 300 es
out vec2 vUv;
void main() {
  vec2 p = vec2(float((gl_VertexID & 1) << 2) - 1.0, float((gl_VertexID & 2) << 1) - 1.0);
  gl_Position = vec4(p, 0.0, 1.0);
  vUv = vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
}`;

const GLSL_FRAG = `#version 300 es
precision highp float;
in vec2 vUv;
out vec4 fragColor;
uniform sampler2D uScene;
uniform sampler2D uLight;
uniform vec2 uSize;
uniform float uTime;
uniform float uBloomRadius;
uniform float uBloomStrength;
uniform float uChromaSpread;
uniform float uDistortKind;
uniform vec2 uDistortCenter;
uniform float uDistortRadius;
uniform float uDistortStrength;
uniform float uDistortWidth;
uniform float uColorKind;
uniform float uColorStrength;
uniform vec4 uTint;
uniform float uGenKind;
uniform vec2 uGenCenter;
uniform float uGenRadius;
uniform float uGenStrength;
uniform float uGenWidth;
uniform vec4 uColorA;
uniform vec4 uColorB;

float hash13(vec3 p) {
  p = fract(p * 0.1031);
  p += dot(p, p.zyx + 31.32);
  return fract((p.x + p.y) * p.z) * 2.0 - 1.0;
}

float vnoise(vec3 p) {
  vec3 i = floor(p), f = p - i;
  vec3 q = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  float x00 = mix(hash13(i), hash13(i + vec3(1,0,0)), q.x);
  float x10 = mix(hash13(i + vec3(0,1,0)), hash13(i + vec3(1,1,0)), q.x);
  float x01 = mix(hash13(i + vec3(0,0,1)), hash13(i + vec3(1,0,1)), q.x);
  float x11 = mix(hash13(i + vec3(0,1,1)), hash13(i + vec3(1,1,1)), q.x);
  return mix(mix(x00, x10, q.y), mix(x01, x11, q.y), q.z);
}

vec2 distortPos(vec2 pos) {
  if (uDistortKind < -0.5) return pos;
  vec2 d = pos - uDistortCenter;
  float dist = length(d);
  vec2 dir = dist > 1e-3 ? d / dist : vec2(0.0);
  if (uDistortKind < 0.5) {
    if (dist >= uDistortRadius || uDistortRadius <= 0.0) return pos;
    float k = 1.0 - dist / uDistortRadius;
    float a = uDistortStrength * 3.14159265 * k * k;
    float c = cos(a), s = sin(a);
    return uDistortCenter + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
  } else if (uDistortKind < 1.5) {
    float einstein = uDistortRadius * sqrt(max(uDistortStrength, 0.0));
    float src = dist - einstein * einstein / max(dist, 1.0);
    return uDistortCenter + dir * src;
  } else if (uDistortKind < 2.5) {
    float x = (dist - uDistortRadius) / max(uDistortWidth, 1.0);
    float push = exp(-x * x) * x;
    return pos - dir * push * uDistortStrength * uDistortWidth;
  } else if (uDistortKind < 3.5) {
    float phase = (dist - uTime * uDistortWidth * 2.0) / max(uDistortWidth, 1.0) * 6.2831853;
    float amp = uDistortStrength * exp(-dist / max(uDistortRadius, 1.0));
    return pos + dir * sin(phase) * amp;
  } else {
    float mask = uDistortRadius > 0.0 ? smoothstep(uDistortRadius, uDistortRadius * 0.5, dist) : 1.0;
    vec2 q = pos / max(uDistortWidth, 1.0);
    vec2 n = vec2(vnoise(vec3(q, uTime * 2.0)), vnoise(vec3(q + 17.0, uTime * 2.0)));
    return pos + n * uDistortStrength * mask;
  }
}

void main() {
  vec2 px = distortPos(vUv * uSize);
  vec2 uv = clamp(px / max(uSize, vec2(1.0)), 0.0, 1.0);
  vec4 base = texture(uScene, uv);
  if (uChromaSpread > 0.0005) {
    vec2 shift = (uv - 0.5) * uChromaSpread;
    base.r = texture(uScene, clamp(uv + shift, 0.0, 1.0)).r;
    base.b = texture(uScene, clamp(uv - shift, 0.0, 1.0)).b;
  }
  vec4 lt = texture(uLight, uv);
  vec3 col = base.rgb + lt.rgb * lt.a;
  if (uBloomStrength > 0.005 && uBloomRadius > 0.5) {
    vec2 texel = (uBloomRadius / max(uSize, vec2(1.0))) * 0.85;
    vec3 halo = vec3(0.0);
    vec2 dirs[8] = vec2[8](
      vec2(1,0), vec2(-1,0), vec2(0,1), vec2(0,-1),
      vec2(0.707,0.707), vec2(-0.707,0.707), vec2(0.707,-0.707), vec2(-0.707,-0.707)
    );
    for (int i = 0; i < 8; i++) {
      vec4 s1 = texture(uLight, clamp(uv + dirs[i] * texel * 0.5, 0.0, 1.0));
      vec4 s2 = texture(uLight, clamp(uv + dirs[i] * texel, 0.0, 1.0));
      halo += s1.rgb * s1.a * 0.65 + s2.rgb * s2.a * 0.35;
    }
    col += (halo / 8.0) * min(uBloomStrength, 1.2) * 0.85;
  }
  if (uGenKind > -0.5) {
    if (uGenKind < 0.5) {
      float n = vnoise(vec3(px / max(uGenWidth, 1.0), uTime * 0.25)) * 0.5 + 0.5;
      float edge = uGenRadius > 0.0 ? smoothstep(uGenRadius, uGenRadius * 0.35, length(px - uGenCenter)) : 1.0;
      col = mix(col, uColorA.rgb, clamp((n - 0.35) * 1.6, 0.0, 1.0) * uGenStrength * edge * uColorA.a);
    } else if (uGenKind < 1.5) {
      float d = abs(length(px - uGenCenter) - uGenRadius) - uGenWidth * 0.5;
      float core = 1.0 - smoothstep(-1.0, 1.0, d);
      float glow = exp(-max(d, 0.0) / max(uGenWidth * 1.5, 1.0)) * 0.6;
      col += mix(uColorA.rgb, vec3(1.0), core * 0.6) * clamp((core + glow) * uGenStrength, 0.0, 1.0);
    } else {
      col = mix(col, mix(uColorA.rgb, uColorB.rgb, uv.y), clamp(uGenStrength, 0.0, 1.0));
    }
  }
  if (uColorKind > -0.5) {
    if (uColorKind < 0.5) {
      col = mix(col, uTint.rgb, clamp(uColorStrength, 0.0, 1.0));
    } else if (uColorKind > 1.5) {
      vec3 w = vec3(0.2126, 0.7152, 0.0722);
      float luma = dot(col, w);
      vec3 graded = uTint.rgb * (luma / max(dot(uTint.rgb, w), 1e-3));
      col = mix(col, min(graded, vec3(1.0)), clamp(uColorStrength, 0.0, 1.0));
    }
  }
  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}`;

export class GPUCompositor {
  readonly backend: GPUBackendKind;
  readonly adapterInfo: string;
  private canvas: HTMLCanvasElement;

  // WebGPU state
  private gpuDevice: any = null;
  private gpuCtx: any = null;
  private gpuPipeline: any = null;
  private gpuSampler: any = null;
  private gpuUniformBuffer: any = null;
  private gpuSceneTex: any = null;
  private gpuLightTex: any = null;
  private gpuBindGroup: any = null;
  private texW = 0;
  private texH = 0;

  // WebGL2 state
  private gl: WebGL2RenderingContext | null = null;
  private glProg: WebGLProgram | null = null;
  private glVao: WebGLVertexArrayObject | null = null;
  private glSceneTex: WebGLTexture | null = null;
  private glLightTex: WebGLTexture | null = null;
  private glLocs: Record<string, WebGLUniformLocation | null> = {};

  // Canvas2D fallback
  private c2d: CanvasRenderingContext2D | null = null;

  private constructor(canvas: HTMLCanvasElement, backend: GPUBackendKind, adapterInfo: string) {
    this.canvas = canvas;
    this.backend = backend;
    this.adapterInfo = adapterInfo;
  }

  static async create(canvas: HTMLCanvasElement): Promise<GPUCompositor> {
    // 1. Try WebGPU first
    const nav = typeof navigator !== 'undefined' ? (navigator as any) : null;
    if (nav?.gpu) {
      try {
        const adapter = await nav.gpu.requestAdapter();
        if (adapter) {
          const device = await adapter.requestDevice();
          device.addEventListener?.('uncapturederror', (e: any) => {
            console.error('[HaloEmoji WebGPU]', e?.error?.message ?? e);
          });
          const format = nav.gpu.getPreferredCanvasFormat();
          // Validate WGSL & pipeline BEFORE claiming the canvas context so WebGL2/Canvas2D fallback stays clean.
          const module = device.createShaderModule({ code: WGSL_SHADER });
          const compInfo = await module.getCompilationInfo?.();
          const hasShaderErr = compInfo?.messages?.some((m: any) => m.type === 'error');
          if (hasShaderErr) {
            console.warn('[HaloEmoji WebGPU] WGSL compilation error, falling back to WebGL2:', compInfo.messages);
            throw new Error('WGSL compilation failed');
          }
          const pipeline = await device.createRenderPipelineAsync({
            layout: 'auto',
            vertex: { module, entryPoint: 'vs' },
            fragment: { module, entryPoint: 'fs', targets: [{ format }] },
            primitive: { topology: 'triangle-list' },
          });
          const ctx = canvas.getContext('webgpu') as any;
          if (ctx) {
            ctx.configure({ device, format, alphaMode: 'opaque' });
            const sampler = device.createSampler({ magFilter: 'linear', minFilter: 'linear' });
            const uniformBuffer = device.createBuffer({
              size: 160,
              usage: 0x0040 | 0x0008, // UNIFORM | COPY_DST
            });
            const info = adapter.info?.description || adapter.info?.architecture || 'WebGPU Hardware Adapter';
            const comp = new GPUCompositor(canvas, 'webgpu', info);
            comp.gpuDevice = device;
            comp.gpuCtx = ctx;
            comp.gpuPipeline = pipeline;
            comp.gpuSampler = sampler;
            comp.gpuUniformBuffer = uniformBuffer;
            return comp;
          }
        }
      } catch {
        // Fall through to WebGL2
      }
    }

    // 2. Fallback to WebGL2
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, premultipliedAlpha: false });
    if (gl) {
      const comp = new GPUCompositor(canvas, 'webgl2', gl.getParameter(gl.RENDERER) || 'WebGL2');
      if (comp.initWebGL2(gl)) return comp;
    }

    // 3. Graceful Canvas2D fallback
    const comp = new GPUCompositor(canvas, 'canvas2d', 'Canvas2D Software Fallback');
    comp.c2d = canvas.getContext('2d');
    return comp;
  }

  private initWebGL2(gl: WebGL2RenderingContext): boolean {
    const compile = (type: number, src: string) => {
      const sh = gl.createShader(type);
      if (!sh) return null;
      gl.shaderSource(sh, src);
      gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) return null;
      return sh;
    };
    const vs = compile(gl.VERTEX_SHADER, GLSL_VERT);
    const fs = compile(gl.FRAGMENT_SHADER, GLSL_FRAG);
    if (!vs || !fs) return false;
    const prog = gl.createProgram();
    if (!prog) return false;
    gl.attachShader(prog, vs);
    gl.attachShader(prog, fs);
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return false;

    this.gl = gl;
    this.glProg = prog;
    this.glVao = gl.createVertexArray();

    const makeTex = () => {
      const t = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, t);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      return t;
    };
    this.glSceneTex = makeTex();
    this.glLightTex = makeTex();

    const names = [
      'uScene', 'uLight', 'uSize', 'uTime', 'uBloomRadius', 'uBloomStrength', 'uChromaSpread',
      'uDistortKind', 'uDistortCenter', 'uDistortRadius', 'uDistortStrength', 'uDistortWidth',
      'uColorKind', 'uColorStrength', 'uTint',
      'uGenKind', 'uGenCenter', 'uGenRadius', 'uGenStrength', 'uGenWidth', 'uColorA', 'uColorB',
    ];
    for (const n of names) this.glLocs[n] = gl.getUniformLocation(prog, n);
    return true;
  }

  private ensureWebGPUTextures(w: number, h: number): void {
    if (this.texW === w && this.texH === h && this.gpuBindGroup) return;
    this.gpuSceneTex?.destroy();
    this.gpuLightTex?.destroy();
    const desc = {
      size: [w, h, 1],
      format: 'rgba8unorm',
      usage: 0x04 | 0x02 | 0x10, // TEXTURE_BINDING | COPY_DST | RENDER_ATTACHMENT
    };
    this.gpuSceneTex = this.gpuDevice.createTexture(desc);
    this.gpuLightTex = this.gpuDevice.createTexture(desc);
    this.gpuBindGroup = this.gpuDevice.createBindGroup({
      layout: this.gpuPipeline.getBindGroupLayout(0),
      entries: [
        { binding: 0, resource: this.gpuSampler },
        { binding: 1, resource: this.gpuSceneTex.createView() },
        { binding: 2, resource: this.gpuLightTex.createView() },
        { binding: 3, resource: { buffer: this.gpuUniformBuffer } },
      ],
    });
    this.texW = w;
    this.texH = h;
  }

  present(sceneCanvas: HTMLCanvasElement, lightCanvas: HTMLCanvasElement, uniforms: PostProcessUniforms): void {
    const pw = sceneCanvas.width;
    const ph = sceneCanvas.height;
    if (this.canvas.width !== pw || this.canvas.height !== ph) {
      this.canvas.width = pw;
      this.canvas.height = ph;
    }

    if (this.backend === 'webgpu' && this.gpuDevice && this.gpuCtx) {
      this.ensureWebGPUTextures(pw, ph);
      this.gpuDevice.queue.copyExternalImageToTexture({ source: sceneCanvas }, { texture: this.gpuSceneTex }, [pw, ph]);
      this.gpuDevice.queue.copyExternalImageToTexture({ source: lightCanvas }, { texture: this.gpuLightTex }, [pw, ph]);

      const dpr = pw / Math.max(uniforms.width, 1);
      const data = new Float32Array(40);
      data[0] = pw; data[1] = ph; data[2] = uniforms.time; data[3] = uniforms.bloomRadius * dpr;
      data[4] = uniforms.bloomStrength; data[5] = uniforms.chromaSpread; data[6] = uniforms.distortKind; data[7] = uniforms.distortSeed;
      data[8] = uniforms.distortCenterX * dpr; data[9] = uniforms.distortCenterY * dpr; data[10] = uniforms.distortRadius * dpr; data[11] = uniforms.distortStrength;
      data[12] = uniforms.distortWidth * dpr; data[13] = uniforms.colorKind; data[14] = uniforms.colorStrength; data[15] = uniforms.colorWidth * dpr;
      data[16] = uniforms.tint.r; data[17] = uniforms.tint.g; data[18] = uniforms.tint.b; data[19] = uniforms.tint.a;
      data[20] = uniforms.genKind; data[21] = uniforms.genRadius * dpr; data[22] = uniforms.genStrength; data[23] = uniforms.genWidth * dpr;
      data[24] = uniforms.genCenterX * dpr; data[25] = uniforms.genCenterY * dpr; data[26] = uniforms.genSeed; data[27] = 0;
      data[28] = uniforms.colorA.r; data[29] = uniforms.colorA.g; data[30] = uniforms.colorA.b; data[31] = uniforms.colorA.a;
      data[32] = uniforms.colorB.r; data[33] = uniforms.colorB.g; data[34] = uniforms.colorB.b; data[35] = uniforms.colorB.a;

      this.gpuDevice.queue.writeBuffer(this.gpuUniformBuffer, 0, data);

      const encoder = this.gpuDevice.createCommandEncoder();
      const pass = encoder.beginRenderPass({
        colorAttachments: [{
          view: this.gpuCtx.getCurrentTexture().createView(),
          loadOp: 'clear',
          storeOp: 'store',
          clearValue: { r: 0, g: 0, b: 0, a: 1 },
        }],
      });
      pass.setPipeline(this.gpuPipeline);
      pass.setBindGroup(0, this.gpuBindGroup);
      pass.draw(3);
      pass.end();
      this.gpuDevice.queue.submit([encoder.finish()]);
      return;
    }

    if (this.backend === 'webgl2' && this.gl && this.glProg) {
      const gl = this.gl;
      const dpr = pw / Math.max(uniforms.width, 1);
      gl.viewport(0, 0, pw, ph);
      gl.useProgram(this.glProg);
      gl.bindVertexArray(this.glVao);

      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.glSceneTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, sceneCanvas);
      gl.uniform1i(this.glLocs.uScene ?? null, 0);

      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.glLightTex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, lightCanvas);
      gl.uniform1i(this.glLocs.uLight ?? null, 1);

      gl.uniform2f(this.glLocs.uSize ?? null, pw, ph);
      gl.uniform1f(this.glLocs.uTime ?? null, uniforms.time);
      gl.uniform1f(this.glLocs.uBloomRadius ?? null, uniforms.bloomRadius * dpr);
      gl.uniform1f(this.glLocs.uBloomStrength ?? null, uniforms.bloomStrength);
      gl.uniform1f(this.glLocs.uChromaSpread ?? null, uniforms.chromaSpread);
      gl.uniform1f(this.glLocs.uDistortKind ?? null, uniforms.distortKind);
      gl.uniform2f(this.glLocs.uDistortCenter ?? null, uniforms.distortCenterX * dpr, uniforms.distortCenterY * dpr);
      gl.uniform1f(this.glLocs.uDistortRadius ?? null, uniforms.distortRadius * dpr);
      gl.uniform1f(this.glLocs.uDistortStrength ?? null, uniforms.distortStrength);
      gl.uniform1f(this.glLocs.uDistortWidth ?? null, uniforms.distortWidth * dpr);
      gl.uniform1f(this.glLocs.uColorKind ?? null, uniforms.colorKind);
      gl.uniform1f(this.glLocs.uColorStrength ?? null, uniforms.colorStrength);
      gl.uniform4f(this.glLocs.uTint ?? null, uniforms.tint.r, uniforms.tint.g, uniforms.tint.b, uniforms.tint.a);
      gl.uniform1f(this.glLocs.uGenKind ?? null, uniforms.genKind);
      gl.uniform2f(this.glLocs.uGenCenter ?? null, uniforms.genCenterX * dpr, uniforms.genCenterY * dpr);
      gl.uniform1f(this.glLocs.uGenRadius ?? null, uniforms.genRadius * dpr);
      gl.uniform1f(this.glLocs.uGenStrength ?? null, uniforms.genStrength);
      gl.uniform1f(this.glLocs.uGenWidth ?? null, uniforms.genWidth * dpr);
      gl.uniform4f(this.glLocs.uColorA ?? null, uniforms.colorA.r, uniforms.colorA.g, uniforms.colorA.b, uniforms.colorA.a);
      gl.uniform4f(this.glLocs.uColorB ?? null, uniforms.colorB.r, uniforms.colorB.g, uniforms.colorB.b, uniforms.colorB.a);

      gl.drawArrays(gl.TRIANGLES, 0, 3);
      return;
    }

    // Canvas2D fallback
    if (this.c2d) {
      this.c2d.globalCompositeOperation = 'source-over';
      this.c2d.drawImage(sceneCanvas, 0, 0);
      this.c2d.globalCompositeOperation = 'lighter';
      this.c2d.drawImage(lightCanvas, 0, 0);
      this.c2d.globalCompositeOperation = 'source-over';
    }
  }

  dispose(): void {
    this.gpuSceneTex?.destroy();
    this.gpuLightTex?.destroy();
    this.gpuUniformBuffer?.destroy();
    this.gpuDevice?.destroy();
    if (this.gl) {
      this.gl.deleteTexture(this.glSceneTex);
      this.gl.deleteTexture(this.glLightTex);
      this.gl.deleteProgram(this.glProg);
    }
  }
}
