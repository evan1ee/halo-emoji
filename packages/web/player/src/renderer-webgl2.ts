// Draws one `FrameList` with WebGL 2, matching renderer.ts (WebGPU) and HaloFXVisual/EffectMetalCompositor.swift.
// All offscreen FBO passes run in top-left native coordinates so gl_FragCoord.xy, scissor rects, and blits match
// WebGPU directly; only the final toneMap pass flips Y onto the default canvas framebuffer.
import type { Engine, Frame } from "./engine.ts";
import { ARTWORK_SIDE, EMOJI_LEVELS, EMOJI_PIXELS, rasterize } from "./emoji.ts";
import type { Renderer } from "./renderer-types.ts";

const SHAPE_WORDS = 20, SPRITE_WORDS = 52, PASS_WORDS = 20, POST_WORDS = 24;
const PLACE_WORDS = 48, SCENE_WORDS = 44, SCENE_BYTES = SCENE_WORDS * 4, LIQUID_WORDS = 20;
const BLOOM_LEVELS = 5;
const DATA_TEX_WIDTH = 1024;
const LIGHTS_BYTES = 400;

const BIND_LIGHTS = 0, BIND_SCENE = 1, BIND_PASS = 2, BIND_BATCH = 3, BIND_POST = 4, BIND_LIQUID = 5;

const HEADER = "#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2DArray;\n";

function compileShader(gl: WebGL2RenderingContext, type: number, source: string, label: string): WebGLShader {
  const shader = gl.createShader(type);
  if (!shader) throw new Error(`WebGL 2 failed to create shader: ${label}`);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(shader) ?? "unknown error";
    gl.deleteShader(shader);
    throw new Error(`WebGL 2 shader compile error (${label}): ${log}`);
  }
  return shader;
}

function linkProgram(
  gl: WebGL2RenderingContext,
  vertexSrc: string,
  fragmentSrc: string,
  label: string,
  blockBindings: [string, number][],
  uniformUnits: [string, number][],
): WebGLProgram {
  const vs = compileShader(gl, gl.VERTEX_SHADER, vertexSrc, `${label}:vs`);
  const fs = compileShader(gl, gl.FRAGMENT_SHADER, fragmentSrc, `${label}:fs`);
  const program = gl.createProgram();
  if (!program) throw new Error(`WebGL 2 failed to create program: ${label}`);
  gl.attachShader(program, vs);
  gl.attachShader(program, fs);
  gl.linkProgram(program);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(program) ?? "unknown error";
    gl.deleteProgram(program);
    throw new Error(`WebGL 2 program link error (${label}): ${log}`);
  }
  for (const [name, binding] of blockBindings) {
    const index = gl.getUniformBlockIndex(program, name);
    if (index !== gl.INVALID_INDEX) gl.uniformBlockBinding(program, index, binding);
  }
  gl.useProgram(program);
  for (const [name, unit] of uniformUnits) {
    const loc = gl.getUniformLocation(program, name);
    if (loc) gl.uniform1i(loc, unit);
  }
  return program;
}

interface DataTex {
  tex: WebGLTexture;
  width: number;
  height: number;
  data: Float32Array;
}

interface Target {
  tex: WebGLTexture;
  fbo: WebGLFramebuffer;
  width: number;
  height: number;
}

export async function createWebGL2Renderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL): Promise<Renderer> {
  const raw = canvas.getContext("webgl2", {
    alpha: true,
    premultipliedAlpha: true,
    antialias: false,
    depth: false,
    stencil: false,
    preserveDrawingBuffer: true,
  });
  if (!raw) throw new Error("WebGL 2 is not available");
  const gl: WebGL2RenderingContext = raw;
  if (!gl.getExtension("EXT_color_buffer_float") || !gl.getExtension("OES_texture_float_linear")) {
    throw new Error("WebGL 2 float render targets are not available");
  }

  const align = gl.getParameter(gl.UNIFORM_BUFFER_OFFSET_ALIGNMENT) as number;
  const sceneStride = Math.max(256, Math.ceil(SCENE_BYTES / align) * align);

  const source = async (name: string) => (await (await fetch(new URL(name, shaders))).text());
  const [lightsCode, sceneCode, shapesCode, elementalCode, figuresCode, spritesCode, liquidCode, passesCode, glyphCode] =
    await Promise.all([
      "lights.glsl", "scene.glsl", "shapes.glsl", "elemental.glsl", "figures.glsl",
      "sprites.glsl", "liquid.glsl", "passes.glsl", "glyph.glsl",
    ].map(source));

  const shapeShared = lightsCode + "\n" + sceneCode + "\n" + shapesCode + "\n" + elementalCode + "\n" + figuresCode;
  const shapeBlocks: [string, number][] = [["Lights", BIND_LIGHTS], ["SceneBlock", BIND_SCENE]];
  const shapeUnits: [string, number][] = [
    ["u_shapes", 0], ["u_points", 1], ["u_puffs", 2], ["u_flames", 3], ["u_puffNormals", 4], ["u_noise", 5],
  ];
  const makeShapeProgram = (family: string, def: string) => {
    const program = linkProgram(
      gl,
      `${HEADER}#define STAGE_VERTEX\n#define ${def}\n${shapeShared}`,
      `${HEADER}#define STAGE_FRAGMENT\n#define ${def}\n${shapeShared}`,
      `shape:${family}`,
      shapeBlocks,
      shapeUnits,
    );
    return {
      program,
      viewport: gl.getUniformLocation(program, "u_viewport"),
      baseInstance: gl.getUniformLocation(program, "u_baseInstance"),
    };
  };
  const shapePrograms = {
    plain: makeShapeProgram("plain", "SHAPE_FAMILY_PLAIN"),
    puff: makeShapeProgram("puff", "SHAPE_FAMILY_PUFF"),
    elemental: makeShapeProgram("elemental", "SHAPE_FAMILY_ELEMENTAL"),
    blade: makeShapeProgram("blade", "SHAPE_FAMILY_BLADE"),
    chain: makeShapeProgram("chain", "SHAPE_FAMILY_CHAIN"),
  };

  const spriteShared = lightsCode + "\n" + sceneCode + "\n" + spritesCode;
  const spriteProgram = linkProgram(
    gl,
    `${HEADER}#define STAGE_VERTEX\n${spriteShared}`,
    `${HEADER}#define STAGE_FRAGMENT\n${spriteShared}`,
    "sprites",
    [["Lights", BIND_LIGHTS], ["SceneBlock", BIND_SCENE]],
    [["u_sprites", 0], ["u_sprite", 1]],
  );
  const spriteBaseInstance = gl.getUniformLocation(spriteProgram, "u_baseInstance");

  const liquidShared = lightsCode + "\n" + sceneCode + "\n" + liquidCode;
  const liquidProgram = linkProgram(
    gl,
    `${HEADER}#define STAGE_VERTEX\n${liquidShared}`,
    `${HEADER}#define STAGE_FRAGMENT\n${liquidShared}`,
    "liquid",
    [["Lights", BIND_LIGHTS], ["SceneBlock", BIND_SCENE], ["LiquidBlock", BIND_LIQUID]],
    [["u_tops", 0], ["u_drops", 1], ["u_behind", 2]],
  );

  const makePass = (label: string, def: string) => linkProgram(
    gl,
    `${HEADER}#define STAGE_VERTEX\n#define ${def}\n${passesCode}`,
    `${HEADER}#define STAGE_FRAGMENT\n#define ${def}\n${passesCode}`,
    `pass:${label}`,
    [["PassBlock", BIND_PASS], ["BatchBlock", BIND_BATCH], ["PostBlock", BIND_POST]],
    [["u_src", 0], ["u_other", 1], ["u_noise", 2]],
  );
  const passPrograms = {
    generate: makePass("generate", "PASS_GENERATE"),
    distort: makePass("distort", "PASS_DISTORT"),
    color: makePass("color", "PASS_COLOR"),
    extract: makePass("extract", "PASS_BLOOM_EXTRACT"),
    down: makePass("down", "PASS_BLOOM_DOWN"),
    up: makePass("up", "PASS_BLOOM_UP"),
    tone: makePass("tone", "PASS_TONEMAP"),
  };

  const enlargeProgram = linkProgram(
    gl,
    `${HEADER}#define STAGE_VERTEX\n${glyphCode}`,
    `${HEADER}#define STAGE_FRAGMENT\n${glyphCode}`,
    "glyph:enlarge",
    [],
    [["u_artwork", 0]],
  );
  const halveProgram = linkProgram(
    gl,
    `${HEADER}#define STAGE_VERTEX\n#define GLYPH_HALVE\n${glyphCode}`,
    `${HEADER}#define STAGE_FRAGMENT\n#define GLYPH_HALVE\n${glyphCode}`,
    "glyph:halve",
    [],
    [["u_artwork", 0]],
  );

  const vao = gl.createVertexArray()!;
  gl.bindVertexArray(vao);
  gl.disable(gl.CULL_FACE);
  gl.disable(gl.DEPTH_TEST);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);

  const makeSampler = (minFilter: number, magFilter: number, wrap: number) => {
    const s = gl.createSampler()!;
    gl.samplerParameteri(s, gl.TEXTURE_MIN_FILTER, minFilter);
    gl.samplerParameteri(s, gl.TEXTURE_MAG_FILTER, magFilter);
    gl.samplerParameteri(s, gl.TEXTURE_WRAP_S, wrap);
    gl.samplerParameteri(s, gl.TEXTURE_WRAP_T, wrap);
    return s;
  };
  const clampSampler = makeSampler(gl.LINEAR, gl.LINEAR, gl.CLAMP_TO_EDGE);
  const clampMipSampler = makeSampler(gl.LINEAR_MIPMAP_LINEAR, gl.LINEAR, gl.CLAMP_TO_EDGE);
  const mirrorSampler = makeSampler(gl.LINEAR, gl.LINEAR, gl.MIRRORED_REPEAT);
  const wrapSampler = makeSampler(gl.LINEAR, gl.LINEAR, gl.REPEAT);
  const nearestSampler = makeSampler(gl.NEAREST, gl.NEAREST, gl.CLAMP_TO_EDGE);

  function bindTex(unit: number, tex: WebGLTexture, target: number, sampler: WebGLSampler) {
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(target, tex);
    gl.bindSampler(unit, sampler);
  }

  function makeArrayTexture(width: number, height: number, layers: number, pixels: Uint8Array) {
    const tex = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, tex);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);
    gl.texImage3D(gl.TEXTURE_2D_ARRAY, 0, gl.RGBA8, width, height, layers, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return tex;
  }

  function make2DTexture(width: number, height: number, pixels: Uint8Array) {
    const tex = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixels);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
    return tex;
  }

  const puffsTex = makeArrayTexture(128, 128, 4, engine.texture(0, 128 * 128 * 4 * 4));
  const puffNormalsTex = makeArrayTexture(128, 128, 4, engine.texture(1, 128 * 128 * 4 * 4));
  const flamesTex = makeArrayTexture(64, 128, 16, engine.texture(2, 64 * 128 * 4 * 16));
  const noiseTex = make2DTexture(64, 64, engine.texture(3, 64 * 64 * 4));

  // Reusable FBOs and scratch texture for mipmap generation without feedback loops.
  const glyphWorkFbo = gl.createFramebuffer()!;
  const glyphScratchFbo = gl.createFramebuffer()!;
  const glyphScratchTex = gl.createTexture()!;
  gl.bindTexture(gl.TEXTURE_2D, glyphScratchTex);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, EMOJI_PIXELS >> 1, EMOJI_PIXELS >> 1);
  gl.bindFramebuffer(gl.FRAMEBUFFER, glyphScratchFbo);
  gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, glyphScratchTex, 0);

  const artworkTex = gl.createTexture()!;
  gl.bindTexture(gl.TEXTURE_2D, artworkTex);
  gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, ARTWORK_SIDE, ARTWORK_SIDE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

  const emojiTextures: WebGLTexture[] = [];
  function emojiTexture(index: number): WebGLTexture {
    if (!emojiTextures[index]) {
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 1);
      gl.bindTexture(gl.TEXTURE_2D, artworkTex);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, rasterize(engine.emoji(index)));
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, 0);

      const made = gl.createTexture()!;
      gl.bindTexture(gl.TEXTURE_2D, made);
      gl.texStorage2D(gl.TEXTURE_2D, EMOJI_LEVELS, gl.RGBA8, EMOJI_PIXELS, EMOJI_PIXELS);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

      gl.disable(gl.BLEND);
      gl.disable(gl.SCISSOR_TEST);

      // Level 0: rebuild edges from 256x256 artwork into 768x768.
      gl.bindFramebuffer(gl.FRAMEBUFFER, glyphWorkFbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, made, 0);
      gl.viewport(0, 0, EMOJI_PIXELS, EMOJI_PIXELS);
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.useProgram(enlargeProgram);
      bindTex(0, artworkTex, gl.TEXTURE_2D, clampSampler);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

      // Levels 1..EMOJI_LEVELS-1: halve into scratch FBO, then blit into made level i (avoids feedback loop).
      gl.useProgram(halveProgram);
      for (let i = 1; i < EMOJI_LEVELS; i++) {
        const w = Math.max(1, EMOJI_PIXELS >> i);
        gl.bindTexture(gl.TEXTURE_2D, made);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_BASE_LEVEL, i - 1);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, i - 1);

        gl.bindFramebuffer(gl.FRAMEBUFFER, glyphScratchFbo);
        gl.viewport(0, 0, w, w);
        gl.clearColor(0, 0, 0, 0);
        gl.clear(gl.COLOR_BUFFER_BIT);
        bindTex(0, made, gl.TEXTURE_2D, clampSampler);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

        gl.bindFramebuffer(gl.FRAMEBUFFER, glyphWorkFbo);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, made, i);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, glyphScratchFbo);
        gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, glyphWorkFbo);
        gl.blitFramebuffer(0, 0, w, w, 0, 0, w, w, gl.COLOR_BUFFER_BIT, gl.NEAREST);
      }

      gl.bindTexture(gl.TEXTURE_2D, made);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_BASE_LEVEL, 0);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, EMOJI_LEVELS - 1);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      emojiTextures[index] = made;
    }
    return emojiTextures[index];
  }

  // Reusable UBOs.
  const ubos = new Map<string, { buf: WebGLBuffer; size: number }>();
  function uploadUBO(name: string, bytes: Uint8Array | Uint32Array | Float32Array, minSize: number) {
    const view = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    let entry = ubos.get(name);
    const needed = Math.max(view.byteLength, minSize);
    if (!entry || entry.size < needed) {
      if (entry) gl.deleteBuffer(entry.buf);
      const buf = gl.createBuffer()!;
      const size = Math.ceil(needed / 16) * 16;
      gl.bindBuffer(gl.UNIFORM_BUFFER, buf);
      gl.bufferData(gl.UNIFORM_BUFFER, size, gl.DYNAMIC_DRAW);
      entry = { buf, size };
      ubos.set(name, entry);
    } else {
      gl.bindBuffer(gl.UNIFORM_BUFFER, entry.buf);
    }
    if (view.byteLength) gl.bufferSubData(gl.UNIFORM_BUFFER, 0, view);
    return entry.buf;
  }

  const darkLightsData = new Uint32Array(100);
  const darkLightsUBO = uploadUBO("dark", darkLightsData, LIGHTS_BYTES);
  const batchScratch = new Uint32Array(4 + 8 * PASS_WORDS);
  const postScratch = new Float32Array(12);

  // Reusable float data textures.
  const dataTextures = new Map<string, DataTex>();
  function uploadRGBA32F(name: string, parts: Uint32Array[], width: number, minTexels = 1): WebGLTexture {
    const totalFloats = parts.reduce((sum, p) => sum + p.length, 0);
    const texels = Math.max(Math.ceil(totalFloats / 4), minTexels);
    const height = Math.max(1, Math.ceil(texels / width));
    let entry = dataTextures.get(name);
    if (!entry || entry.width !== width || entry.height < height) {
      if (entry) gl.deleteTexture(entry.tex);
      const tex = gl.createTexture()!;
      const allocHeight = Math.max(height, entry ? Math.ceil(entry.height * 1.5) : height);
      const data = new Float32Array(width * allocHeight * 4);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, width, allocHeight, 0, gl.RGBA, gl.FLOAT, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      entry = { tex, width, height: allocHeight, data };
      dataTextures.set(name, entry);
    }
    let at = 0;
    for (const part of parts) {
      if (part.length) {
        const f = new Float32Array(part.buffer, part.byteOffset, part.length);
        entry.data.set(f, at);
        at += part.length;
      }
    }
    const uploadRows = Math.max(1, Math.ceil(Math.max(at, 4) / (width * 4)));
    gl.bindTexture(gl.TEXTURE_2D, entry.tex);
    gl.texSubImage2D(
      gl.TEXTURE_2D, 0, 0, 0, width, uploadRows, gl.RGBA, gl.FLOAT,
      entry.data.subarray(0, width * uploadRows * 4),
    );
    return entry.tex;
  }

  function uploadR32F(name: string, part: Uint32Array): WebGLTexture {
    const count = Math.max(1, part.length);
    let entry = dataTextures.get(name);
    if (!entry || entry.width < count) {
      if (entry) gl.deleteTexture(entry.tex);
      const tex = gl.createTexture()!;
      const width = Math.max(count, entry ? Math.ceil(entry.width * 1.5) : count);
      const data = new Float32Array(width);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.R32F, width, 1, 0, gl.RED, gl.FLOAT, null);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      entry = { tex, width, height: 1, data };
      dataTextures.set(name, entry);
    }
    if (part.length) {
      const f = new Float32Array(part.buffer, part.byteOffset, part.length);
      entry.data.set(f, 0);
    }
    gl.bindTexture(gl.TEXTURE_2D, entry.tex);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, count, 1, gl.RED, gl.FLOAT, entry.data.subarray(0, count));
    return entry.tex;
  }

  // Render targets.
  let targets: { width: number; height: number; scene: Target[]; bloom: Target[] } | undefined;
  function makeTarget(width: number, height: number): Target {
    const tex = gl.createTexture()!;
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.texStorage2D(gl.TEXTURE_2D, 1, gl.RGBA16F, width, height);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    const fbo = gl.createFramebuffer()!;
    gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
    const status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    if (status !== gl.FRAMEBUFFER_COMPLETE) {
      throw new Error(`WebGL 2 incomplete HDR framebuffer: 0x${status.toString(16)}`);
    }
    return { tex, fbo, width, height };
  }
  function destroyTarget(t: Target) {
    gl.deleteFramebuffer(t.fbo);
    gl.deleteTexture(t.tex);
  }
  function sized(width: number, height: number) {
    if (targets?.width !== width || targets.height !== height) {
      targets?.scene.concat(targets.bloom).forEach(destroyTarget);
      targets = {
        width,
        height,
        scene: [makeTarget(width, height), makeTarget(width, height), makeTarget(width, height)],
        bloom: Array.from({ length: BLOOM_LEVELS }, (_, i) => makeTarget(Math.max(1, width >> (i + 2)), Math.max(1, height >> (i + 2)))),
      };
    }
    return targets;
  }

  let errorCount = 0;
  function drainErrors() {
    while (gl.getError() !== gl.NO_ERROR) errorCount++;
  }

  function setBlend(mode: "none" | "over" | "add") {
    if (mode === "none") {
      gl.disable(gl.BLEND);
    } else if (mode === "over") {
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    } else {
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE);
    }
  }

  function clearTarget(t: Target) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, t.fbo);
    gl.viewport(0, 0, t.width, t.height);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  let disposed = false;
  let lost = false;
  const lossListeners = new Set<(reason: string) => void>();
  const handleContextLost = (event: Event) => {
    event.preventDefault();
    if (disposed) return;
    lost = true;
    for (const listener of lossListeners) listener("WebGL 2 context lost");
  };
  const handleContextRestored = () => {
    if (!disposed) lost = false;
  };
  canvas.addEventListener("webglcontextlost", handleContextLost);
  canvas.addEventListener("webglcontextrestored", handleContextRestored);

  return {
    backend: "webgl2",
    getErrors: () => errorCount,
    isLost: () => lost,
    onContextLost(listener: (reason: string) => void) {
      lossListeners.add(listener);
      return () => { lossListeners.delete(listener); };
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      canvas.removeEventListener("webglcontextlost", handleContextLost);
      canvas.removeEventListener("webglcontextrestored", handleContextRestored);
      lossListeners.clear();
      targets?.scene.concat(targets.bloom).forEach(destroyTarget);
      targets = undefined;
      for (const entry of ubos.values()) gl.deleteBuffer(entry.buf);
      ubos.clear();
      gl.deleteBuffer(darkLightsUBO);
      for (const entry of dataTextures.values()) gl.deleteTexture(entry.tex);
      dataTextures.clear();
      for (const tex of [puffsTex, puffNormalsTex, flamesTex, noiseTex, glyphScratchTex, artworkTex]) {
        gl.deleteTexture(tex);
      }
      for (const tex of emojiTextures) {
        if (tex) gl.deleteTexture(tex);
      }
      emojiTextures.length = 0;
      for (const fbo of [glyphWorkFbo, glyphScratchFbo]) gl.deleteFramebuffer(fbo);
      for (const s of [clampSampler, clampMipSampler, mirrorSampler, wrapSampler, nearestSampler]) gl.deleteSampler(s);
      for (const p of Object.values(shapePrograms)) gl.deleteProgram(p.program);
      gl.deleteProgram(spriteProgram);
      gl.deleteProgram(liquidProgram);
      for (const p of Object.values(passPrograms)) gl.deleteProgram(p);
      gl.deleteProgram(enlargeProgram);
      gl.deleteProgram(halveProgram);
      gl.deleteVertexArray(vao);
    },
    async waitIdle() {
      if (disposed || lost) return;
      gl.finish();
    },
    draw(frame: Frame, width: number, height: number) {
      if (disposed || lost) return;
      gl.bindVertexArray(vao);
      gl.disable(gl.CULL_FACE);
      gl.disable(gl.DEPTH_TEST);
      const target = sized(width, height);
      const layers = [frame.below, frame.back, frame.light, frame.shadows, frame.front, frame.vignettes];
      const [below, back, light, shadows, front, vignettes] = layers;

      const shapesTex = uploadRGBA32F("shapes", layers, DATA_TEX_WIDTH, 5);
      const pointsTex = uploadRGBA32F("points", [frame.points], DATA_TEX_WIDTH, 1);
      const spritesTex = uploadRGBA32F("sprites", [frame.characters, frame.glyphs], DATA_TEX_WIDTH, 13);
      const lightsUBO = uploadUBO("lights", frame.lights, LIGHTS_BYTES);

      const placeCount = frame.places.length / PLACE_WORDS;
      const table = new Uint32Array(Math.max(placeCount, 1) * (sceneStride / 4));
      for (let i = 0; i < placeCount; i++) {
        table.set(frame.places.subarray(i * PLACE_WORDS + 4, (i + 1) * PLACE_WORDS), i * (sceneStride / 4));
      }
      const placesUBO = uploadUBO("places", table, sceneStride);

      const setPlace = (place: number) => {
        const [x, y, w, h] = frame.places.subarray(place * PLACE_WORDS, place * PLACE_WORDS + 4);
        gl.enable(gl.SCISSOR_TEST);
        gl.scissor(x, y, w, h);
        gl.bindBufferRange(gl.UNIFORM_BUFFER, BIND_SCENE, placesUBO, place * sceneStride, SCENE_BYTES);
      };

      const generate = (words: Uint32Array, additive: boolean) => {
        if (!words.length) return;
        gl.disable(gl.SCISSOR_TEST);
        setBlend(additive ? "add" : "over");
        gl.useProgram(passPrograms.generate);
        bindTex(2, noiseTex, gl.TEXTURE_2D, wrapSampler);
        for (let at = 0; at < words.length; at += PASS_WORDS) {
          const passUBO = uploadUBO("pass", words.subarray(at, at + PASS_WORDS), PASS_WORDS * 4);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_PASS, passUBO);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        }
      };

      let first = 0;
      const drawShapes = (words: Uint32Array, additive: boolean, tags?: Uint32Array) => {
        const count = words.length / SHAPE_WORDS;
        if (!count) return;
        const floats = new Float32Array(words.buffer, words.byteOffset, words.length);
        const familyOf = (i: number): keyof typeof shapePrograms => {
          const kind = floats[i * SHAPE_WORDS + 5];
          return kind > 15.5 ? "chain" : kind > 14.5 ? "blade" : kind > 9.5 ? "elemental" : kind > 4.5 && kind < 5.5 ? "puff" : "plain";
        };
        const placeOf = (i: number) => (tags?.length === count ? tags[i] : 0);
        setBlend(additive ? "add" : "over");
        gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_LIGHTS, lightsUBO);
        bindTex(0, shapesTex, gl.TEXTURE_2D, nearestSampler);
        bindTex(1, pointsTex, gl.TEXTURE_2D, nearestSampler);
        bindTex(2, puffsTex, gl.TEXTURE_2D_ARRAY, clampSampler);
        bindTex(3, flamesTex, gl.TEXTURE_2D_ARRAY, clampSampler);
        bindTex(4, puffNormalsTex, gl.TEXTURE_2D_ARRAY, clampSampler);
        bindTex(5, noiseTex, gl.TEXTURE_2D, wrapSampler);
        for (let start = 0; start < count;) {
          const fam = familyOf(start);
          const place = placeOf(start);
          let end = start + 1;
          while (end < count && familyOf(end) === fam && placeOf(end) === place) end++;
          const prog = shapePrograms[fam];
          gl.useProgram(prog.program);
          gl.uniform2f(prog.viewport, width, height);
          gl.uniform1i(prog.baseInstance, first + start);
          setPlace(place);
          gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, end - start);
          start = end;
        }
        first += count;
      };

      const characters = frame.characters.length / SPRITE_WORDS;
      const drawSprites = (words: Uint32Array, offset: number) => {
        const count = words.length / SPRITE_WORDS;
        if (!count) return;
        setBlend("over");
        gl.useProgram(spriteProgram);
        bindTex(0, spritesTex, gl.TEXTURE_2D, nearestSampler);
        for (let i = 0; i < count; i++) {
          const unlit = words[i * SPRITE_WORDS + 49];
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_LIGHTS, unlit ? darkLightsUBO : lightsUBO);
          setPlace(words[i * SPRITE_WORDS + 50]);
          gl.uniform1i(spriteBaseInstance, offset + i);
          bindTex(1, emojiTexture(words[i * SPRITE_WORDS + 48]), gl.TEXTURE_2D, clampMipSampler);
          gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, 1);
        }
      };

      const drawLiquids = (words: Uint32Array) => {
        if (!words.length) return;
        const [picture, , copy] = target.scene;
        for (let at = 0; at < words.length;) {
          const [x, y, w, h, cx, cy, cw, ch] = words.subarray(at, at + 8);
          at += 8;
          const ownUBO = uploadUBO("liquid", words.subarray(at, at + LIQUID_WORDS), LIQUID_WORDS * 4);
          at += LIQUID_WORDS;
          const placeUBO = uploadUBO("liquidPlace", words.subarray(at, at + SCENE_WORDS), SCENE_BYTES);
          at += SCENE_WORDS;
          const [tops, drops] = words.subarray(at, at + 2);
          at += 2;
          const topsTex = uploadR32F("liquidTops", words.subarray(at, at + tops));
          at += tops;
          const dropsTex = uploadRGBA32F("liquidDrops", [words.subarray(at, at + drops * 4)], Math.max(1, drops * 2), 1);
          at += drops * 4;
          if (cw) {
            gl.disable(gl.SCISSOR_TEST);
            gl.bindFramebuffer(gl.READ_FRAMEBUFFER, picture.fbo);
            gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, copy.fbo);
            gl.blitFramebuffer(cx, cy, cx + cw, cy + ch, cx, cy, cx + cw, cy + ch, gl.COLOR_BUFFER_BIT, gl.NEAREST);
          }
          gl.bindFramebuffer(gl.FRAMEBUFFER, picture.fbo);
          gl.viewport(0, 0, width, height);
          gl.enable(gl.SCISSOR_TEST);
          gl.scissor(x, y, w, h);
          setBlend(cw ? "none" : "over");
          gl.useProgram(liquidProgram);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_LIQUID, ownUBO);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_LIGHTS, lightsUBO);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_SCENE, placeUBO);
          bindTex(0, topsTex, gl.TEXTURE_2D, nearestSampler);
          bindTex(1, dropsTex, gl.TEXTURE_2D, nearestSampler);
          bindTex(2, cw ? copy.tex : noiseTex, gl.TEXTURE_2D, clampSampler);
          gl.drawArrays(gl.TRIANGLES, 0, 3);
        }
      };

      // Prepare any newly seen emoji textures before entering the scene pass so glyph FBOs/programs never leak.
      for (const spriteWords of [frame.characters, frame.glyphs]) {
        for (let i = 0; i < spriteWords.length / SPRITE_WORDS; i++) emojiTexture(spriteWords[i * SPRITE_WORDS + 48]);
      }

      // 1. The scene.
      clearTarget(target.scene[0]);
      generate(frame.behind, false);
      drawShapes(below, false);
      drawShapes(back, false, frame.backPlaces);
      drawShapes(light, true, frame.lightPlaces);
      if (frame.liquidsBehind.length) {
        drawLiquids(frame.liquidsBehind);
        gl.bindFramebuffer(gl.FRAMEBUFFER, target.scene[0].fbo);
        gl.viewport(0, 0, width, height);
      }
      drawShapes(shadows, false, frame.shadowPlaces);
      drawSprites(frame.characters, 0);
      drawShapes(front, false, frame.frontPlaces);
      drawSprites(frame.glyphs, characters);
      gl.disable(gl.SCISSOR_TEST);
      generate(frame.rings, true);
      drawShapes(vignettes, false);
      drawLiquids(frame.liquidsInFront);

      // 2. Distortion and colour passes, ping-ponging between scene[0] and scene[1].
      let [current, next] = target.scene;
      const post = frame.post;
      for (let at = 0; at < post.length;) {
        clearTarget(next);
        setBlend("none");
        if (post[at]) {
          batchScratch.fill(0);
          let n = 0;
          for (; at < post.length && post[at] && n < 8; at += POST_WORDS, n++) {
            batchScratch.set(post.subarray(at + 4, at + POST_WORDS), 4 + n * PASS_WORDS);
          }
          batchScratch[0] = n;
          const batchUBO = uploadUBO("batch", batchScratch, batchScratch.byteLength);
          gl.useProgram(passPrograms.distort);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_BATCH, batchUBO);
          bindTex(0, current.tex, gl.TEXTURE_2D, clampSampler);
          bindTex(2, noiseTex, gl.TEXTURE_2D, wrapSampler);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        } else {
          const passUBO = uploadUBO("pass", post.subarray(at + 4, at + POST_WORDS), PASS_WORDS * 4);
          gl.useProgram(passPrograms.color);
          gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_PASS, passUBO);
          bindTex(0, current.tex, gl.TEXTURE_2D, clampSampler);
          bindTex(2, noiseTex, gl.TEXTURE_2D, wrapSampler);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          at += POST_WORDS;
        }
        [current, next] = [next, current];
      }

      // 3. Bloom chain.
      const camera = new Float32Array(frame.camera.buffer, frame.camera.byteOffset, 5);
      const writePost = (tx: number, ty: number, offset: number, threshold: number, strength: number) => {
        postScratch[0] = tx;
        postScratch[1] = ty;
        postScratch[2] = offset;
        postScratch[3] = threshold;
        postScratch[4] = strength;
        postScratch[5] = 1;
        postScratch[6] = camera[0];
        postScratch[7] = camera[1];
        postScratch[8] = camera[2];
        postScratch[9] = camera[3];
        postScratch[10] = camera[4];
        postScratch[11] = 0;
        const postUBO = uploadUBO("post", postScratch, 48);
        gl.bindBufferBase(gl.UNIFORM_BUFFER, BIND_POST, postUBO);
      };

      let bloom: Target | undefined, strength = 0;
      if (frame.bloom.length) {
        const [value, share, threshold] = new Float32Array(frame.bloom.buffer, frame.bloom.byteOffset, 3);
        const chain = target.bloom;
        const step = (program: WebGLProgram, from: Target, to: Target, clear: boolean, offset: number, amount: number) => {
          if (clear) {
            clearTarget(to);
            setBlend("none");
          } else {
            gl.bindFramebuffer(gl.FRAMEBUFFER, to.fbo);
            gl.viewport(0, 0, to.width, to.height);
            gl.disable(gl.SCISSOR_TEST);
            setBlend("add");
          }
          gl.useProgram(program);
          writePost(1 / from.width, 1 / from.height, offset, threshold, amount);
          bindTex(0, from.tex, gl.TEXTURE_2D, clampSampler);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        };
        step(passPrograms.extract, current, chain[0], true, 0, 1);
        for (let level = 1; level < chain.length; level++) step(passPrograms.down, chain[level - 1], chain[level], true, 0, 1);
        for (let level = chain.length - 1; level > 0; level--) step(passPrograms.up, chain[level], chain[level - 1], false, 1, share);
        bloom = chain[0];
        strength = value;
      }

      // 4. Camera, bloom, and tone map onto the canvas (default framebuffer, flipped Y in vertex shader).
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      gl.viewport(0, 0, width, height);
      gl.disable(gl.SCISSOR_TEST);
      setBlend("none");
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.useProgram(passPrograms.tone);
      writePost(1 / width, 1 / height, 0, 0, strength);
      bindTex(0, current.tex, gl.TEXTURE_2D, mirrorSampler);
      bindTex(1, (bloom ?? current).tex, gl.TEXTURE_2D, mirrorSampler);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

      drainErrors();
    },
  };
}
