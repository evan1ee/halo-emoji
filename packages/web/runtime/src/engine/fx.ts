/**
 * Reusable FX Library (mirrors packages/ios/Sources/HaloFXCore/FXLibrary.swift).
 * Compiles all 12 declarative `fx.*` cues deterministically using SplitMix into particles and washes.
 */
import { SplitMix } from '@halo-fx/core';
import type {
  CharacterTrack,
  CompiledParticle,
  CompiledShake,
  CompiledWash,
  InteractionEvent,
  ParticleKind,
  RGBA,
} from '../recipe/types.ts';
import { evaluateCharacterPose } from './emoji.ts';

export interface FXCueInput {
  fx: string;
  at: unknown;
  target?: unknown;
  start: number;
  duration: number;
  intensity: number;
  scale: number;
  direction?: number;
  colors: RGBA[];
  layer?: 'back' | 'light' | 'front' | 'auto';
  params: Record<string, unknown>;
  seed: bigint;
}

export interface FXStageSink {
  width: number;
  height: number;
  scale: number;
  back: CompiledParticle[];
  light: CompiledParticle[];
  front: CompiledParticle[];
  flashes: CompiledWash[];
  shakes: CompiledShake[];
}

function defaultPalette(kind: string): RGBA[] {
  switch (kind) {
    case 'fx.impact.explosion':
    case 'fx.fire.flames':
      return [
        { r: 1.0, g: 0.92, b: 0.55, a: 1 },
        { r: 1.0, g: 0.52, b: 0.12, a: 1 },
        { r: 0.92, g: 0.22, b: 0.06, a: 1 },
      ];
    case 'fx.impact.shockwave':
      return [
        { r: 1.0, g: 0.88, b: 0.65, a: 1 },
        { r: 1.0, g: 0.58, b: 0.2, a: 1 },
      ];
    case 'fx.impact.sparks':
      return [
        { r: 1.0, g: 0.95, b: 0.65, a: 1 },
        { r: 1.0, g: 0.68, b: 0.18, a: 1 },
      ];
    case 'fx.impact.flash':
      return [{ r: 1.0, g: 0.96, b: 0.86, a: 1 }];
    case 'fx.impact.debris':
      return [
        { r: 0.28, g: 0.25, b: 0.24, a: 1 },
        { r: 0.48, g: 0.42, b: 0.38, a: 1 },
        { r: 0.85, g: 0.42, b: 0.16, a: 1 },
      ];
    case 'fx.fire.smoke':
      return [
        { r: 0.36, g: 0.35, b: 0.38, a: 0.72 },
        { r: 0.24, g: 0.24, b: 0.27, a: 0.65 },
      ];
    case 'fx.celebration.confetti':
      return [
        { r: 1.0, g: 0.26, b: 0.42, a: 1 },
        { r: 1.0, g: 0.80, b: 0.14, a: 1 },
        { r: 0.20, g: 0.78, b: 1.0, a: 1 },
        { r: 0.45, g: 0.92, b: 0.42, a: 1 },
        { r: 0.78, g: 0.36, b: 1.0, a: 1 },
      ];
    case 'fx.energy.lightning':
      return [
        { r: 0.55, g: 0.88, b: 1.0, a: 1 },
        { r: 0.82, g: 0.96, b: 1.0, a: 1 },
      ];
    case 'fx.light.glow':
      return [{ r: 1.0, g: 0.84, b: 0.36, a: 0.78 }];
    case 'fx.motion.trail':
      return [
        { r: 0.95, g: 0.92, b: 1.0, a: 1 },
        { r: 0.55, g: 0.82, b: 1.0, a: 1 },
      ];
    default:
      return [
        { r: 1.0, g: 0.92, b: 0.48, a: 1 },
        { r: 1.0, g: 0.72, b: 0.92, a: 1 },
        { r: 0.72, g: 0.92, b: 1.0, a: 1 },
      ];
  }
}

export function resolveAnchor(
  anchor: unknown,
  time: number,
  characters: readonly CharacterTrack[],
  events: Record<string, InteractionEvent>,
  width: number,
  height: number,
): { x: number; y: number } {
  if (Array.isArray(anchor) && anchor.length === 2 && typeof anchor[0] === 'number' && typeof anchor[1] === 'number') {
    return { x: anchor[0] * width, y: anchor[1] * height };
  }
  if (anchor && typeof anchor === 'object') {
    const o = anchor as Record<string, unknown>;
    const off = Array.isArray(o.offset) && o.offset.length === 2 ? (o.offset as [number, number]) : [0, 0];
    if (typeof o.character === 'string') {
      const track = characters.find((c) => c.id === o.character);
      if (track) {
        const clamped = Math.min(Math.max(time, track.start), track.end);
        const pose = evaluateCharacterPose(track, clamped);
        if (pose) return { x: (pose.x + off[0]) * width, y: (pose.y + off[1]) * height };
      }
      return { x: (0.5 + off[0]) * width, y: (0.5 + off[1]) * height };
    }
    if (typeof o.event === 'string') {
      const ev = events[o.event];
      if (ev) return { x: (ev.x + off[0]) * width, y: (ev.y + off[1]) * height };
      return { x: (0.5 + off[0]) * width, y: (0.5 + off[1]) * height };
    }
  }
  return { x: 0.5 * width, y: 0.5 * height };
}

function makeParticle(partial: Partial<CompiledParticle> & { kind: ParticleKind; color: RGBA; originX: number; originY: number; delay: number; life: number; size: number }): CompiledParticle {
  return {
    variant: '',
    vx: 0,
    vy: 0,
    gravity: 0,
    drag: 0,
    trail: 0,
    twinkle: false,
    spin: 0,
    flip: 0,
    sway: 0,
    swayRate: 0,
    phase: 0,
    bob: 0,
    beats: [],
    glyph: '',
    points: [],
    orientToPath: false,
    motion: { type: 'ballistic' },
    material: null,
    stretch: 0,
    sizeCurve: [],
    opacityCurve: [],
    colorCurve: [],
    depth: null,
    ...partial,
  };
}

export function compileFXCue(
  cue: FXCueInput,
  sink: FXStageSink,
  characters: readonly CharacterTrack[],
  events: Record<string, InteractionEvent>,
): void {
  const rng = new SplitMix(cue.seed);
  const palette = cue.colors.length > 0 ? cue.colors : defaultPalette(cue.fx);
  const s = sink.scale * cue.scale;
  const origin = resolveAnchor(cue.at, cue.start, characters, events, sink.width, sink.height);
  const emit = (p: CompiledParticle, defLayer: 'back' | 'light' | 'front') => {
    const target = cue.layer && cue.layer !== 'auto' ? cue.layer : defLayer;
    sink[target].push(p);
  };
  const num = (k: string, fb: number) => (typeof cue.params[k] === 'number' ? (cue.params[k] as number) : fb);

  switch (cue.fx) {
    case 'fx.impact.explosion': {
      emit(
        makeParticle({
          kind: 'flash',
          color: palette[0]!,
          originX: origin.x,
          originY: origin.y,
          delay: cue.start,
          life: Math.min(cue.duration * 0.22, 0.16),
          size: num('coreSize', 88) * s * cue.intensity,
        }),
        'light',
      );
      emit(
        makeParticle({
          kind: 'ring',
          color: palette[0]!,
          originX: origin.x,
          originY: origin.y,
          delay: cue.start,
          life: Math.min(cue.duration * 0.55, 0.48),
          size: 150 * s * cue.intensity,
        }),
        'light',
      );
      const flameCount = Math.round(num('flameCount', 18) * cue.intensity);
      for (let i = 0; i < flameCount; i++) {
        const a = rng.range(0, Math.PI * 2);
        const spd = rng.range(80, 260) * s;
        emit(
          makeParticle({
            kind: 'flame',
            color: rng.pick(palette),
            originX: origin.x,
            originY: origin.y,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: -90 * s,
            drag: 3.2,
            delay: cue.start + rng.range(0, 0.05),
            life: rng.range(0.3, 0.65) * Math.max(0.6, cue.duration),
            size: rng.range(18, 36) * s,
            material: 'combustion',
          }),
          'front',
        );
      }
      const sparkCount = Math.round(num('sparkCount', 26) * cue.intensity);
      for (let i = 0; i < sparkCount; i++) {
        const a = rng.range(0, Math.PI * 2);
        const spd = rng.range(220, 580) * s;
        emit(
          makeParticle({
            kind: 'spark',
            color: rng.pick(palette),
            originX: origin.x,
            originY: origin.y,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: 340 * s,
            drag: 1.6,
            delay: cue.start + rng.range(0, 0.04),
            life: rng.range(0.35, 0.75),
            size: rng.range(2, 4) * s,
            trail: 0.16,
            material: cue.colors.length === 0 ? 'ember' : null,
          }),
          'light',
        );
      }
      break;
    }

    case 'fx.impact.shockwave': {
      const rings = Math.max(1, Math.round(num('rings', 2)));
      for (let i = 0; i < rings; i++) {
        emit(
          makeParticle({
            kind: 'ring',
            color: palette[i % palette.length]!,
            originX: origin.x,
            originY: origin.y,
            delay: cue.start + i * 0.08,
            life: cue.duration * (0.75 + i * 0.15),
            size: num('radius', 180) * s * (1 + i * 0.25),
          }),
          'light',
        );
      }
      break;
    }

    case 'fx.impact.sparks': {
      const count = Math.round(num('count', 24) * cue.intensity);
      const spread = num('spread', Math.PI * 2);
      const baseAngle = cue.direction ?? 0;
      for (let i = 0; i < count; i++) {
        const a = baseAngle + rng.range(-spread * 0.5, spread * 0.5);
        const spd = rng.range(180, 480) * s;
        emit(
          makeParticle({
            kind: 'spark',
            color: rng.pick(palette),
            originX: origin.x,
            originY: origin.y,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: 380 * s,
            drag: 1.8,
            delay: cue.start + rng.range(0, 0.06),
            life: rng.range(0.25, Math.max(0.35, cue.duration)),
            size: rng.range(1.8, 3.6) * s,
            trail: 0.18,
            material: cue.colors.length === 0 ? 'ember' : null,
          }),
          'light',
        );
      }
      break;
    }

    case 'fx.impact.flash': {
      sink.flashes.push({
        time: cue.start,
        color: palette[0]!,
        strength: 0.35 * cue.intensity,
        life: Math.min(cue.duration, 0.22),
      });
      sink.shakes.push({
        time: cue.start,
        amplitude: 8 * cue.intensity * s,
        life: Math.min(cue.duration, 0.3),
        frequency: 26,
        phase: rng.range(0, Math.PI * 2),
      });
      break;
    }

    case 'fx.impact.debris': {
      const count = Math.round(num('count', 18) * cue.intensity);
      for (let i = 0; i < count; i++) {
        const a = rng.range(-Math.PI * 0.92, -Math.PI * 0.08);
        const spd = rng.range(220, 520) * s;
        emit(
          makeParticle({
            kind: 'shard',
            color: rng.pick(palette),
            originX: origin.x,
            originY: origin.y,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: 980 * s,
            drag: 0.4,
            delay: cue.start + rng.range(0, 0.04),
            life: rng.range(0.6, Math.max(0.7, cue.duration)),
            size: rng.range(5, 11) * s,
            spin: rng.range(-8, 8),
          }),
          'front',
        );
      }
      break;
    }

    case 'fx.fire.flames': {
      const count = Math.round(num('count', 22) * cue.intensity);
      for (let i = 0; i < count; i++) {
        const a = rng.range(-Math.PI * 0.72, -Math.PI * 0.28);
        const spd = rng.range(55, 165) * s;
        emit(
          makeParticle({
            kind: 'flame',
            color: rng.pick(palette),
            originX: origin.x + rng.range(-24, 24) * s,
            originY: origin.y + rng.range(-8, 8) * s,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: -110 * s,
            drag: 1.5,
            delay: cue.start + rng.range(0, cue.duration * 0.55),
            life: rng.range(0.35, 0.7),
            size: rng.range(16, 30) * s,
            material: 'combustion',
          }),
          'front',
        );
      }
      break;
    }

    case 'fx.fire.smoke': {
      const count = Math.round(num('count', 14) * cue.intensity);
      for (let i = 0; i < count; i++) {
        const a = rng.range(-Math.PI * 0.7, -Math.PI * 0.3);
        const spd = rng.range(30, 90) * s;
        emit(
          makeParticle({
            kind: 'smoke',
            color: rng.pick(palette),
            originX: origin.x + rng.range(-20, 20) * s,
            originY: origin.y + rng.range(-10, 10) * s,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: -28 * s,
            drag: 1.2,
            delay: cue.start + rng.range(0, cue.duration * 0.45),
            life: rng.range(0.8, Math.max(1.0, cue.duration)),
            size: rng.range(20, 40) * s,
            material: 'billow',
            opacityCurve: [
              { t: 0, value: 0.75 },
              { t: 1, value: 0 },
            ],
            sizeCurve: [
              { t: 0, value: 0.6 },
              { t: 1, value: 1.7 },
            ],
          }),
          'back',
        );
      }
      break;
    }

    case 'fx.celebration.confetti': {
      const count = Math.round(num('count', 42) * cue.intensity);
      const variants = ['rectangle', 'circle', 'streamer'];
      for (let i = 0; i < count; i++) {
        const a = rng.range(-Math.PI * 0.88, -Math.PI * 0.12);
        const spd = rng.range(240, 620) * s;
        emit(
          makeParticle({
            kind: 'confetti',
            variant: rng.pick(variants),
            color: rng.pick(palette),
            originX: origin.x,
            originY: origin.y,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            gravity: 340 * s,
            drag: 2.1,
            delay: cue.start + rng.range(0, 0.08),
            life: rng.range(1.1, Math.max(1.4, cue.duration)),
            size: rng.range(5, 9) * s,
            spin: rng.range(-6, 6),
            flip: rng.range(3, 8),
            sway: rng.range(6, 16) * s,
            swayRate: rng.range(1.5, 3.0),
            phase: rng.range(0, Math.PI * 2),
            material: i % 3 === 0 ? 'foil' : 'paper',
          }),
          'front',
        );
      }
      break;
    }

    case 'fx.energy.lightning': {
      const target = cue.target
        ? resolveAnchor(cue.target, cue.start, characters, events, sink.width, sink.height)
        : { x: origin.x, y: origin.y - 160 * s };
      const bolts = Math.max(1, Math.round(num('bolts', 2)));
      for (let b = 0; b < bolts; b++) {
        const segs = 9;
        const pts: { x: number; y: number }[] = [];
        for (let i = 0; i <= segs; i++) {
          const u = i / segs;
          const j = i === 0 || i === segs ? 0 : rng.range(-22, 22) * s;
          pts.push({
            x: origin.x + (target.x - origin.x) * u + j,
            y: origin.y + (target.y - origin.y) * u + j * 0.35,
          });
        }
        emit(
          makeParticle({
            kind: 'bolt',
            color: palette[b % palette.length]!,
            originX: origin.x,
            originY: origin.y,
            delay: cue.start + b * 0.05,
            life: Math.min(0.32, cue.duration * 0.55),
            size: rng.range(2.5, 4.5) * s,
            points: pts,
          }),
          'light',
        );
      }
      break;
    }

    case 'fx.light.glow': {
      emit(
        makeParticle({
          kind: 'glow',
          color: palette[0]!,
          originX: origin.x,
          originY: origin.y,
          delay: cue.start,
          life: cue.duration,
          size: num('radius', 120) * s * cue.intensity,
        }),
        'back',
      );
      break;
    }

    case 'fx.motion.trail': {
      const count = Math.round(num('count', 14) * cue.intensity);
      const baseAngle = cue.direction ?? Math.PI;
      for (let i = 0; i < count; i++) {
        const a = baseAngle + rng.range(-0.35, 0.35);
        const spd = rng.range(120, 320) * s;
        emit(
          makeParticle({
            kind: i % 3 === 0 ? 'comet' : 'spark',
            color: rng.pick(palette),
            originX: origin.x + rng.range(-12, 12) * s,
            originY: origin.y + rng.range(-12, 12) * s,
            vx: Math.cos(a) * spd,
            vy: Math.sin(a) * spd,
            drag: 2.0,
            delay: cue.start + (i / Math.max(1, count)) * cue.duration * 0.65,
            life: rng.range(0.22, 0.45),
            size: rng.range(2.5, 5) * s,
            trail: 0.2,
          }),
          'light',
        );
      }
      break;
    }

    case 'fx.magic.sparkles':
    default: {
      const count = Math.round(num('count', 20) * cue.intensity);
      const radius = num('radius', 64) * s;
      for (let i = 0; i < count; i++) {
        const a = rng.range(0, Math.PI * 2);
        const r = rng.range(8, radius);
        emit(
          makeParticle({
            kind: i % 2 === 0 ? 'star' : 'spark',
            color: rng.pick(palette),
            originX: origin.x + Math.cos(a) * r,
            originY: origin.y + Math.sin(a) * r,
            vx: Math.cos(a) * rng.range(14, 48) * s,
            vy: Math.sin(a) * rng.range(14, 48) * s - 22 * s,
            drag: 1.5,
            delay: cue.start + rng.range(0, cue.duration * 0.55),
            life: rng.range(0.4, Math.max(0.55, cue.duration * 0.7)),
            size: rng.range(4, 10) * s,
            twinkle: true,
            phase: rng.range(0, Math.PI * 2),
          }),
          'light',
        );
      }
      break;
    }
  }
}
