// The Swift engine in WebAssembly (packages/web/player/wasm/Exports.swift).
import { wasi } from "./wasi.ts";

/** The sections of a frame, in the order `Web.frame` writes them. */
export const SECTIONS = ["points", "lights", "behind", "below", "back", "light", "shadows", "characters", "front", "glyphs",
  "rings", "vignettes", "post", "bloom", "camera"] as const;
export type Frame = Record<(typeof SECTIONS)[number], Uint32Array<ArrayBuffer>>;

type Exports = {
  memory: WebAssembly.Memory;
  _initialize(): void;
  hf_name(): number;
  hf_find(length: number): number;
  hf_prepare(index: number, seed: number, width: number, height: number): number;
  hf_duration(): number;
  hf_frame(time: number, width: number, height: number, scale: number): number;
  hf_buffer(): number;
  hf_emoji(index: number): number;
  hf_emoji_length(index: number): number;
  hf_texture(which: number): number;
};

export async function loadEngine(base: URL) {
  const get = async (path: string) => {
    const response = await fetch(new URL(path, base));
    if (!response.ok) throw new Error(`${path}: ${response.status}`);
    return response;
  };
  const names: string[] = await (await get("res/files.json")).json();
  const files = new Map<string, Uint8Array>(
    await Promise.all(names.map(async (name) => [name, new Uint8Array(await (await get(`res/${name}`)).arrayBuffer())] as const)),
  );
  let exports: Exports;
  const { instance } = await WebAssembly.instantiateStreaming(get("halo.wasm"), {
    wasi_snapshot_preview1: wasi(files, () => exports.memory) as unknown as WebAssembly.ModuleImports,
  });
  exports = instance.exports as unknown as Exports;
  exports._initialize();
  const bytes = (at: number, length: number) => new Uint8Array(exports.memory.buffer as ArrayBuffer, at, length);

  return {
    /** Compiles a catalogue recipe. `missing` is 0 when everything it needs can be drawn. */
    prepare(id: string, seed: number, width: number, height: number) {
      const name = new TextEncoder().encode(id);
      bytes(exports.hf_name(), name.length).set(name);
      const index = exports.hf_find(name.length);
      if (index < 0) throw new Error(`unknown recipe ${id}`);
      const missing = exports.hf_prepare(index, seed, width, height);
      return { missing, duration: exports.hf_duration() };
    },
    /** One frame; the views are good until the next call. */
    frame(time: number, width: number, height: number, scale: number): Frame {
      exports.hf_frame(time, width, height, scale);
      const at = exports.hf_buffer(), memory = exports.memory.buffer as ArrayBuffer;
      const table = new Uint32Array(memory, at, SECTIONS.length * 2);
      return Object.fromEntries(SECTIONS.map((name, i) =>
        [name, new Uint32Array(memory, at + table[i * 2] * 4, table[i * 2 + 1])])) as Frame;
    },
    emoji(index: number) {
      return new TextDecoder().decode(bytes(exports.hf_emoji(index), exports.hf_emoji_length(index)).slice());
    },
    texture(which: number, length: number) {
      return bytes(exports.hf_texture(which), length).slice();
    },
  };
}
export type Engine = Awaited<ReturnType<typeof loadEngine>>;
