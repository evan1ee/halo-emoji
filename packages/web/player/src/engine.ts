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
  hf_prepare(index: number, seed: number, width: number, height: number, reduceMotion: number, visual: number, variationVersion: number,
    intensity: number, seedHigh: number): number;
  hf_opacity(time: number): number;
  hf_sound(volume: number): number;
  hf_sound_channel(channel: number): number;
  hf_interact(gesture: number, x: number, y: number, strength: number, time: number): number;
  hf_response_sound(index: number, volume: number): number;
  hf_clear_responses(): void;
  hf_message_buffer(length: number): number;
  hf_text_bitmap(width: number, height: number): number;
  hf_clear_message(): void;
  hf_duration(): number;
  hf_frame(time: number, width: number, height: number, scale: number, light: number): number;
  hf_buffer(): number;
  hf_emoji(index: number): number;
  hf_emoji_length(index: number): number;
  hf_texture(which: number): number;
};

/** How big the message asks the show to be, in the order of the engine's `EffectIntensity`. */
export const INTENSITIES = ["subtle", "normal", "epic"] as const;
export type Intensity = (typeof INTENSITIES)[number];

/** `load` replaces `fetch` for a host that keeps the engine's files its own way (compressed, say). */
export async function loadEngine(base: URL, load: (url: URL) => Promise<Response> = (url) => fetch(url)) {
  const get = async (path: string) => {
    const response = await load(new URL(path, base));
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
  // WebAssembly drops arguments it does not know, so an older build would quietly play the wrong theme and intensity.
  const current = exports.hf_prepare.length === 9 && exports.hf_frame.length === 5;
  if (!current) console.warn("halo.wasm is older than this player: it ignores the theme, the intensity and long seeds. Rebuild it.");
  const bytes = (at: number, length: number) => new Uint8Array(exports.memory.buffer as ArrayBuffer, at, length);

  function compile(index: number, seed: number | bigint, width: number, height: number, reduceMotion: boolean, visual: number,
    variation = 0, intensity: Intensity = "normal") {
    const whole = BigInt.asUintN(64, BigInt(seed));
    const missing = exports.hf_prepare(index, Number(whole & 0xffffffffn), width, height, Number(reduceMotion), visual, variation,
      INTENSITIES.indexOf(intensity), Number(whole >> 32n));
    return { missing, duration: exports.hf_duration() };
  }

  return {
    /** False when the WebAssembly build predates this player and ignores part of what it is asked. */
    current,
    /** The catalogue's recipe ids. */
    recipes: names.filter((name) => name.startsWith("CatalogueV5/")).map((name) => name.slice(12).split(".")[0]).sort(),
    /** Compiles a catalogue recipe. `missing` is 0 when everything it needs can be drawn. */
    prepare(id: string, seed: number | bigint, width: number, height: number, reduceMotion: boolean, visual: number, variation = 0,
      intensity?: Intensity) {
      const name = new TextEncoder().encode(id);
      bytes(exports.hf_name(), name.length).set(name);
      const index = exports.hf_find(name.length);
      if (index < 0) throw new Error(`unknown recipe ${id}`);
      return compile(index, seed, width, height, reduceMotion, visual, variation, intensity);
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
    prepareLoaded(seed: number | bigint, width: number, height: number, reduceMotion: boolean, visual: number, variation = 0,
      intensity?: Intensity) {
      return compile(-1, seed, width, height, reduceMotion, visual, variation, intensity);
    },
    /** One frame, over a light or dark page; the views are good until the next call. */
    frame(time: number, width: number, height: number, scale: number, light = false): Frame {
      exports.hf_frame(time, width, height, scale, Number(light));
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
    /** Triggers a gesture response; returns its 1-based index, or 0 if ignored. */
    interact(gesture: "tap" | "longPress" | "drag", x: number, y: number, strength: number, time: number) {
      const code = gesture === "tap" ? 0 : gesture === "longPress" ? 1 : 2;
      return exports.hf_interact(code, x, y, strength, time);
    },
    /** Renders the sound cue for a 1-based gesture response index, or undefined if silent. */
    responseSound(index: number, volume = 1) {
      const frames = exports.hf_response_sound(index, volume);
      if (!frames) return undefined;
      const memory = exports.memory.buffer as ArrayBuffer;
      return [0, 1].map((channel) => new Float32Array(memory, exports.hf_sound_channel(channel), frames).slice());
    },
    clearResponses() {
      exports.hf_clear_responses();
    },
    /** Supplies an optional message and its 8-bit alpha mask for `text.formation`. */
    setMessage(text: string, width: number, height: number, alphaMask: Uint8Array) {
      const encoded = new TextEncoder().encode(text);
      const msgPtr = exports.hf_message_buffer(encoded.length);
      bytes(msgPtr, encoded.length).set(encoded);
      const bmpPtr = exports.hf_text_bitmap(width, height);
      bytes(bmpPtr, alphaMask.length).set(alphaMask);
    },
    clearMessage() {
      exports.hf_clear_message();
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
