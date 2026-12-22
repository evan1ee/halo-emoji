// Draws one `FrameList` with WebGPU, in the order of HaloFXVisual/EffectMetalCompositor.swift. No rules of its own.
import type { Engine, Frame } from "./engine.ts";
import { EMOJI_PIXELS, rasterize } from "./emoji.ts";

const HDR: GPUTextureFormat = "rgba16float";
const SHAPE_WORDS = 20, SPRITE_WORDS = 44, PASS_WORDS = 20, POST_WORDS = 24;

export async function createRenderer(canvas: HTMLCanvasElement, engine: Engine, shaders: URL) {
  const adapter = await navigator.gpu?.requestAdapter();
  if (!adapter) throw new Error("WebGPU is not available");
  const device = await adapter.requestDevice();
  const context = canvas.getContext("webgpu")!;
  const output = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format: output, alphaMode: "premultiplied" });

  const source = async (name: string) => (await (await fetch(new URL(name, shaders))).text());
  const [lightsCode, shapesCode, spritesCode, passesCode] = await Promise.all(
    ["lights.wgsl", "shapes.wgsl", "sprites.wgsl", "passes.wgsl"].map(source));
  device.pushErrorScope("validation");
  const shapesModule = device.createShaderModule({ code: lightsCode + shapesCode });
  const spritesModule = device.createShaderModule({ code: lightsCode + spritesCode });
  const passesModule = device.createShaderModule({ code: passesCode });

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
    texture(6, "2d-array"), sampling(7)]);
  const spriteLayout = layout([storage(0), uniform(1), sampling(2)]);
  const emojiLayout = layout([texture(0)]);

  const pipeline = (module: GPUShaderModule, layouts: GPUBindGroupLayout[], fragment: string, format: GPUTextureFormat,
    blend?: GPUBlendState) => device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: layouts }),
      vertex: { module, entryPoint: "vertexMain" },
      fragment: { module, entryPoint: fragment, targets: [{ format, blend }] },
      primitive: { topology: "triangle-strip" },
    });
  const shapes = [over, add].map((blend) => ({
    plain: pipeline(shapesModule, [shapeLayout], "shapeMain", HDR, blend),
    puff: pipeline(shapesModule, [shapeLayout], "puffMain", HDR, blend),
  }));
  const sprites = pipeline(spritesModule, [spriteLayout, emojiLayout], "fragmentMain", HDR, over);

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
    down: full("kawaseDown", [uniform(2), texture(3), sampling(6)], HDR),
    up: full("kawaseUp", [uniform(2), texture(3), sampling(6)], HDR),
    tone: full("toneMap", [uniform(2), texture(3), texture(4), sampling(6)], output),
  };
  const failure = await device.popErrorScope();
  if (failure) throw new Error(failure.message);

  const clamp = device.createSampler({ magFilter: "linear", minFilter: "linear" });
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
  function emojiGroup(index: number) {
    if (!emoji[index]) {
      const made = device.createTexture({
        size: [EMOJI_PIXELS, EMOJI_PIXELS], format: "rgba8unorm",
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT,
      });
      device.queue.copyExternalImageToTexture({ source: rasterize(engine.emoji(index)) }, { texture: made, premultipliedAlpha: true },
        [EMOJI_PIXELS, EMOJI_PIXELS]);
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

  let targets: { width: number; height: number; scene: GPUTexture[]; quarter: GPUTexture[] } | undefined;
  function sized(width: number, height: number) {
    if (targets?.width !== width || targets.height !== height) {
      targets?.scene.concat(targets.quarter).forEach((each) => each.destroy());
      const make = (w: number, h: number) => device.createTexture({
        size: [w, h], format: HDR, usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING,
      });
      const quarter: [number, number] = [Math.max(1, width >> 2), Math.max(1, height >> 2)];
      targets = { width, height, scene: [make(width, height), make(width, height)], quarter: [make(...quarter), make(...quarter)] };
    }
    return targets;
  }

  return {
    device,
    draw(frame: Frame, width: number, height: number) {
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

      const shapeGroup = device.createBindGroup({
        layout: shapeLayout,
        entries: [viewport, shapeData, points, lights].map((buffer, binding) => ({ binding, resource: { buffer } as GPUBindingResource }))
          .concat([puffs, flames, puffNormals].map((each, i) => ({ binding: 4 + i, resource: each.createView({ dimension: "2d-array" }) })))
          .concat({ binding: 7, resource: clamp }),
      });
      const [litGroup, unlitGroup] = [lights, dark].map((buffer) => device.createBindGroup({
        layout: spriteLayout,
        entries: [{ binding: 0, resource: { buffer: spriteData } }, { binding: 1, resource: { buffer } }, { binding: 2, resource: clamp }],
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
      let first = 0;
      const drawShapes = (words: Uint32Array, additive: boolean) => {
        const count = words.length / SHAPE_WORDS;
        const floats = new Float32Array(words.buffer, words.byteOffset, words.length);
        const puff = (i: number) => floats[i * SHAPE_WORDS + 5] > 4.5 && floats[i * SHAPE_WORDS + 5] < 5.5;
        for (let start = 0; start < count;) {
          let end = start + 1;
          while (end < count && puff(end) === puff(start)) end++;
          pass.setPipeline(shapes[additive ? 1 : 0][puff(start) ? "puff" : "plain"]);
          pass.setBindGroup(0, shapeGroup);
          pass.draw(4, end - start, 0, first + start);
          start = end;
        }
        first += count;
      };
      const characters = frame.characters.length / SPRITE_WORDS;
      const drawSprites = (words: Uint32Array, offset: number) => {
        for (let i = 0; i < words.length / SPRITE_WORDS; i++) {
          pass.setPipeline(sprites);
          pass.setBindGroup(0, words[i * SPRITE_WORDS + 41] ? unlitGroup : litGroup);
          pass.setBindGroup(1, emojiGroup(words[i * SPRITE_WORDS + 40]));
          pass.draw(4, 1, 0, offset + i);
        }
      };
      generate(frame.behind, passes.generate);
      drawShapes(below, false);
      drawShapes(back, false);
      drawShapes(light, true);
      drawShapes(shadows, false);
      drawSprites(frame.characters, 0);
      drawShapes(front, false);
      drawSprites(frame.glyphs, characters);
      generate(frame.rings, passes.ring);
      drawShapes(vignettes, false);
      pass.end();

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

      // 3. Quarter-resolution bloom.
      const postUniforms = (texel: [number, number], offset: number, threshold: number, strength: number) => {
        const camera = new Float32Array(frame.camera.buffer, frame.camera.byteOffset, 5);
        return block(new Float32Array([...texel, offset, threshold, strength, 1, camera[0], camera[1], camera[2], camera[3], camera[4], 0]));
      };
      let bloom: GPUTexture | undefined, strength = 0;
      if (frame.bloom.length) {
        const [value, spread] = new Float32Array(frame.bloom.buffer, frame.bloom.byteOffset, 2);
        const [a, b] = target.quarter;
        const step = (which: typeof passes.tone, from: GPUTexture, to: GPUTexture, texel: [number, number], offset: number, threshold: number) => {
          pass = begin(to);
          fullscreen(pass, which, [[2, postUniforms(texel, offset, threshold, 1)], [3, from.createView()], [6, clamp]]);
          pass.end();
        };
        step(passes.extract, current, a, [1 / width, 1 / height], 1, 0.92);
        step(passes.down, a, b, [1 / a.width, 1 / a.height], spread * 1.25, 0);
        step(passes.up, b, a, [1 / a.width, 1 / a.height], spread, 0);
        bloom = a;
        strength = value;
      }

      // 4. Camera, bloom and tone map onto the canvas.
      pass = begin(context.getCurrentTexture());
      fullscreen(pass, passes.tone, [[2, postUniforms([1 / width, 1 / height], 0, 0, strength)], [3, current.createView()],
        [4, (bloom ?? current).createView()], [6, clamp]]);
      pass.end();
      device.queue.submit([encoder.finish()]);
    },
  };
}
