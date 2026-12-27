// Draws one `FrameList` with WebGPU (preferred) or WebGL 2 fallback, in the order of
// HaloFXVisual/EffectMetalCompositor.swift. No rules of its own.
import type { Engine, Frame } from "./engine.ts";
import { ARTWORK_SIDE, EMOJI_LEVELS, EMOJI_PIXELS, rasterize } from "./emoji.ts";
import type { Renderer, RendererOptions } from "./renderer-types.ts";
import { createWebGL2Renderer } from "./renderer-webgl2.ts";

export type { Renderer, RendererBackend, RendererOptions } from "./renderer-types.ts";

const HDR: GPUTextureFormat = "rgba16float";
const SHAPE_WORDS = 20, SPRITE_WORDS = 52, PASS_WORDS = 20, POST_WORDS = 24;
// A scene entry is a window of pixels and `SceneUniforms`; uniform offsets come in steps of 256 bytes.
const PLACE_WORDS = 48, SCENE_WORDS = 44, SCENE_BYTES = SCENE_WORDS * 4, SCENE_STRIDE = 256, LIQUID_WORDS = 20;

/** `FrameList.Bloom.levels`. */
const BLOOM_LEVELS = 5;

export async function selectRenderer<T>(
  options: RendererOptions | undefined,
  webgpu: () => Promise<T>,
  webgl2: () => Promise<T>,
): Promise<T> {
  const mode = options?.backend ?? "auto";
  if (mode === "webgl2") return webgl2();
  if (mode === "webgpu") return webgpu();
  try {
    return await webgpu();
  } catch (gpuError) {
    try {
      return await webgl2();
    } catch (glError) {
      const gpuMessage = gpuError instanceof Error ? gpuError.message : String(gpuError);
      const glMessage = glError instanceof Error ? glError.message : String(glError);
      throw new Error(`No supported GPU renderer available (WebGPU: ${gpuMessage}; WebGL 2: ${glMessage})`);
    }
  }
}

export async function createRenderer(
  canvas: HTMLCanvasElement,
  engine: Engine,
  shaders: URL,
  options?: RendererOptions,
): Promise<Renderer> {
  return selectRenderer(
    options,
    () => createWebGPURenderer(canvas, engine, shaders),
    () => createWebGL2Renderer(canvas, engine, new URL("webgl2/", shaders)),
  );
}

export async function createWebGPURenderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL): Promise<Renderer> {
  const adapter = await navigator.gpu?.requestAdapter();
  if (!adapter) throw new Error("WebGPU is not available");
  const device = await adapter.requestDevice();
  let errorCount = 0;
  device.addEventListener("uncapturederror", () => errorCount++);
  const context = canvas.getContext("webgpu")!;
  const output = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format: output, alphaMode: "premultiplied" });

  const source = async (name: string) => (await (await fetch(new URL(name, shaders))).text());
  const [lightsCode, sceneCode, shapesCode, elementalCode, figuresCode, spritesCode, liquidCode, passesCode, glyphCode] = await Promise.all(
    ["lights.wgsl", "scene.wgsl", "shapes.wgsl", "elemental.wgsl", "figures.wgsl", "sprites.wgsl", "liquid.wgsl", "passes.wgsl", "glyph.wgsl"]
      .map(source));
  device.pushErrorScope("validation");
  const shapesModule = device.createShaderModule({ code:
    "diagnostic(off, derivative_uniformity);\n" + lightsCode + sceneCode + shapesCode + elementalCode + figuresCode });
  const spritesModule = device.createShaderModule({ code: lightsCode + sceneCode + spritesCode });
  const liquidModule = device.createShaderModule({ code: lightsCode + sceneCode + liquidCode });
  const passesModule = device.createShaderModule({ code: passesCode });
  const glyphModule = device.createShaderModule({ code: glyphCode });

  const over: GPUBlendState = {
    color: { srcFactor: "one", dstFactor: "one-minus-src-alpha" }, alpha: { srcFactor: "one", dstFactor: "one-minus-src-alpha" },
  };
  const add: GPUBlendState = { color: { srcFactor: "one", dstFactor: "one" }, alpha: { srcFactor: "one", dstFactor: "one" } };
  const both = GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT;
  const uniform = (binding: number): GPUBindGroupLayoutEntry => ({ binding, visibility: both, buffer: { type: "uniform" } });
  const storage = (binding: number): GPUBindGroupLayoutEntry => ({ binding, visibility: both, buffer: { type: "read-only-storage" } });
  const texture = (binding: number, viewDimension: GPUTextureViewDimension = "2d"): GPUBindGroupLayoutEntry =>
    ({ binding, visibility: GPUShaderStage.FRAGMENT, texture: { viewDimension } });
  const sampling = (binding: number): GPUBindGroupLayoutEntry => ({ binding, visibility: GPUShaderStage.FRAGMENT, sampler: {} });
  const layout = (entries: GPUBindGroupLayoutEntry[]) => device.createBindGroupLayout({ entries });

  const shapeLayout = layout([uniform(0), storage(1), storage(2), uniform(3), texture(4, "2d-array"), texture(5, "2d-array"),
    texture(6, "2d-array"), sampling(7), texture(8), sampling(9),
    { binding: 10, visibility: both, buffer: { type: "uniform", hasDynamicOffset: true } }]);
  const spriteLayout = layout([storage(0), uniform(1), sampling(2),
    { binding: 3, visibility: both, buffer: { type: "uniform", hasDynamicOffset: true } }]);
  const emojiLayout = layout([texture(0)]);

  const pipeline = (module: GPUShaderModule, layouts: GPUBindGroupLayout[], fragment: string, format: GPUTextureFormat,
    blend?: GPUBlendState, vertex = "vertexMain") => device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: layouts }),
      vertex: { module, entryPoint: vertex },
      fragment: { module, entryPoint: fragment, targets: [{ format, blend }] },
      primitive: { topology: "triangle-strip" },
    });
  const shapes = [over, add].map((blend) => ({
    plain: pipeline(shapesModule, [shapeLayout], "shapeMain", HDR, blend),
    puff: pipeline(shapesModule, [shapeLayout], "puffMain", HDR, blend),
    elemental: pipeline(shapesModule, [shapeLayout], "elementalMain", HDR, blend),
    blade: pipeline(shapesModule, [shapeLayout], "bladeMain", HDR, blend, "bladeVertex"),
    chain: pipeline(shapesModule, [shapeLayout], "chainMain", HDR, blend, "chainVertex"),
  }));
  const sprites = pipeline(spritesModule, [spriteLayout, emojiLayout], "fragmentMain", HDR, over);

  const glyphLayout = layout([texture(0), sampling(1)]);
  const enlarge = pipeline(glyphModule, [glyphLayout], "enlarge", "rgba8unorm");
  const halve = pipeline(glyphModule, [glyphLayout], "halve", "rgba8unorm");

  const liquidLayout = layout([uniform(0), storage(1), storage(2), uniform(3), uniform(4), texture(5), sampling(6)]);
  // A liquid that bends the picture behind writes the whole pixel; one that can't is laid over it.
  const [bending, lying] = [undefined, over].map((blend) => device.createRenderPipeline({
    layout: device.createPipelineLayout({ bindGroupLayouts: [liquidLayout] }),
    vertex: { module: liquidModule, entryPoint: "vertexMain" },
    fragment: { module: liquidModule, entryPoint: "fragmentMain", targets: [{ format: HDR, blend }] },
    primitive: { topology: "triangle-list" },
  }));

  // Each fullscreen pipeline takes only the bindings its shader reads.
  const full = (fragment: string, entries: GPUBindGroupLayoutEntry[], format: GPUTextureFormat, blend?: GPUBlendState) => {
    const group = layout(entries);
    return { group, pipeline: pipeline(passesModule, [group], fragment, format, blend) };
  };
  const passes = {
    generate: full("generate", [uniform(0), texture(5), sampling(7)], HDR, over),
    ring: full("generate", [uniform(0), texture(5), sampling(7)], HDR, add),
    distort: full("distort", [uniform(1), texture(3), texture(5), sampling(6), sampling(7)], HDR),
    color: full("color", [uniform(0), texture(3), texture(5), sampling(6), sampling(7)], HDR),
    extract: full("bloomExtract", [uniform(2), texture(3), sampling(6)], HDR),
    down: full("bloomDown", [uniform(2), texture(3), sampling(6)], HDR),
    up: full("bloomUp", [uniform(2), texture(3), sampling(6)], HDR, add),
    tone: full("toneMap", [uniform(2), texture(3), texture(4), sampling(6)], output),
  };
  const failure = await device.popErrorScope();
  if (failure) throw new Error(failure.message);

  const clamp = device.createSampler({ magFilter: "linear", minFilter: "linear", mipmapFilter: "linear" });
  const mirror = device.createSampler({ magFilter: "linear", minFilter: "linear", addressModeU: "mirror-repeat", addressModeV: "mirror-repeat" });
  const wrap = device.createSampler({ magFilter: "linear", minFilter: "linear", addressModeU: "repeat", addressModeV: "repeat" });

  function image(width: number, height: number, layers: number, pixels: Uint8Array<ArrayBuffer>) {
    const made = device.createTexture({
      size: [width, height, layers], format: "rgba8unorm", usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
    });
    device.queue.writeTexture({ texture: made }, pixels, { bytesPerRow: width * 4, rowsPerImage: height }, [width, height, layers]);
    return made;
  }
  const puffs = image(128, 128, 4, engine.texture(0, 128 * 128 * 4 * 4));
  const puffNormals = image(128, 128, 4, engine.texture(1, 128 * 128 * 4 * 4));
  const flames = image(64, 128, 16, engine.texture(2, 64 * 128 * 4 * 16));
  const noise = image(64, 64, 1, engine.texture(3, 64 * 64 * 4));

  const emoji: GPUBindGroup[] = [];
  const emojiTextures: GPUTexture[] = [];
  function emojiGroup(index: number) {
    if (!emoji[index]) {
      const usage = GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.RENDER_ATTACHMENT;
      const artwork = device.createTexture({ size: [ARTWORK_SIDE, ARTWORK_SIDE], format: "rgba8unorm", usage: usage | GPUTextureUsage.COPY_DST });
      device.queue.copyExternalImageToTexture({ source: rasterize(engine.emoji(index)) }, { texture: artwork, premultipliedAlpha: true }, [ARTWORK_SIDE, ARTWORK_SIDE]);
      // Enlarged once with its edges rebuilt, then halved for the aura and for emoji drawn small.
      const made = device.createTexture({ size: [EMOJI_PIXELS, EMOJI_PIXELS], format: "rgba8unorm", mipLevelCount: EMOJI_LEVELS, usage });
      const level = (baseMipLevel: number) => made.createView({ baseMipLevel, mipLevelCount: 1 });
      const commands = device.createCommandEncoder();
      for (let i = 0; i < EMOJI_LEVELS; i++) {
        const pass = commands.beginRenderPass({ colorAttachments: [{ view: level(i), loadOp: "clear", storeOp: "store" }] });
        pass.setPipeline(i ? halve : enlarge);
        pass.setBindGroup(0, device.createBindGroup({ layout: glyphLayout,
          entries: [{ binding: 0, resource: i ? level(i - 1) : artwork.createView() }, { binding: 1, resource: clamp }] }));
        pass.draw(4);
        pass.end();
      }
      device.queue.submit([commands.finish()]);
      artwork.destroy();
      emojiTextures[index] = made;
      emoji[index] = device.createBindGroup({ layout: emojiLayout, entries: [{ binding: 0, resource: made.createView() }] });
    }
    return emoji[index];
  }

  // Buffers are kept by name and grow as needed.
  const buffers = new Map<string, GPUBuffer>();
  function write(name: string, parts: ArrayBufferView<ArrayBuffer>[], usage: number, minimum = 16) {
    const length = parts.reduce((sum, part) => sum + part.byteLength, 0);
    let buffer = buffers.get(name);
    if (!buffer || buffer.size < Math.max(length, minimum)) {
      buffer?.destroy();
      buffer = device.createBuffer({ size: Math.ceil(Math.max(length * 1.5, minimum) / 16) * 16, usage: usage | GPUBufferUsage.COPY_DST });
      buffers.set(name, buffer);
    }
    let at = 0;
    for (const part of parts) {
      if (part.byteLength) device.queue.writeBuffer(buffer, at, part);
      at += part.byteLength;
    }
    return buffer;
  }

  let targets: { width: number; height: number; scene: GPUTexture[]; bloom: GPUTexture[] } | undefined;
  function sized(width: number, height: number) {
    if (targets?.width !== width || targets.height !== height) {
      targets?.scene.concat(targets.bloom).forEach((each) => each.destroy());
      const make = (w: number, h: number) => device.createTexture({
        size: [w, h], format: HDR,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_SRC | GPUTextureUsage.COPY_DST,
      });
      targets = { width, height, scene: [make(width, height), make(width, height), make(width, height)],
        bloom: Array.from({ length: BLOOM_LEVELS }, (_, i) => make(Math.max(1, width >> (i + 2)), Math.max(1, height >> (i + 2)))) };
    }
    return targets;
  }

  let disposed = false;
  let lost = false;
  const lossListeners = new Set<(reason: string) => void>();
  void device.lost.then((info) => {
    if (disposed) return;
    lost = true;
    const reason = info.message || info.reason || "WebGPU device lost";
    for (const listener of lossListeners) listener(reason);
  });

  return {
    backend: "webgpu",
    device,
    waitIdle: () => (disposed || lost ? Promise.resolve() : device.queue.onSubmittedWorkDone()),
    getErrors: () => errorCount,
    isLost: () => lost,
    onContextLost(listener: (reason: string) => void) {
      lossListeners.add(listener);
      return () => { lossListeners.delete(listener); };
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      lossListeners.clear();
      targets?.scene.concat(targets.bloom).forEach((each) => each.destroy());
      targets = undefined;
      for (const buffer of buffers.values()) buffer.destroy();
      buffers.clear();
      for (const tex of [puffs, puffNormals, flames, noise]) tex.destroy();
      for (const tex of emojiTextures) tex?.destroy();
      emojiTextures.length = 0;
      emoji.length = 0;
      try { context.unconfigure(); } catch {}
    },
    draw(frame: Frame, width: number, height: number) {
      if (disposed || lost) return;
      const target = sized(width, height);
      const use = { STORAGE: GPUBufferUsage.STORAGE, UNIFORM: GPUBufferUsage.UNIFORM };
      const layers = [frame.below, frame.back, frame.light, frame.shadows, frame.front, frame.vignettes];
      const [below, back, light, shadows, front, vignettes] = layers;
      const shapeData = write("shapes", layers, use.STORAGE, SHAPE_WORDS * 4);
      const points = write("points", [frame.points], use.STORAGE);
      const lights = write("lights", [frame.lights], use.UNIFORM, 400);
      const dark = write("dark", [new Uint32Array(100)], use.UNIFORM, 400);
      const viewport = write("viewport", [new Float32Array([width, height])], use.UNIFORM);
      const spriteData = write("sprites", [frame.characters, frame.glyphs], use.STORAGE, SPRITE_WORDS * 4);

      // The scene table, one uniform block every 256 bytes; entry 0 leaves a thing as it is.
      const count = frame.places.length / PLACE_WORDS;
      const table = new Uint32Array(count * SCENE_STRIDE / 4);
      for (let i = 0; i < count; i++) table.set(frame.places.subarray(i * PLACE_WORDS + 4, (i + 1) * PLACE_WORDS), i * SCENE_STRIDE / 4);
      const places = write("places", [table], use.UNIFORM, SCENE_STRIDE);
      const placeAt = { buffer: places, size: SCENE_BYTES };

      const shapeGroup = device.createBindGroup({
        layout: shapeLayout,
        entries: [viewport, shapeData, points, lights].map((buffer, binding) => ({ binding, resource: { buffer } as GPUBindingResource }))
          .concat([puffs, flames, puffNormals].map((each, i) => ({ binding: 4 + i, resource: each.createView({ dimension: "2d-array" }) })))
          .concat({ binding: 7, resource: clamp }, { binding: 8, resource: noise.createView() }, { binding: 9, resource: wrap }, { binding: 10, resource: placeAt }),
      });
      const [litGroup, unlitGroup] = [lights, dark].map((buffer) => device.createBindGroup({
        layout: spriteLayout,
        entries: [{ binding: 0, resource: { buffer: spriteData } }, { binding: 1, resource: { buffer } }, { binding: 2, resource: clamp },
          { binding: 3, resource: placeAt }],
      }));

      const encoder = device.createCommandEncoder();
      const begin = (view: GPUTexture, load: GPULoadOp = "clear") => encoder.beginRenderPass({
        colorAttachments: [{ view: view.createView(), loadOp: load, storeOp: "store", clearValue: [0, 0, 0, 0] }],
      });
      let uniforms = 0;
      const fullscreen = (pass: GPURenderPassEncoder, which: (typeof passes)["tone"], entries: [number, GPUBindingResource][]) => {
        pass.setPipeline(which.pipeline);
        pass.setBindGroup(0, device.createBindGroup({ layout: which.group, entries: entries.map(([binding, resource]) => ({ binding, resource })) }));
        pass.draw(4);
      };
      const block = (words: ArrayBufferView<ArrayBuffer>): GPUBindingResource =>
        ({ buffer: write(`uniform${uniforms++}`, [words], use.UNIFORM, 656) });

      // 1. The scene.
      let pass = begin(target.scene[0]);
      const generate = (words: Uint32Array, which: typeof passes.generate) => {
        for (let at = 0; at < words.length; at += PASS_WORDS) {
          fullscreen(pass, which, [[0, block(words.slice(at, at + PASS_WORDS))], [5, noise.createView()], [7, wrap]]);
        }
      };
      // Shades only where the mask of an entry leaves something.
      const window = (place: number) => {
        const [x, y, w, h] = frame.places.subarray(place * PLACE_WORDS, place * PLACE_WORDS + 4);
        pass.setScissorRect(x, y, w, h);
        return [place * SCENE_STRIDE];
      };
      let first = 0;
      const drawShapes = (words: Uint32Array, additive: boolean, tags?: Uint32Array) => {
        const count = words.length / SHAPE_WORDS;
        const floats = new Float32Array(words.buffer, words.byteOffset, words.length);
        const family = (i: number) => {
          const kind = floats[i * SHAPE_WORDS + 5];
          return kind > 15.5 ? "chain" : kind > 14.5 ? "blade" : kind > 9.5 ? "elemental" : kind > 4.5 && kind < 5.5 ? "puff" : "plain";
        };
        const placeOf = (i: number) => (tags?.length === count ? tags[i] : 0);
        for (let start = 0; start < count;) {
          let end = start + 1;
          while (end < count && family(end) === family(start) && placeOf(end) === placeOf(start)) end++;
          pass.setPipeline(shapes[additive ? 1 : 0][family(start)]);
          pass.setBindGroup(0, shapeGroup, window(placeOf(start)));
          pass.draw(4, end - start, 0, first + start);
          start = end;
        }
        first += count;
      };
      const characters = frame.characters.length / SPRITE_WORDS;
      const drawSprites = (words: Uint32Array, offset: number) => {
        for (let i = 0; i < words.length / SPRITE_WORDS; i++) {
          pass.setPipeline(sprites);
          pass.setBindGroup(0, words[i * SPRITE_WORDS + 49] ? unlitGroup : litGroup, window(words[i * SPRITE_WORDS + 50]));
          pass.setBindGroup(1, emojiGroup(words[i * SPRITE_WORDS + 48]));
          pass.draw(4, 1, 0, offset + i);
        }
      };
      // Liquids are drawn between two passes, each reading the picture so far from a copy of just its own part.
      let liquidCount = 0;
      const drawLiquids = (words: Uint32Array) => {
        const [picture, , copy] = target.scene;
        for (let at = 0; at < words.length;) {
          const [x, y, w, h, cx, cy, cw, ch] = words.subarray(at, at + 8);
          at += 8;
          const name = `liquid${liquidCount++}`;
          const own = write(`${name}u`, [words.slice(at, at + LIQUID_WORDS)], use.UNIFORM, 80);
          at += LIQUID_WORDS;
          const place = write(`${name}p`, [words.slice(at, at + SCENE_WORDS)], use.UNIFORM, SCENE_BYTES);
          at += SCENE_WORDS;
          const [tops, drops] = words.subarray(at, at + 2);
          at += 2;
          const heights = write(`${name}t`, [words.slice(at, at + tops)], use.STORAGE);
          at += tops;
          const beads = write(`${name}d`, [words.slice(at, at + drops * 4)], use.STORAGE, 32);
          at += drops * 4;
          if (cw) encoder.copyTextureToTexture({ texture: picture, origin: [cx, cy] }, { texture: copy, origin: [cx, cy] }, [cw, ch]);
          pass = begin(picture, "load");
          pass.setScissorRect(x, y, w, h);
          pass.setPipeline(cw ? bending : lying);
          pass.setBindGroup(0, device.createBindGroup({
            layout: liquidLayout,
            entries: [own, heights, beads, lights, place].map((buffer, binding) => ({ binding, resource: { buffer } as GPUBindingResource }))
              .concat({ binding: 5, resource: (cw ? copy : noise).createView() }, { binding: 6, resource: clamp }),
          }));
          pass.draw(3);
          pass.end();
        }
      };
      generate(frame.behind, passes.generate);
      drawShapes(below, false);
      drawShapes(back, false, frame.backPlaces);
      drawShapes(light, true, frame.lightPlaces);
      if (frame.liquidsBehind.length) {
        pass.end();
        drawLiquids(frame.liquidsBehind);
        pass = begin(target.scene[0], "load");
      }
      drawShapes(shadows, false, frame.shadowPlaces);
      drawSprites(frame.characters, 0);
      drawShapes(front, false, frame.frontPlaces);
      drawSprites(frame.glyphs, characters);
      pass.setScissorRect(0, 0, width, height);
      generate(frame.rings, passes.ring);
      drawShapes(vignettes, false);
      pass.end();
      drawLiquids(frame.liquidsInFront);

      // 2. Distortion and colour passes, back and forth between two textures; distortions go in runs of up to 8.
      let [current, next] = target.scene;
      const post = frame.post;
      for (let at = 0; at < post.length;) {
        pass = begin(next);
        if (post[at]) {
          const batch = new Uint32Array(4 + 8 * PASS_WORDS);
          let n = 0;
          for (; at < post.length && post[at] && n < 8; at += POST_WORDS, n++) batch.set(post.subarray(at + 4, at + POST_WORDS), 4 + n * PASS_WORDS);
          batch[0] = n;
          fullscreen(pass, passes.distort, [[1, block(batch)], [3, current.createView()], [5, noise.createView()], [6, clamp], [7, wrap]]);
        } else {
          fullscreen(pass, passes.color, [[0, block(post.slice(at + 4, at + POST_WORDS))], [3, current.createView()], [5, noise.createView()], [6, clamp], [7, wrap]]);
          at += POST_WORDS;
        }
        pass.end();
        [current, next] = [next, current];
      }

      // 3. Bloom, down a chain of halved sizes and back up, each level over the next.
      const postUniforms = (texel: [number, number], offset: number, threshold: number, strength: number) => {
        const camera = new Float32Array(frame.camera.buffer, frame.camera.byteOffset, 5);
        return block(new Float32Array([...texel, offset, threshold, strength, 1, camera[0], camera[1], camera[2], camera[3], camera[4], 0]));
      };
      let bloom: GPUTexture | undefined, strength = 0;
      if (frame.bloom.length) {
        const [value, share, threshold] = new Float32Array(frame.bloom.buffer, frame.bloom.byteOffset, 3);
        const chain = target.bloom;
        const step = (which: typeof passes.tone, from: GPUTexture, to: GPUTexture, load: GPULoadOp, offset: number, amount: number) => {
          pass = begin(to, load);
          fullscreen(pass, which, [[2, postUniforms([1 / from.width, 1 / from.height], offset, threshold, amount)], [3, from.createView()], [6, clamp]]);
          pass.end();
        };
        step(passes.extract, current, chain[0], "clear", 0, 1);
        for (let level = 1; level < chain.length; level++) step(passes.down, chain[level - 1], chain[level], "clear", 0, 1);
        for (let level = chain.length - 1; level > 0; level--) step(passes.up, chain[level], chain[level - 1], "load", 1, share);
        bloom = chain[0];
        strength = value;
      }

      // 4. Camera, bloom and tone map onto the canvas.
      pass = begin(context.getCurrentTexture());
      fullscreen(pass, passes.tone, [[2, postUniforms([1 / width, 1 / height], 0, 0, strength)], [3, current.createView()],
        [4, (bloom ?? current).createView()], [6, mirror]]);
      pass.end();
      device.queue.submit([encoder.finish()]);
    },
  };
}
