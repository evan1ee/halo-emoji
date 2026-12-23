// The Swift engine in WebAssembly (packages/web/player/wasm/Exports.swift).
import { wasi } from "./wasi.ts";

/** The sections of a frame, in the order `Web.frame` writes them. */
export const SECTIONS = ["points", "lights", "behind", "below", "back", "light", "shadows", "characters", "front", "glyphs",
  "rings", "vignettes", "post", "bloom", "camera",
  "backPlaces", "lightPlaces", "shadowPlaces", "frontPlaces", "liquidsBehind", "liquidsInFront", "places"] as const;
export type Frame = Record<(typeof SECTIONS)[number], Uint32Array<ArrayBuffer>>;

type Exports = {
  memory: WebAssembly.Memory;
  _initialize(): void;
  hf_name(): number;
  hf_input(length: number): number;
  hf_load(): number;
  hf_fallback(): number;
  hf_fallback_length(): number;
  hf_find(length: number): number;
  hf_prepare(index: number, seed: number, width: number, height: number, reduceMotion: number, visual: number): number;
  hf_opacity(time: number): number;
  hf_sound(volume: number): number;
  hf_sound_channel(channel: number): number;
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

  function compile(index: number, seed: number, width: number, height: number, reduceMotion: boolean, visual: number) {
    const missing = exports.hf_prepare(index, seed, width, height, Number(reduceMotion), visual);
    return { missing, duration: exports.hf_duration() };
  }

  return {
    /** The catalogue's recipe ids. */
    recipes: names.filter((name) => name.startsWith("CatalogueV5/")).map((name) => name.slice(12).split(".")[0]).sort(),
    /** Compiles a catalogue recipe. `missing` is 0 when everything it needs can be drawn. */
    prepare(id: string, seed: number, width: number, height: number, reduceMotion: boolean, visual: number) {
      const name = new TextEncoder().encode(id);
      bytes(exports.hf_name(), name.length).set(name);
      const index = exports.hf_find(name.length);
      if (index < 0) throw new Error(`unknown recipe ${id}`);
      return compile(index, seed, width, height, reduceMotion, visual);
    },
    /** Reads a recipe's JSON. When it is refused, `fallback` is the recipe it asks for instead, if any. */
    load(json: Uint8Array) {
      const at = exports.hf_input(json.length);
      bytes(at, json.length).set(json);
      if (exports.hf_load()) return { ok: true as const };
      const fallback = new TextDecoder().decode(bytes(exports.hf_fallback(), exports.hf_fallback_length()).slice());
      return { ok: false as const, fallback: fallback || undefined };
    },
    /** `prepare` for the recipe last loaded. */
    prepareLoaded(seed: number, width: number, height: number, reduceMotion: boolean, visual: number) {
      return compile(-1, seed, width, height, reduceMotion, visual);
    },
    /** One frame; the views are good until the next call. */
    frame(time: number, width: number, height: number, scale: number): Frame {
      exports.hf_frame(time, width, height, scale);
      const at = exports.hf_buffer(), memory = exports.memory.buffer as ArrayBuffer;
      const table = new Uint32Array(memory, at, SECTIONS.length * 2);
      return Object.fromEntries(SECTIONS.map((name, i) =>
        [name, new Uint32Array(memory, at + table[i * 2] * 4, table[i * 2 + 1])])) as Frame;
    },
    opacity(time: number) {
      return exports.hf_opacity(time);
    },
    /** The prepared show's sound as left and right samples at 44.1 kHz, or nothing if the rules allow none. */
    sound(volume = 1) {
      const frames = exports.hf_sound(volume);
      if (!frames) return undefined;
      const memory = exports.memory.buffer as ArrayBuffer;
      return [0, 1].map((channel) => new Float32Array(memory, exports.hf_sound_channel(channel), frames).slice());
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
