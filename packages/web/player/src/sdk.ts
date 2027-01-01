// Embeddable programmatic SDK for the Halo Emoji web player (ADR-0040).
// Never plays half a recipe: missing capabilities refuse playback (or fall back via `requires.fallback`).
// Sound is always off until explicitly enabled by a user gesture and is never persisted as on.
import type { Engine, Intensity } from "./engine.ts";
import { loadEngine } from "./engine.ts";
import { createGestureTracker } from "./interactions.ts";
import { visualIndex, wantsStill, type Preferences } from "./preferences.ts";
import { createRenderer, type Renderer, type RendererBackend, type RendererOptions } from "./renderer.ts";
import { createSound } from "./sound.ts";
import { rasterizeMessage, textBitmapSize } from "./text.ts";

export interface SoundController {
  enable(): void;
  disable(): void;
  forget(): void;
  play(offset: number): void;
  playBuffer(channels: Float32Array[] | undefined): void;
  stop(): void;
}

export interface HaloEmojiLoadOptions {
  /** Up to 64 bits: a seed derived from an event id needs a bigint. */
  seed?: number | bigint;
  variation?: number;
  intensity?: Intensity;
  message?: string;
}

export interface HaloEmojiPlayerState {
  recipeId: string | undefined;
  time: number;
  duration: number;
  playing: boolean;
  still: boolean;
  soundEnabled: boolean;
  backend: RendererBackend;
  contextLost: boolean;
  disposed: boolean;
}

export interface HaloEmojiPlayerOptions {
  canvas: HTMLCanvasElement;
  baseURL?: URL;
  shadersURL?: URL;
  stageWidth?: number;
  stageHeight?: number;
  scale?: number;
  /** The page behind the canvas is light. */
  lightMode?: boolean;
  rendererOptions?: RendererOptions;
  preferences?: Partial<Preferences>;
  onStateChange?: (state: HaloEmojiPlayerState) => void;
  onContextLost?: (reason: string) => void;
  /** Optional dependency overrides (primarily for Node tests and custom hosts). */
  engine?: Engine;
  renderer?: Renderer;
  sound?: SoundController;
  systemReducedMotion?: () => boolean;
  requestFrame?: (cb: () => void) => number;
  cancelFrame?: (id: number) => void;
  now?: () => number;
  rasterizeText?: (message: string, width: number, height: number) => Uint8Array;
}

export interface HaloEmojiPlayer {
  readonly backend: RendererBackend;
  readonly recipes: string[];
  loadCatalogue(id: string, options?: HaloEmojiLoadOptions): { id: string; duration: number; still: boolean };
  loadRecipe(json: string | Uint8Array, options?: HaloEmojiLoadOptions): { id: string; duration: number; still: boolean; fellBackFrom?: string };
  play(): void;
  pause(): void;
  stop(ringOut?: boolean): void;
  seek(time: number): void;
  setPreferences(partial: Partial<Preferences>): void;
  setSoundEnabled(enabled: boolean): void;
  setMessage(message: string | undefined): void;
  setLightMode(light: boolean): void;
  /** A new stage size in points; the show is laid out again at the same moment. */
  setStage(width: number, height: number, scale?: number): void;
  triggerGesture(kind: "tap" | "longPress" | "drag", x: number, y: number, strength?: number): number;
  attachPointerGestures(): () => void;
  getState(): HaloEmojiPlayerState;
  dispose(): void;
}

export async function createHaloEmojiPlayer(options: HaloEmojiPlayerOptions): Promise<HaloEmojiPlayer> {
  let stageWidth = options.stageWidth ?? 390;
  let stageHeight = options.stageHeight ?? 844;
  let scale = Math.min(options.scale ?? (typeof devicePixelRatio === "number" ? devicePixelRatio : 2), 3);
  const baseURL = options.baseURL ?? new URL("../dist/", import.meta.url);
  const shadersURL = options.shadersURL ?? new URL("../shaders/", import.meta.url);

  const engine = options.engine ?? await loadEngine(baseURL);
  let pixelWidth = Math.round(stageWidth * scale);
  let pixelHeight = Math.round(stageHeight * scale);
  options.canvas.width = pixelWidth;
  options.canvas.height = pixelHeight;

  const renderer = options.renderer ?? await createRenderer(options.canvas, engine, shadersURL, options.rendererOptions);
  const sound: SoundController = options.sound ?? createSound(() => new AudioContext(), () => engine.sound());

  const mediaQuery = !options.systemReducedMotion && typeof matchMedia === "function"
    ? matchMedia("(prefers-reduced-motion: reduce)")
    : undefined;
  const systemReduced = options.systemReducedMotion ?? (() => mediaQuery?.matches ?? false);
  const requestFrame = options.requestFrame ?? ((cb) => requestAnimationFrame(cb));
  const cancelFrame = options.cancelFrame ?? ((id) => cancelAnimationFrame(id));
  const now = options.now ?? (() => performance.now());
  const rasterize = options.rasterizeText ?? rasterizeMessage;

  let preferences: Preferences = { reduceMotion: false, visual: "full", ...options.preferences };
  let recipeId: string | undefined;
  let loadedSource: { kind: "catalogue"; id: string } | { kind: "inline"; bytes: Uint8Array } | undefined;
  let seed: number | bigint = 42;
  let intensity: Intensity = "normal";
  let lightMode = options.lightMode ?? false;
  let variation = 2;
  let duration = 0;
  let still = false;
  let time = 0;
  let playing = false;
  let rafId = 0;
  let soundEnabled = false;
  let disposed = false;
  let contextLost = renderer.isLost();
  let messageText: string | undefined;

  const unsubscribeLoss = renderer.onContextLost((reason) => {
    contextLost = true;
    stop(false);
    options.onContextLost?.(reason);
    emit();
  });

  function getState(): HaloEmojiPlayerState {
    return {
      recipeId,
      time,
      duration,
      playing,
      still,
      soundEnabled,
      backend: renderer.backend,
      contextLost,
      disposed,
    };
  }

  function emit() {
    options.onStateChange?.(getState());
  }

  function assertAlive() {
    if (disposed) throw new Error("HaloEmojiPlayer has been disposed");
  }

  function applyMessage(text: string | undefined) {
    const trimmed = text?.trim();
    messageText = trimmed || undefined;
    if (messageText) {
      const bmp = textBitmapSize(stageHeight);
      engine.setMessage(messageText, bmp.width, bmp.height, rasterize(messageText, bmp.width, bmp.height));
    } else {
      engine.clearMessage();
    }
  }

  function draw(at: number) {
    if (disposed || contextLost || !loadedSource) return;
    time = Math.max(0, Math.min(at, duration));
    renderer.draw(engine.frame(time, pixelWidth, pixelHeight, scale, lightMode), pixelWidth, pixelHeight);
    if (options.canvas.style) {
      options.canvas.style.opacity = String(engine.opacity(time));
    }
    emit();
  }

  function stop(ringOut = false) {
    if (!ringOut) {
      sound.stop();
      engine.clearResponses();
    }
    if (rafId) {
      cancelFrame(rafId);
      rafId = 0;
    }
    if (playing) {
      playing = false;
      emit();
    }
  }

  function prepareCurrent() {
    if (!loadedSource) return;
    still = wantsStill(preferences, systemReduced());
    const result = loadedSource.kind === "catalogue"
      ? engine.prepare(loadedSource.id, seed, stageWidth, stageHeight, still, visualIndex(preferences.visual), variation, intensity)
      : engine.prepareLoaded(seed, stageWidth, stageHeight, still, visualIndex(preferences.visual), variation, intensity);
    if (result.missing) {
      throw new Error(`${recipeId ?? "recipe"} needs capabilities the web player cannot draw yet (${result.missing})`);
    }
    duration = result.duration;
    time = 0;
  }

  function loadCatalogue(id: string, loadOptions?: HaloEmojiLoadOptions) {
    assertAlive();
    stop(false);
    sound.forget();
    seed = loadOptions?.seed ?? seed;
    variation = loadOptions?.variation ?? variation;
    intensity = loadOptions?.intensity ?? intensity;
    if (loadOptions && "message" in loadOptions) applyMessage(loadOptions.message);
    recipeId = id;
    loadedSource = { kind: "catalogue", id };
    prepareCurrent();
    draw(0);
    return { id, duration, still };
  }

  function loadRecipe(json: string | Uint8Array, loadOptions?: HaloEmojiLoadOptions) {
    assertAlive();
    stop(false);
    sound.forget();
    seed = loadOptions?.seed ?? seed;
    variation = loadOptions?.variation ?? variation;
    intensity = loadOptions?.intensity ?? intensity;
    if (loadOptions && "message" in loadOptions) applyMessage(loadOptions.message);
    const bytes = typeof json === "string" ? new TextEncoder().encode(json) : json;
    const loaded = engine.load(bytes);
    if (!loaded.ok) {
      if (loaded.fallback) {
        const fb = loadCatalogue(loaded.fallback, { seed, variation, intensity });
        return { ...fb, fellBackFrom: "inline" };
      }
      throw new Error("Recipe was rejected by the engine and declared no playable fallback");
    }
    recipeId = "inline";
    loadedSource = { kind: "inline", bytes };
    prepareCurrent();
    draw(0);
    return { id: recipeId, duration, still };
  }

  function play() {
    assertAlive();
    if (contextLost || !loadedSource || playing) return;
    const startAt = time < duration ? time : 0;
    const began = now() - startAt * 1000;
    playing = true;
    sound.play(startAt);
    emit();
    const tick = () => {
      if (!playing || disposed || contextLost) return;
      const at = Math.min((now() - began) / 1000, duration);
      draw(at);
      if (at < duration) {
        rafId = requestFrame(tick);
      } else {
        stop(true);
      }
    };
    rafId = requestFrame(tick);
  }

  function pause() {
    stop(false);
  }

  function seek(at: number) {
    assertAlive();
    stop(false);
    draw(at);
  }

  function setPreferences(partial: Partial<Preferences>) {
    assertAlive();
    preferences = { ...preferences, ...partial };
    const wasAt = time;
    stop(false);
    sound.forget();
    if (loadedSource) {
      prepareCurrent();
      draw(Math.min(wasAt, duration));
    } else {
      emit();
    }
  }

  function setSoundEnabled(enabled: boolean) {
    assertAlive();
    soundEnabled = enabled;
    if (enabled) sound.enable();
    else sound.disable();
    emit();
  }

  function setMessage(message: string | undefined) {
    assertAlive();
    applyMessage(message);
    if (loadedSource) {
      const wasAt = time;
      stop(false);
      sound.forget();
      prepareCurrent();
      draw(Math.min(wasAt, duration));
    }
  }

  function setLightMode(light: boolean) {
    assertAlive();
    if (light === lightMode) return;
    lightMode = light;
    if (!playing) draw(time);
  }

  function setStage(width: number, height: number, nextScale = scale) {
    assertAlive();
    const capped = Math.min(nextScale, 3);
    if (width === stageWidth && height === stageHeight && capped === scale) return;
    [stageWidth, stageHeight, scale] = [width, height, capped];
    pixelWidth = options.canvas.width = Math.round(width * scale);
    pixelHeight = options.canvas.height = Math.round(height * scale);
    if (!loadedSource) return;
    const wasAt = time;
    if (messageText) applyMessage(messageText);
    prepareCurrent();
    draw(Math.min(wasAt, duration));
  }

  function triggerGesture(kind: "tap" | "longPress" | "drag", x: number, y: number, strength = 1) {
    if (disposed || contextLost || !playing || still) return 0;
    const responseId = engine.interact(kind, x, y, strength, time);
    if (responseId) sound.playBuffer(engine.responseSound(responseId));
    return responseId;
  }

  function attachPointerGestures() {
    const tracker = createGestureTracker(({ kind, x, y, strength }) => {
      triggerGesture(kind, x, y, strength);
    });
    const toStage = (event: PointerEvent) => {
      const rect = options.canvas.getBoundingClientRect();
      return {
        x: ((event.clientX - rect.left) / Math.max(rect.width, 1)) * stageWidth,
        y: ((event.clientY - rect.top) / Math.max(rect.height, 1)) * stageHeight,
      };
    };
    const onDown = (event: PointerEvent) => {
      const pt = toStage(event);
      tracker.down(pt.x, pt.y, event.timeStamp);
    };
    const onMove = (event: PointerEvent) => {
      const pt = toStage(event);
      tracker.move(pt.x, pt.y, event.timeStamp);
    };
    const onUp = (event: PointerEvent) => {
      const pt = toStage(event);
      tracker.up(pt.x, pt.y, event.timeStamp);
    };
    const onCancel = () => tracker.cancel();
    options.canvas.addEventListener("pointerdown", onDown);
    options.canvas.addEventListener("pointermove", onMove);
    options.canvas.addEventListener("pointerup", onUp);
    options.canvas.addEventListener("pointercancel", onCancel);
    return () => {
      options.canvas.removeEventListener("pointerdown", onDown);
      options.canvas.removeEventListener("pointermove", onMove);
      options.canvas.removeEventListener("pointerup", onUp);
      options.canvas.removeEventListener("pointercancel", onCancel);
    };
  }

  const handleSystemMotionChange = () => {
    if (disposed || !loadedSource) return;
    const wasAt = time;
    stop(false);
    sound.forget();
    prepareCurrent();
    draw(Math.min(wasAt, duration));
  };
  mediaQuery?.addEventListener("change", handleSystemMotionChange);

  function dispose() {
    if (disposed) return;
    stop(false);
    disposed = true;
    sound.disable();
    sound.forget();
    mediaQuery?.removeEventListener("change", handleSystemMotionChange);
    unsubscribeLoss();
    renderer.dispose();
    emit();
  }

  return {
    backend: renderer.backend,
    recipes: engine.recipes,
    loadCatalogue,
    loadRecipe,
    play,
    pause,
    stop,
    seek,
    setPreferences,
    setSoundEnabled,
    setMessage,
    setLightMode,
    setStage,
    triggerGesture,
    attachPointerGestures,
    getState,
    dispose,
  };
}
