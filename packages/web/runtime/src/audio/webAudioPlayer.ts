/**
 * Web Audio API playback engine for deterministic synthesized Halo Emoji stereo buffers.
 */
import type { AcousticSpace, CompiledAudioCue } from '../recipe/types.ts';
import { synthesizeAudio, type StereoAudioBuffer } from './synth.ts';

export class WebAudioPlayer {
  private ctx: AudioContext | null = null;
  private gainNode: GainNode | null = null;
  private source: AudioBufferSourceNode | null = null;
  private cachedBuffer: AudioBuffer | null = null;
  private cachedKey = '';
  private muted = false;
  private volume = 0.85;

  private ensureContext(): AudioContext | null {
    if (typeof window === 'undefined') return null;
    const Ctor = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctor) return null;
    if (!this.ctx) {
      this.ctx = new Ctor();
      this.gainNode = this.ctx.createGain();
      this.gainNode.gain.value = this.muted ? 0 : this.volume;
      this.gainNode.connect(this.ctx.destination);
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  prepare(cues: readonly CompiledAudioCue[], duration: number, space: AcousticSpace, cacheKey: string): StereoAudioBuffer | null {
    if (cues.length === 0) {
      this.cachedBuffer = null;
      this.cachedKey = cacheKey;
      return null;
    }
    const pcm = synthesizeAudio(cues, duration, space);
    const ctx = this.ensureContext();
    if (ctx) {
      const buf = ctx.createBuffer(2, pcm.left.length, pcm.sampleRate);
      buf.copyToChannel(new Float32Array(pcm.left), 0);
      buf.copyToChannel(new Float32Array(pcm.right), 1);
      this.cachedBuffer = buf;
      this.cachedKey = cacheKey;
    }
    return pcm;
  }

  play(offsetSeconds = 0): void {
    this.stop();
    if (this.muted || !this.cachedBuffer) return;
    const ctx = this.ensureContext();
    if (!ctx || !this.gainNode) return;
    const src = ctx.createBufferSource();
    src.buffer = this.cachedBuffer;
    src.connect(this.gainNode);
    const clamped = Math.max(0, Math.min(offsetSeconds, Math.max(0, this.cachedBuffer.duration - 0.01)));
    try {
      src.start(0, clamped);
      this.source = src;
    } catch {
      // Ignore if AudioContext not yet unlocked
    }
  }

  stop(): void {
    if (this.source) {
      try {
        this.source.stop();
      } catch {
        // Already stopped
      }
      this.source.disconnect();
      this.source = null;
    }
  }

  setMuted(muted: boolean): void {
    this.muted = muted;
    if (this.gainNode && this.ctx) {
      this.gainNode.gain.setValueAtTime(muted ? 0 : this.volume, this.ctx.currentTime);
    }
    if (muted) this.stop();
  }

  isMuted(): boolean {
    return this.muted;
  }

  getCacheKey(): string {
    return this.cachedKey;
  }

  dispose(): void {
    this.stop();
    if (this.ctx) {
      this.ctx.close().catch(() => {});
      this.ctx = null;
      this.gainNode = null;
    }
  }
}
