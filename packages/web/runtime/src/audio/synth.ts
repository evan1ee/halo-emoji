/**
 * Deterministic procedural stereo PCM synthesizer ported from packages/ios/Sources/HaloFXAudio/EffectSynth.swift.
 * Pure arithmetic (no DOM/Web Audio dependencies) so it can be unit-tested in Node and played via Web Audio API.
 */
import { SplitMix } from '@halo-fx/core';
import type { AcousticSpace, CompiledAudioCue } from '../recipe/types.ts';

export const SAMPLE_RATE = 44_100;

export interface StereoAudioBuffer {
  sampleRate: number;
  left: Float32Array;
  right: Float32Array;
}

class PinkNoise {
  private b0 = 0; private b1 = 0; private b2 = 0; private b3 = 0;
  private b4 = 0; private b5 = 0; private b6 = 0;
  next(w: number): number {
    this.b0 = 0.99886 * this.b0 + w * 0.0555179;
    this.b1 = 0.99332 * this.b1 + w * 0.0750759;
    this.b2 = 0.96900 * this.b2 + w * 0.1538520;
    this.b3 = 0.86650 * this.b3 + w * 0.3104856;
    this.b4 = 0.55000 * this.b4 + w * 0.5329522;
    this.b5 = -0.7616 * this.b5 - w * 0.0168980;
    const pink = (this.b0 + this.b1 + this.b2 + this.b3 + this.b4 + this.b5 + this.b6 + w * 0.5362) * 0.14;
    this.b6 = w * 0.115926;
    return pink;
  }
}

class BrownNoise {
  private state = 0;
  next(w: number): number {
    this.state = (this.state + w * 0.045) * 0.985;
    return this.state * 4.2;
  }
}

class Biquad {
  private b0 = 1; private b1 = 0; private b2 = 0; private a1 = 0; private a2 = 0;
  private z1 = 0; private z2 = 0;

  setLowPass(cutoff: number, q = 0.707): void {
    const f = Math.min(Math.max(cutoff, 25), SAMPLE_RATE * 0.44);
    const w0 = (2 * Math.PI * f) / SAMPLE_RATE;
    const cosW = Math.cos(w0);
    const alpha = Math.sin(w0) / (2 * Math.max(q, 0.25));
    const invA0 = 1 / (1 + alpha);
    this.b0 = ((1 - cosW) * 0.5) * invA0;
    this.b1 = (1 - cosW) * invA0;
    this.b2 = this.b0;
    this.a1 = (-2 * cosW) * invA0;
    this.a2 = (1 - alpha) * invA0;
  }

  setBandPass(center: number, q = 1.5): void {
    const f = Math.min(Math.max(center, 30), SAMPLE_RATE * 0.44);
    const w0 = (2 * Math.PI * f) / SAMPLE_RATE;
    const cosW = Math.cos(w0);
    const alpha = Math.sin(w0) / (2 * Math.max(q, 0.25));
    const invA0 = 1 / (1 + alpha);
    this.b0 = alpha * invA0;
    this.b1 = 0;
    this.b2 = -this.b0;
    this.a1 = (-2 * cosW) * invA0;
    this.a2 = (1 - alpha) * invA0;
  }

  setHighPass(cutoff: number, q = 0.707): void {
    const f = Math.min(Math.max(cutoff, 25), SAMPLE_RATE * 0.44);
    const w0 = (2 * Math.PI * f) / SAMPLE_RATE;
    const cosW = Math.cos(w0);
    const alpha = Math.sin(w0) / (2 * Math.max(q, 0.25));
    const invA0 = 1 / (1 + alpha);
    this.b0 = ((1 + cosW) * 0.5) * invA0;
    this.b1 = -(1 + cosW) * invA0;
    this.b2 = this.b0;
    this.a1 = (-2 * cosW) * invA0;
    this.a2 = (1 - alpha) * invA0;
  }

  process(x: number): number {
    const y = this.b0 * x + this.z1;
    this.z1 = this.b1 * x - this.a1 * y + this.z2;
    this.z2 = this.b2 * x - this.a2 * y;
    return y;
  }
}

function friedlander(t: number, duration: number): number {
  if (t < 0 || t >= duration * 3.5) return 0;
  const u = t / Math.max(duration, 0.0002);
  const rise = Math.min(1, t / 0.00008);
  return rise * (1 - u) * Math.exp(-2.2 * u);
}

function addEcho(samples: Float32Array, delays: number[], gains: number[], damping: number): void {
  const dry = new Float32Array(samples);
  for (let d = 0; d < delays.length; d++) {
    const offset = Math.trunc(delays[d]! * SAMPLE_RATE);
    const gain = gains[d]!;
    let smooth = 0;
    for (let i = offset; i < samples.length; i++) {
      smooth += damping * (dry[i - offset]! - smooth);
      samples[i] = samples[i]! + smooth * gain;
    }
  }
}

function shapeVoice(voice: Float32Array, cue: CompiledAudioCue): Float32Array {
  if (voice.length === 0) return voice;
  let out = voice;
  if (cue.loopUntil !== null && cue.loopUntil > cue.time) {
    const total = Math.max(1, Math.trunc((cue.loopUntil - cue.time) * SAMPLE_RATE));
    const fade = Math.min(Math.max(1, Math.trunc(cue.crossfade * SAMPLE_RATE)), Math.floor(voice.length / 2));
    const stride = Math.max(1, voice.length - fade);
    const looped = new Float32Array(Math.max(total, voice.length));
    let offset = 0;
    while (offset < looped.length) {
      for (let i = 0; i < voice.length && offset + i < looped.length; i++) {
        let g = 1;
        if (offset > 0 && i < fade) g = i / fade;
        if (offset + stride < looped.length && i >= stride) g *= (voice.length - i) / fade;
        looped[offset + i] = looped[offset + i]! + voice[i]! * g;
      }
      offset += stride;
    }
    out = looped.subarray(0, total);
  }
  const attack = Math.trunc(Math.max(0, cue.attack) * SAMPLE_RATE);
  const release = Math.trunc(Math.max(0, cue.release) * SAMPLE_RATE);
  if (attack > 0 || release > 0) {
    const copy = new Float32Array(out);
    for (let i = 0; i < copy.length; i++) {
      let g = 1;
      if (attack > 0 && i < attack) g = i / attack;
      const left = copy.length - i;
      if (release > 0 && left < release) g *= left / release;
      copy[i] = copy[i]! * g;
    }
    return copy;
  }
  return out;
}

function synthVoice(cue: CompiledAudioCue, noise: SplitMix): Float32Array {
  const level = cue.intensity;
  const pitch = Math.max(0.25, Math.min(4.0, cue.pitch));
  const white = () => noise.unit() * 2 - 1;
  const pinkGen = new PinkNoise();
  const pink = () => pinkGen.next(white());
  const brownGen = new BrownNoise();
  const brown = () => brownGen.next(white());

  const make = (seconds: number, fn: (t: number, i: number) => number): Float32Array => {
    const n = Math.max(1, Math.trunc(seconds * SAMPLE_RATE));
    const buf = new Float32Array(n);
    for (let i = 0; i < n; i++) buf[i] = fn(i / SAMPLE_RATE, i);
    return buf;
  };

  const modalBell = (seconds: number, baseHz: number, partials: readonly [number, number, number][], gain = 0.45) =>
    make(seconds, (t) => {
      let sum = 0;
      for (const [ratio, amp, decay] of partials) {
        sum += amp * Math.sin(2 * Math.PI * baseHz * pitch * ratio * t) * Math.exp(-t * decay);
      }
      const strike = Math.exp(-t * 140) * white() * 0.12;
      return (sum + strike) * level * gain;
    });

  switch (cue.sound) {
    case 'boom':
    case 'cannon': {
      const airLP = new Biquad();
      const punchBP = new Biquad();
      punchBP.setBandPass(135 * pitch, 0.75);
      const rumbleLP = new Biquad();
      rumbleLP.setLowPass(185 * pitch, 0.7);
      const dur = cue.sound === 'cannon' ? 1.5 : 1.9;
      return make(dur, (t, i) => {
        if ((i & 15) === 0) airLP.setLowPass((130 + 8200 * Math.exp(-t * 13.5)) * pitch, 0.72);
        const w = white();
        const p = pink();
        const b = brown();
        const shock = friedlander(t, 0.008) * 1.4;
        const blast = airLP.process(w * 0.65 + p * 0.85) * Math.exp(-t * 5.2);
        const punch = punchBP.process(p * 1.4 + b) * Math.exp(-t * 7.5);
        const rumble = rumbleLP.process(b * 1.5) * Math.exp(-t * 1.9);
        return (shock + blast * 0.75 + punch * 0.7 + rumble * 0.65) * level * 0.42;
      });
    }

    case 'bang':
    case 'clap':
    case 'cameraSnap': {
      const bp = new Biquad();
      bp.setBandPass((cue.sound === 'cameraSnap' ? 2800 : cue.sound === 'clap' ? 1400 : 900) * pitch, 1.1);
      const dur = cue.sound === 'cameraSnap' ? 0.14 : 0.28;
      return make(dur, (t) => {
        const snap = friedlander(t, 0.003) * 1.1;
        const body = bp.process(white()) * Math.exp(-t * (cue.sound === 'cameraSnap' ? 42 : 20));
        return (snap * 0.55 + body * 0.85) * level * 0.65;
      });
    }

    case 'fizz':
    case 'steamHiss': {
      const hp = new Biquad();
      hp.setHighPass((cue.sound === 'steamHiss' ? 2400 : 3800) * pitch, 0.8);
      return make(0.65, (t) => {
        const env = Math.min(1, t / 0.02) * Math.exp(-t * 1.4);
        const crack = Math.abs(white()) > 0.96 ? white() * 0.8 : 0;
        return (hp.process(white() * 0.55 + pink() * 0.35) + crack * 0.3) * env * level * 0.42;
      });
    }

    case 'crackle': {
      const hp = new Biquad();
      hp.setHighPass(1900 * pitch, 0.9);
      return make(0.95, (t) => {
        const pop = noise.unit() < 0.0035 ? (noise.unit() * 2 - 1) * 1.8 : 0;
        const bed = hp.process(white() * 0.18 + pop) * Math.exp(-t * 2.2);
        return bed * level * 0.65;
      });
    }

    case 'pop':
    case 'bubblePop':
    case 'corkPop':
    case 'kissPop': {
      const f0 = cue.sound === 'corkPop' ? 260 : cue.sound === 'bubblePop' ? 420 : cue.sound === 'kissPop' ? 520 : 320;
      const f1 = cue.sound === 'corkPop' ? 1180 : cue.sound === 'bubblePop' ? 1350 : 960;
      return make(0.18, (t) => {
        const sweep = f0 + (f1 - f0) * (1 - Math.exp(-t * 36));
        const body = Math.sin(2 * Math.PI * sweep * pitch * t) * Math.exp(-t * 28);
        const transient = friedlander(t, 0.0025) * 0.5;
        return (body * 0.85 + transient) * level * 0.7;
      });
    }

    case 'boing': {
      return make(0.55, (t) => {
        const freq = (165 + 220 * (1 - Math.exp(-t * 11)) + 34 * Math.sin(2 * Math.PI * 14 * t) * Math.exp(-t * 4)) * pitch;
        return Math.sin(2 * Math.PI * freq * t) * Math.exp(-t * 4.5) * level * 0.55;
      });
    }

    case 'honk': {
      const bp = new Biquad();
      bp.setBandPass(920 * pitch, 2.2);
      return make(0.38, (t) => {
        const f = (380 + 25 * Math.sin(2 * Math.PI * 18 * t)) * pitch;
        const saw = 2 * ((t * f) % 1) - 1;
        const env = Math.min(1, t / 0.015) * Math.exp(-Math.max(0, t - 0.18) * 14);
        return bp.process(saw) * env * level * 0.65;
      });
    }

    case 'squeeze':
    case 'snip':
    case 'lockClick': {
      const bp = new Biquad();
      bp.setBandPass((cue.sound === 'lockClick' ? 2200 : cue.sound === 'snip' ? 3100 : 880) * pitch, 3.0);
      const dur = cue.sound === 'squeeze' ? 0.28 : 0.12;
      return make(dur, (t) => {
        const f = (cue.sound === 'squeeze' ? 420 + 480 * t : 1600) * pitch;
        const s = Math.sin(2 * Math.PI * f * t) * 0.45 + bp.process(white()) * 0.55;
        return s * Math.exp(-t * (cue.sound === 'squeeze' ? 8 : 34)) * level * 0.5;
      });
    }

    case 'swoosh':
    case 'breeze':
    case 'flutter':
    case 'vortex': {
      const bp = new Biquad();
      const dur = cue.sound === 'breeze' || cue.sound === 'vortex' ? 1.1 : 0.45;
      return make(dur, (t, i) => {
        if ((i & 15) === 0) {
          const u = t / dur;
          const center = cue.sound === 'flutter'
            ? (500 + 350 * Math.sin(2 * Math.PI * 14 * t)) * pitch
            : (280 + 1800 * Math.sin(u * Math.PI)) * pitch;
          bp.setBandPass(center, cue.sound === 'vortex' ? 2.6 : 1.4);
        }
        const env = Math.sin(Math.min(1, t / dur) * Math.PI);
        return bp.process(pink() * 1.1 + white() * 0.35) * env * level * 0.58;
      });
    }

    case 'launch':
    case 'roar':
    case 'fire': {
      const lp = new Biquad();
      const dur = cue.sound === 'launch' ? 1.25 : 1.1;
      return make(dur, (t, i) => {
        if ((i & 15) === 0) {
          const cut = (cue.sound === 'launch' ? 450 + 2400 * (t / dur) : 650 + 500 * Math.sin(t * 7)) * pitch;
          lp.setLowPass(cut, 0.9);
        }
        const env = Math.min(1, t / 0.08) * Math.exp(-Math.max(0, t - dur * 0.55) * 3.5);
        return lp.process(brown() * 0.9 + pink() * 0.75 + white() * 0.25) * env * level * 0.45;
      });
    }

    case 'thunder': {
      const lp = new Biquad();
      lp.setLowPass(260 * pitch, 0.7);
      return make(2.1, (t) => {
        const crack = friedlander(t, 0.012) * 0.9 + friedlander(t - 0.14, 0.018) * 0.6;
        const roll = lp.process(brown() * 1.3 + pink() * 0.6) * (0.7 + 0.3 * Math.sin(t * 9.5)) * Math.exp(-t * 1.35);
        return (crack * 0.6 + roll) * level * 0.48;
      });
    }

    case 'zap':
    case 'glitch': {
      const bp = new Biquad();
      bp.setBandPass(1800 * pitch, 2.0);
      return make(0.32, (t) => {
        const f = (1200 * Math.exp(-t * 12) + 140) * pitch;
        const buzz = Math.sign(Math.sin(2 * Math.PI * f * t)) * 0.5;
        const arc = bp.process(white()) * 0.7;
        return (buzz + arc) * Math.exp(-t * 9.5) * level * 0.48;
      });
    }

    case 'whistle':
    case 'siren': {
      return make(0.75, (t) => {
        const f = cue.sound === 'siren'
          ? (580 + 280 * Math.sin(2 * Math.PI * 3.2 * t)) * pitch
          : (720 + 1100 * Math.min(1, t / 0.65)) * pitch;
        const env = Math.sin(Math.min(1, t / 0.75) * Math.PI);
        return (Math.sin(2 * Math.PI * f * t) * 0.75 + pink() * 0.12) * env * level * 0.45;
      });
    }

    case 'bell':
    case 'gong':
    case 'clink':
    case 'ice': {
      const base = cue.sound === 'gong' ? 145 : cue.sound === 'clink' ? 1680 : cue.sound === 'ice' ? 2150 : 880;
      const dur = cue.sound === 'gong' ? 1.8 : cue.sound === 'bell' ? 1.1 : 0.55;
      return modalBell(dur, base, [
        [1.0, 0.75, cue.sound === 'gong' ? 1.5 : 4.2],
        [2.02, 0.42, 6.2],
        [2.76, 0.28, 8.5],
        [4.07, 0.16, 11.0],
      ]);
    }

    case 'chime':
    case 'sparklePing':
    case 'windChime':
    case 'laughChime':
    case 'shimmer': {
      const base = cue.sound === 'sparklePing' ? 1568 : cue.sound === 'windChime' ? 1175 : 1046;
      return modalBell(0.75, base, [
        [1.0, 0.65, 5.5],
        [1.5, 0.35, 7.0],
        [2.0, 0.25, 8.5],
        [3.0, 0.15, 11.0],
      ], 0.42);
    }

    case 'harp':
    case 'notePluck':
    case 'lullaby': {
      const notes = cue.sound === 'harp' ? [523.25, 659.25, 783.99, 1046.5] : cue.sound === 'lullaby' ? [440, 554.37, 659.25] : [587.33];
      return make(0.95, (t) => {
        let sum = 0;
        for (let n = 0; n < notes.length; n++) {
          const dt = t - n * 0.075;
          if (dt < 0) continue;
          const f = notes[n]! * pitch;
          sum += (Math.sin(2 * Math.PI * f * dt) * 0.7 + Math.sin(4 * Math.PI * f * dt) * 0.25) * Math.exp(-dt * 4.8);
        }
        return sum * level * 0.38;
      });
    }

    case 'fanfare':
    case 'arcade': {
      const notes = cue.sound === 'arcade' ? [523.25, 659.25, 783.99, 1046.5] : [392, 523.25, 659.25, 783.99];
      return make(0.85, (t) => {
        const idx = Math.min(notes.length - 1, Math.floor(t / 0.14));
        const localT = t - idx * 0.14;
        const f = notes[idx]! * pitch;
        const wave = cue.sound === 'arcade'
          ? Math.sign(Math.sin(2 * Math.PI * f * t)) * 0.45
          : Math.sin(2 * Math.PI * f * t) * 0.6 + Math.sin(4 * Math.PI * f * t) * 0.25 + Math.sin(6 * Math.PI * f * t) * 0.12;
        return wave * Math.exp(-localT * 4.5) * Math.exp(-t * 1.2) * level * 0.42;
      });
    }

    case 'padSwell':
    case 'crystalChoir': {
      const chord = cue.sound === 'crystalChoir' ? [523.25, 659.25, 783.99, 987.77] : [261.63, 329.63, 392.0];
      return make(1.4, (t) => {
        const env = Math.sin(Math.min(1, t / 1.4) * Math.PI);
        let sum = 0;
        for (const hz of chord) {
          sum += Math.sin(2 * Math.PI * hz * pitch * t) * 0.3 + Math.sin(2 * Math.PI * hz * pitch * 1.004 * t) * 0.2;
        }
        return sum * env * level * 0.32;
      });
    }

    case 'heartbeat':
    case 'bassDrop': {
      const dur = cue.sound === 'bassDrop' ? 0.95 : 0.65;
      return make(dur, (t) => {
        if (cue.sound === 'bassDrop') {
          const f = (130 * Math.exp(-t * 3.8) + 36) * pitch;
          return Math.sin(2 * Math.PI * f * t) * Math.exp(-t * 2.4) * level * 0.72;
        }
        const beat = (dt: number) => (dt >= 0 ? Math.sin(2 * Math.PI * 58 * pitch * dt) * Math.exp(-dt * 18) : 0);
        return (beat(t) + beat(t - 0.22) * 0.75) * level * 0.75;
      });
    }

    case 'discoBeat':
    case 'drumroll': {
      const step = cue.sound === 'drumroll' ? 0.065 : 0.28;
      return make(1.15, (t) => {
        const local = t % step;
        const kick = Math.sin(2 * Math.PI * (120 * Math.exp(-local * 26) + 45) * pitch * local) * Math.exp(-local * 16);
        const hat = white() * Math.exp(-local * 55) * 0.25;
        return (kick * 0.75 + hat) * level * 0.55;
      });
    }

    case 'rain':
    case 'splash':
    case 'applause': {
      const bp = new Biquad();
      bp.setBandPass((cue.sound === 'splash' ? 1100 : cue.sound === 'applause' ? 1600 : 2200) * pitch, 0.9);
      const dur = cue.sound === 'splash' ? 0.65 : 1.1;
      return make(dur, (t) => {
        const env = cue.sound === 'splash' ? Math.exp(-t * 4.2) : Math.sin(Math.min(1, t / dur) * Math.PI);
        const bursts = cue.sound === 'applause' ? 0.6 + 0.4 * Math.abs(Math.sin(t * 29)) : 1;
        return bp.process(pink() * 0.8 + white() * 0.5) * env * bursts * level * 0.5;
      });
    }

    default: {
      return modalBell(0.35, 660, [
        [1, 0.7, 9],
        [2, 0.3, 14],
      ]);
    }
  }
}

export function synthesizeAudio(
  cues: readonly CompiledAudioCue[],
  duration: number,
  space: AcousticSpace = 'outdoor',
): StereoAudioBuffer {
  const frames = Math.max(1, Math.trunc((Math.max(duration, 0.5) + 0.45) * SAMPLE_RATE));
  const left = new Float32Array(frames);
  const right = new Float32Array(frames);

  for (const cue of cues) {
    const noise = new SplitMix(cue.variation);
    let voice = synthVoice(cue, noise);
    voice = shapeVoice(voice, cue);
    const start = Math.max(0, Math.trunc(cue.time * SAMPLE_RATE));
    const angle = ((cue.pan * 0.72 + 1) * Math.PI) / 4;
    const gL = Math.cos(angle);
    const gR = Math.sin(angle);
    const len = Math.min(voice.length, frames - start);
    for (let i = 0; i < len; i++) {
      const s = voice[i]!;
      left[start + i] = left[start + i]! + s * gL;
      right[start + i] = right[start + i]! + s * gR;
    }
  }

  switch (space) {
    case 'intimate':
      addEcho(left, [0.031, 0.067], [0.12, 0.06], 0.35);
      addEcho(right, [0.037, 0.073], [0.12, 0.06], 0.35);
      break;
    case 'studio':
      addEcho(left, [0.043, 0.089], [0.14, 0.08], 0.42);
      addEcho(right, [0.049, 0.097], [0.14, 0.08], 0.42);
      break;
    case 'outdoor':
      addEcho(left, [0.093, 0.151, 0.237], [0.22, 0.15, 0.09], 0.25);
      addEcho(right, [0.107, 0.173, 0.211], [0.22, 0.15, 0.09], 0.25);
      break;
    case 'cathedral':
      addEcho(left, [0.079, 0.143, 0.229, 0.347], [0.26, 0.20, 0.14, 0.09], 0.22);
      addEcho(right, [0.089, 0.163, 0.257, 0.373], [0.26, 0.20, 0.14, 0.09], 0.22);
      break;
  }

  for (let i = 0; i < frames; i++) {
    left[i] = Math.tanh(left[i]! * 1.1) * 0.8;
    right[i] = Math.tanh(right[i]! * 1.1) * 0.8;
  }

  return { sampleRate: SAMPLE_RATE, left, right };
}
