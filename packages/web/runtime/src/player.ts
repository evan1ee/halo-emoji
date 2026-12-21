/**
 * High-level HaloEmojiPlayer controller for browser playback.
 * Coordinates deterministic Schema 5 compilation, WebGPU/WebGL2 rendering, and Web Audio synthesis.
 */
import { WebAudioPlayer } from './audio/webAudioPlayer.ts';
import { compileRecipeV5, normalizeSeed } from './recipe/compiler.ts';
import type { CompiledScript, RecipeValidationResult } from './recipe/types.ts';
import { validateRecipeV5 } from './recipe/validator.ts';
import { extractPostProcessUniforms, GPUCompositor, type GPUBackendKind } from './render/gpuCompositor.ts';
import { SceneRasterizer } from './render/sceneRasterizer.ts';

export interface PlayerTelemetry {
  time: number;
  duration: number;
  playing: boolean;
  fps: number;
  frameMs: number;
  activeParticles: number;
  activeCharacters: number;
  activeLights: number;
  backend: GPUBackendKind;
  adapterInfo: string;
}

export interface PlayerCallbacks {
  onTelemetry?: (t: PlayerTelemetry) => void;
  onEnded?: () => void;
}

export class HaloEmojiPlayer {
  private canvas: HTMLCanvasElement;
  private compositor: GPUCompositor | null = null;
  private rasterizer: SceneRasterizer;
  private audio = new WebAudioPlayer();
  private script: CompiledScript | null = null;
  private rawRecipe: Record<string, unknown> | null = null;
  private seed: bigint = normalizeSeed(42);
  private theme: 'dark' | 'light' = 'dark';
  private playing = false;
  private loop = false;
  private currentTime = 0;
  private rafId: number | null = null;
  private lastWallMs = 0;
  private fpsAccum = 0;
  private fpsFrames = 0;
  private fps = 60;
  private lastFrameMs = 0;
  private width = 420;
  private height = 560;
  private dpr = 1;
  private callbacks: PlayerCallbacks;

  constructor(canvas: HTMLCanvasElement, callbacks: PlayerCallbacks = {}) {
    this.canvas = canvas;
    this.callbacks = callbacks;
    this.dpr = typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1;
    const rect = canvas.getBoundingClientRect();
    this.width = Math.max(240, Math.round(rect.width || 420));
    this.height = Math.max(240, Math.round(rect.height || 560));
    this.rasterizer = new SceneRasterizer(this.width, this.height, this.dpr);
  }

  async init(): Promise<{ backend: GPUBackendKind; adapterInfo: string }> {
    this.compositor = await GPUCompositor.create(this.canvas);
    return { backend: this.compositor.backend, adapterInfo: this.compositor.adapterInfo };
  }

  getBackend(): { backend: GPUBackendKind; adapterInfo: string } {
    return {
      backend: this.compositor?.backend ?? 'canvas2d',
      adapterInfo: this.compositor?.adapterInfo ?? 'initializing',
    };
  }

  resize(width: number, height: number, dpr = typeof window !== 'undefined' ? window.devicePixelRatio || 1 : 1): void {
    this.width = Math.max(160, Math.round(width));
    this.height = Math.max(160, Math.round(height));
    this.dpr = dpr;
    this.rasterizer.resize(this.width, this.height, this.dpr);
    if (this.rawRecipe) {
      this.recompile();
    }
    this.renderAt(this.currentTime);
  }

  loadRecipe(
    recipe: Record<string, unknown>,
    seed: bigint | number | string = this.seed,
  ): { ok: boolean; validation: RecipeValidationResult; script: CompiledScript | null } {
    const validation = validateRecipeV5(recipe);
    if (!validation.ok) {
      this.stop();
      this.script = null;
      this.rawRecipe = null;
      return { ok: false, validation, script: null };
    }
    this.rawRecipe = recipe;
    this.seed = normalizeSeed(seed);
    this.recompile();
    this.currentTime = 0;
    this.renderAt(0);
    return { ok: true, validation, script: this.script };
  }

  private recompile(): void {
    if (!this.rawRecipe) return;
    this.script = compileRecipeV5(this.rawRecipe, {
      seed: this.seed,
      width: this.width,
      height: this.height,
    });
    this.rasterizer.prewarm(this.script);
    this.audio.prepare(this.script.audioCues, this.script.duration, this.script.space, `${this.script.id}:${this.seed}`);
  }

  setSeed(seed: bigint | number | string): CompiledScript | null {
    this.seed = normalizeSeed(seed);
    if (!this.rawRecipe) return null;
    const wasPlaying = this.playing;
    this.pause();
    this.recompile();
    this.currentTime = 0;
    if (wasPlaying) this.play();
    else this.renderAt(0);
    return this.script;
  }

  setTheme(theme: 'dark' | 'light'): void {
    this.theme = theme;
    this.renderAt(this.currentTime);
  }

  setMuted(muted: boolean): void {
    this.audio.setMuted(muted);
  }

  setLoop(loop: boolean): void {
    this.loop = loop;
  }

  getScript(): CompiledScript | null {
    return this.script;
  }

  getTime(): number {
    return this.currentTime;
  }

  isPlaying(): boolean {
    return this.playing;
  }

  play(): void {
    if (!this.script) return;
    if (this.currentTime >= this.script.duration - 0.01) this.currentTime = 0;
    this.playing = true;
    this.lastWallMs = performance.now();
    this.audio.play(this.currentTime);
    this.scheduleTick();
  }

  replay(): void {
    this.currentTime = 0;
    this.play();
  }

  pause(): void {
    this.playing = false;
    this.audio.stop();
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    this.renderAt(this.currentTime);
  }

  stop(): void {
    this.pause();
    this.currentTime = 0;
  }

  seek(time: number): void {
    if (!this.script) return;
    this.currentTime = Math.max(0, Math.min(time, this.script.duration));
    if (this.playing) {
      this.lastWallMs = performance.now();
      this.audio.play(this.currentTime);
    }
    this.renderAt(this.currentTime);
  }

  renderAt(time: number): void {
    if (!this.script || !this.compositor) return;
    const t0 = performance.now();
    const stats = this.rasterizer.renderFrame(this.script, time, this.theme);
    const uniforms = extractPostProcessUniforms(this.script, time, this.width, this.height);
    this.compositor.present(this.rasterizer.sceneCanvas, this.rasterizer.lightCanvas, uniforms);
    this.lastFrameMs = performance.now() - t0;

    this.callbacks.onTelemetry?.({
      time,
      duration: this.script.duration,
      playing: this.playing,
      fps: this.fps,
      frameMs: this.lastFrameMs,
      activeParticles: stats.activeParticles,
      activeCharacters: stats.activeCharacters,
      activeLights: stats.activeLights,
      backend: this.compositor.backend,
      adapterInfo: this.compositor.adapterInfo,
    });
  }

  private scheduleTick(): void {
    if (this.rafId !== null) cancelAnimationFrame(this.rafId);
    const tick = (now: number) => {
      if (!this.playing || !this.script) return;
      const dt = Math.min(0.05, Math.max(0, (now - this.lastWallMs) / 1000));
      this.lastWallMs = now;
      this.currentTime += dt;

      this.fpsAccum += dt;
      this.fpsFrames++;
      if (this.fpsAccum >= 0.4) {
        this.fps = Math.round(this.fpsFrames / this.fpsAccum);
        this.fpsAccum = 0;
        this.fpsFrames = 0;
      }

      if (this.currentTime >= this.script.duration) {
        if (this.loop) {
          this.currentTime = 0;
          this.audio.play(0);
        } else {
          this.currentTime = this.script.duration;
          this.playing = false;
          this.audio.stop();
          this.renderAt(this.currentTime);
          this.callbacks.onEnded?.();
          return;
        }
      }

      this.renderAt(this.currentTime);
      this.rafId = requestAnimationFrame(tick);
    };
    this.rafId = requestAnimationFrame(tick);
  }

  dispose(): void {
    this.stop();
    this.audio.dispose();
    this.compositor?.dispose();
  }
}
