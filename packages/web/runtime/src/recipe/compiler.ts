/**
 * Deterministic Schema 5 Recipe Compiler (`compileRecipeV5`).
 * Converts a validated Schema 5 JSON document + 64-bit seed + stage dimensions into an immutable `CompiledScript`.
 * Matches iOS `EffectRecipeV5.swift` semantics (`frame = f(script, t)`).
 */
import { derive, EffectStreams, SplitMix } from '@halo-fx/core';
import { PLAIN_LOOK } from '../engine/emoji.ts';
import { compileFXCue, resolveAnchor } from '../engine/fx.ts';
import { solveInteractions, type ActionInput } from '../engine/interactions.ts';
import { evaluateParticlePosition } from '../engine/particles.ts';
import {
  clamp,
  parseColor,
  parseColors,
  parseParamCurve,
  parseSpan,
  resolveTimeRef,
  sampleSpan,
} from './curves.ts';
import { expandTemplates } from './templates.ts';
import type {
  AcousticSpace,
  CharacterEase,
  CharacterKeyframe,
  CharacterLook,
  CharacterLookKey,
  CharacterTrack,
  CompiledAudioCue,
  CompiledBackdrop,
  CompiledCamera,
  CompiledHapticEvent,
  CompiledLight,
  CompiledParticle,
  CompiledPass,
  CompiledScript,
  CompiledShake,
  CompiledTextSpec,
  CompiledWash,
  ParticleKind,
  ParticleMaterial,
  ParticleMotion,
  PassKind,
  RGBA,
  TransitionStyle,
} from './types.ts';
import { validateRecipeV5 } from './validator.ts';

const DESIGN_WIDTH = 390;

export interface CompileOptions {
  seed?: bigint | number | string;
  width?: number;
  height?: number;
  /** If true, skips throwing on unsupported capabilities and records diagnostics instead. Default false (strict Principle #3). */
  allowPartial?: boolean;
}

export function normalizeSeed(seed: bigint | number | string | undefined): bigint {
  if (typeof seed === 'bigint') return BigInt.asUintN(64, seed);
  if (typeof seed === 'number' && Number.isFinite(seed)) return BigInt.asUintN(64, BigInt(Math.trunc(seed)));
  if (typeof seed === 'string') {
    const trimmed = seed.trim();
    if (/^0x[0-9a-fA-F]+$/.test(trimmed)) return BigInt.asUintN(64, BigInt(trimmed));
    if (/^[0-9]+$/.test(trimmed)) return BigInt.asUintN(64, BigInt(trimmed));
    // Hash arbitrary string seed deterministically (FNV-1a 64-bit)
    let h = 0xcbf29ce484222325n;
    for (let i = 0; i < trimmed.length; i++) {
      h ^= BigInt(trimmed.charCodeAt(i));
      h = BigInt.asUintN(64, h * 0x100000001b3n);
    }
    return h;
  }
  return 0x51a9_c0de_2026_0001n;
}

function splitShape(raw: string): { kind: ParticleKind; variant: string } {
  const dot = raw.indexOf('.');
  if (dot > 0) {
    return { kind: raw.slice(0, dot) as ParticleKind, variant: raw.slice(dot + 1) };
  }
  return { kind: raw as ParticleKind, variant: '' };
}

function defaultLayerForKind(kind: ParticleKind): 'back' | 'light' | 'front' {
  switch (kind) {
    case 'spark':
    case 'comet':
    case 'flash':
    case 'bolt':
      return 'light';
    case 'smoke':
    case 'glow':
    case 'ray':
    case 'ribbon':
    case 'beam':
    case 'arc':
      return 'back';
    default:
      return 'front';
  }
}

export function compileRecipeV5(rawInput: Record<string, unknown>, options: CompileOptions = {}): CompiledScript {
  const validation = validateRecipeV5(rawInput);
  if (!validation.ok && !options.allowPartial) {
    const errs = validation.problems.filter((p) => p.severity === 'error').map((p) => `[${p.rule}] ${p.path}: ${p.message}`);
    throw new Error(`Cannot compile recipe "${validation.recipeId ?? 'unknown'}": ${errs.join('; ')}`);
  }

  const raw = expandTemplates(rawInput);
  const seed = normalizeSeed(options.seed);
  const width = options.width ?? 420;
  const height = options.height ?? 560;
  const stageScale = Math.min(width, height) / DESIGN_WIDTH;
  const diagnostics: string[] = validation.problems.filter((p) => p.severity === 'warning').map((p) => p.message);

  const id = typeof raw.id === 'string' ? raw.id : 'untitled';
  const meta = (raw.meta ?? {}) as Record<string, unknown>;
  const name = typeof meta.name === 'string' ? meta.name : id;
  const summary = typeof meta.summary === 'string' ? meta.summary : '';

  // Timeline acts & beats
  const timeline = (raw.timeline ?? {}) as Record<string, unknown>;
  const tempoBpm = typeof timeline.tempo === 'number' ? timeline.tempo : 120;
  const acts: Record<string, { start: number; end: number }> = {};
  const beats: Record<string, number> = {};
  if (Array.isArray(timeline.acts)) {
    let cursor = 0;
    for (const a of timeline.acts as Record<string, unknown>[]) {
      if (typeof a.id === 'string') {
        const st = typeof a.start === 'number' ? a.start : cursor;
        const dur = typeof a.duration === 'number' ? a.duration : 1;
        acts[a.id] = { start: st, end: st + dur };
        cursor = st + dur;
      }
    }
  }
  if (Array.isArray(timeline.beats)) {
    for (const b of timeline.beats as Record<string, unknown>[]) {
      if (typeof b.id === 'string' && typeof b.t === 'number') {
        beats[b.id] = b.t;
      }
    }
  }

  let events: Record<string, { id: string; time: number; x: number; y: number; actors: string[] }> = {};
  const resolveT = (ref: unknown) => resolveTimeRef(ref, events, beats, acts, tempoBpm);

  // Stage
  const stage = (raw.stage ?? {}) as Record<string, unknown>;
  const spaceRaw = typeof stage.space === 'string' ? stage.space : 'outdoor';
  const space: AcousticSpace =
    spaceRaw === 'intimate' || spaceRaw === 'studio' || spaceRaw === 'outdoor' || spaceRaw === 'cathedral'
      ? spaceRaw
      : 'outdoor';

  let backdrop: CompiledBackdrop | null = null;
  const rawBackdrop = stage.backdrop ?? ((raw.visual as Record<string, unknown> | undefined)?.washes as Record<string, unknown> | undefined)?.backdrop;
  if (rawBackdrop && typeof rawBackdrop === 'object') {
    const bd = rawBackdrop as Record<string, unknown>;
    backdrop = {
      color: parseColor(bd.color, { r: 0.04, g: 0.05, b: 0.1, a: 1 }),
      opacity: typeof bd.opacity === 'number' ? clamp(bd.opacity, 0, 1) : typeof bd.strength === 'number' ? clamp(bd.strength, 0, 1) : 0.45,
      fadeIn: typeof bd.fadeIn === 'number' ? bd.fadeIn : 0.25,
      fadeOut: typeof bd.fadeOut === 'number' ? bd.fadeOut : 0.4,
      start: resolveT(bd.start ?? 0),
      end: typeof bd.end === 'number' ? bd.end : typeof bd.life === 'number' ? resolveT(bd.start ?? 0) + bd.life : 10,
    };
  }

  let camera: CompiledCamera | null = null;
  if (stage.camera && typeof stage.camera === 'object') {
    const cam = stage.camera as Record<string, unknown>;
    camera = {
      zoom: parseParamCurve(cam.zoom, 1, resolveT),
      panX: parseParamCurve(cam.panX, 0, resolveT),
      panY: parseParamCurve(cam.panY, 0, resolveT),
      roll: parseParamCurve(cam.roll, 0, resolveT),
      chromaticAberration: parseParamCurve(cam.chromaticAberration, 0, resolveT),
      depth: parseParamCurve(cam.depth, 0, resolveT),
    };
  }

  // Characters
  const characters: CharacterTrack[] = [];
  if (Array.isArray(raw.characters)) {
    for (const rawCh of raw.characters as Record<string, unknown>[]) {
      const chId = String(rawCh.id ?? 'char');
      const emoji = String(rawCh.emoji ?? '✨');
      const at = Array.isArray(rawCh.at) && rawCh.at.length === 2 ? (rawCh.at as [number, number]) : [0.5, 0.5];
      const baseScale = typeof rawCh.scale === 'number' ? rawCh.scale : 1;
      const baseRot = typeof rawCh.rotation === 'number' ? rawCh.rotation : 0;
      const baseOpacity = typeof rawCh.opacity === 'number' ? rawCh.opacity : 1;
      const start = resolveT(rawCh.start ?? 0);
      const duration = typeof rawCh.duration === 'number' ? rawCh.duration : 3.0;
      const flipX = rawCh.facing === 'left';
      const anchor = Array.isArray(rawCh.anchor) && rawCh.anchor.length === 2 ? (rawCh.anchor as [number, number]) : [0.5, 0.5];
      const enter = (rawCh.enter ?? {}) as Record<string, unknown>;
      const exit = (rawCh.exit ?? {}) as Record<string, unknown>;

      const keyframes: CharacterKeyframe[] = [
        {
          time: start,
          x: at[0],
          y: at[1],
          scaleX: baseScale,
          scaleY: baseScale,
          rotation: baseRot,
          opacity: baseOpacity,
          flipX,
          emoji,
          ease: 'linear',
        },
      ];

      const looks: CharacterLookKey[] = [];
      const wobbles: { time: number; amount: number }[] = [];
      const glyphBlends: { start: number; end: number; from: string; to: string }[] = [];
      let curLook: CharacterLook = { ...PLAIN_LOOK };
      let curKf = keyframes[0]!;

      if (Array.isArray(rawCh.keyframes)) {
        for (const rawKf of rawCh.keyframes as Record<string, unknown>[]) {
          const t = resolveT(rawKf.t ?? 0);
          const ease = (typeof rawKf.ease === 'string' ? rawKf.ease : 'easeInOut') as CharacterEase;
          const nextAt = Array.isArray(rawKf.at) && rawKf.at.length === 2 ? (rawKf.at as [number, number]) : [curKf.x, curKf.y];
          const uniformScale = typeof rawKf.scale === 'number' ? rawKf.scale : null;
          const nextSX = typeof rawKf.scaleX === 'number' ? rawKf.scaleX : uniformScale ?? curKf.scaleX;
          const nextSY = typeof rawKf.scaleY === 'number' ? rawKf.scaleY : uniformScale ?? curKf.scaleY;
          const nextRot = typeof rawKf.rotation === 'number' ? rawKf.rotation : curKf.rotation;
          const nextOp = typeof rawKf.opacity === 'number' ? rawKf.opacity : curKf.opacity;
          const nextFlip = typeof rawKf.flipX === 'boolean' ? rawKf.flipX : curKf.flipX;
          const nextEmoji = typeof rawKf.emoji === 'string' ? rawKf.emoji : curKf.emoji;

          if (typeof rawKf.emoji === 'string' && rawKf.emoji !== curKf.emoji && rawKf.swap === 'blend') {
            glyphBlends.push({ start: t, end: t + 0.22, from: curKf.emoji, to: rawKf.emoji });
          }

          const hasTransform =
            rawKf.at !== undefined ||
            rawKf.scale !== undefined ||
            rawKf.scaleX !== undefined ||
            rawKf.scaleY !== undefined ||
            rawKf.rotation !== undefined ||
            rawKf.opacity !== undefined ||
            rawKf.flipX !== undefined ||
            rawKf.emoji !== undefined;

          if (hasTransform) {
            const kf: CharacterKeyframe = {
              time: t,
              x: nextAt[0],
              y: nextAt[1],
              scaleX: nextSX,
              scaleY: nextSY,
              rotation: nextRot,
              opacity: nextOp,
              flipX: nextFlip,
              emoji: nextEmoji,
              ease,
            };
            keyframes.push(kf);
            curKf = kf;
          }

          if (typeof rawKf.wobble === 'number' && rawKf.wobble > 0) {
            wobbles.push({ time: t, amount: clamp(rawKf.wobble, 0, 1.5) });
          }

          const setsLook =
            rawKf.skewX !== undefined ||
            rawKf.skewY !== undefined ||
            rawKf.tint !== undefined ||
            rawKf.tintAmount !== undefined ||
            rawKf.glow !== undefined ||
            rawKf.glowColor !== undefined ||
            rawKf.blur !== undefined ||
            rawKf.wave !== undefined ||
            rawKf.melt !== undefined;

          if (setsLook) {
            curLook = {
              skewX: typeof rawKf.skewX === 'number' ? rawKf.skewX : curLook.skewX,
              skewY: typeof rawKf.skewY === 'number' ? rawKf.skewY : curLook.skewY,
              tint: rawKf.tint !== undefined ? parseColor(rawKf.tint, curLook.tint) : curLook.tint,
              tintAmount: typeof rawKf.tintAmount === 'number' ? clamp(rawKf.tintAmount, 0, 1) : curLook.tintAmount,
              glow: typeof rawKf.glow === 'number' ? clamp(rawKf.glow, 0, 1.5) : curLook.glow,
              glowColor: rawKf.glowColor !== undefined ? parseColor(rawKf.glowColor, curLook.glowColor) : curLook.glowColor,
              blur: typeof rawKf.blur === 'number' ? clamp(rawKf.blur, 0, 1) : curLook.blur,
              wave: typeof rawKf.wave === 'number' ? clamp(rawKf.wave, 0, 1) : curLook.wave,
              melt: typeof rawKf.melt === 'number' ? clamp(rawKf.melt, 0, 1) : curLook.melt,
            };
            looks.push({ time: t, look: { ...curLook }, ease });
          }

          if (typeof rawKf.emits === 'string') {
            events[rawKf.emits] = { id: rawKf.emits, time: t, x: curKf.x, y: curKf.y, actors: [chId] };
          }
        }
      }

      keyframes.sort((a, b) => a.time - b.time);
      looks.sort((a, b) => a.time - b.time);

      const rawGhost = rawCh.ghost as Record<string, unknown> | undefined;
      const rawShadow = rawCh.shadow as Record<string, unknown> | undefined;

      characters.push({
        id: chId,
        role: typeof rawCh.role === 'string' ? rawCh.role : undefined,
        zIndex: typeof rawCh.zIndex === 'number' ? rawCh.zIndex : 0,
        anchorX: anchor[0],
        anchorY: anchor[1],
        start,
        end: start + duration,
        enterStyle: (typeof enter.style === 'string' ? enter.style : 'pop') as TransitionStyle,
        enterDuration: typeof enter.duration === 'number' ? enter.duration : 0.25,
        exitStyle: (typeof exit.style === 'string' ? exit.style : 'fade') as TransitionStyle,
        exitDuration: typeof exit.duration === 'number' ? exit.duration : 0.3,
        keyframes,
        expressions: [],
        looks,
        wobbles,
        glyphBlends,
        smoothPath: rawCh.path === 'smooth',
        ghost: rawGhost
          ? {
              count: clamp(Math.trunc(typeof rawGhost.count === 'number' ? rawGhost.count : 3), 1, 8),
              spacing: clamp(typeof rawGhost.spacing === 'number' ? rawGhost.spacing : 0.04, 0.01, 0.25),
              opacity: clamp(typeof rawGhost.opacity === 'number' ? rawGhost.opacity : 0.35, 0, 1),
              tint: rawGhost.tint !== undefined ? parseColor(rawGhost.tint) : null,
            }
          : null,
        shadow: rawShadow
          ? {
              ground: typeof rawShadow.ground === 'number' ? rawShadow.ground : null,
              opacity: clamp(typeof rawShadow.opacity === 'number' ? rawShadow.opacity : 0.35, 0, 1),
            }
          : null,
        planeDepth: typeof rawCh.depth === 'number' ? clamp(rawCh.depth, 0, 1) : null,
      });
    }
  }

  // Sort characters by zIndex
  characters.sort((a, b) => a.zIndex - b.zIndex);

  // Solve interactions (before expressions/FX so events are populated)
  if (Array.isArray(raw.actions) && raw.actions.length > 0) {
    const actionInputs: ActionInput[] = (raw.actions as Record<string, unknown>[]).map((a) => ({
      id: typeof a.id === 'string' ? a.id : undefined,
      kind: String(a.action ?? a.kind ?? ''),
      actor: typeof a.actor === 'string' ? a.actor : undefined,
      actors: Array.isArray(a.actors) ? (a.actors as string[]) : undefined,
      target: typeof a.target === 'string' ? a.target : undefined,
      from: typeof a.from === 'string' ? a.from : undefined,
      to: Array.isArray(a.to) && a.to.length === 2 ? (a.to as [number, number]) : undefined,
      start: resolveT(a.start ?? 0),
      duration: typeof a.duration === 'number' ? a.duration : 0.4,
      intensity: typeof a.intensity === 'number' ? a.intensity : 1,
      distance: typeof a.distance === 'number' ? a.distance : undefined,
      emits: typeof a.emits === 'string' ? a.emits : undefined,
      emitsAt: typeof a.emitsAt === 'number' ? a.emitsAt : undefined,
      ease: typeof a.ease === 'string' ? (a.ease as CharacterEase) : undefined,
    }));
    const solved = solveInteractions(characters, actionInputs);
    events = { ...events, ...solved };
  }

  // Expressions
  if (Array.isArray(raw.expressions)) {
    const exprSeedBase = derive(seed, EffectStreams.expression);
    (raw.expressions as Record<string, unknown>[]).forEach((ex, idx) => {
      const targetChar = characters.find((c) => c.id === ex.character);
      if (!targetChar) return;
      targetChar.expressions.push({
        id: typeof ex.id === 'string' ? ex.id : undefined,
        kind: String(ex.expression ?? ''),
        start: resolveT(ex.start ?? 0),
        duration: Math.max(typeof ex.duration === 'number' ? ex.duration : 0.6, 0.01),
        intensity: clamp(typeof ex.intensity === 'number' ? ex.intensity : 1, 0, 1),
        blendIn: Math.max(typeof ex.blendIn === 'number' ? ex.blendIn : 0.12, 0),
        blendOut: Math.max(typeof ex.blendOut === 'number' ? ex.blendOut : 0.18, 0),
        glyphSwap: typeof ex.glyphSwap === 'string' ? ex.glyphSwap : undefined,
        overlayEmoji: typeof ex.overlayEmoji === 'string' ? ex.overlayEmoji : undefined,
        seed: derive(exprSeedBase, BigInt(idx + 1)),
      });
    });
  }

  const back: CompiledParticle[] = [];
  const light: CompiledParticle[] = [];
  const front: CompiledParticle[] = [];
  const flashes: CompiledWash[] = [];
  const vignettes: CompiledWash[] = [];
  const shakes: CompiledShake[] = [];
  const lights: CompiledLight[] = [];
  const passes: CompiledPass[] = [];

  // Reusable FX cues
  if (Array.isArray(raw.fx)) {
    const fxSeedBase = derive(seed, EffectStreams.fx);
    (raw.fx as Record<string, unknown>[]).forEach((f, idx) => {
      compileFXCue(
        {
          fx: String(f.fx ?? ''),
          at: f.at,
          target: f.target,
          start: resolveT(f.start ?? 0),
          duration: Math.max(typeof f.duration === 'number' ? f.duration : 0.6, 0.05),
          intensity: clamp(typeof f.intensity === 'number' ? f.intensity : 1, 0.05, 1),
          scale: clamp(typeof f.scale === 'number' ? f.scale : 1, 0.1, 4),
          direction: typeof f.direction === 'number' ? f.direction : undefined,
          colors: parseColors(f.colors, []),
          layer: (typeof f.layer === 'string' ? f.layer : 'auto') as 'back' | 'light' | 'front' | 'auto',
          params: (f.params && typeof f.params === 'object' ? (f.params as Record<string, unknown>) : {}),
          seed: derive(fxSeedBase, BigInt(idx + 1)),
        },
        { width, height, scale: stageScale, back, light, front, flashes, shakes },
        characters,
        events,
      );
    });
  }

  // Visual section
  const visual = (raw.visual ?? {}) as Record<string, unknown>;
  const layerRng = new SplitMix(derive(seed, 0x51a9_1a7en));
  const visualGlyphs = Array.isArray(visual.glyphs) ? (visual.glyphs as string[]) : [];

  // Force fields map (for pre-baking into ParticleTrack)
  const forceFields = new Map<string, Record<string, unknown>>();
  if (Array.isArray(visual.forceFields)) {
    for (const ff of visual.forceFields as Record<string, unknown>[]) {
      if (typeof ff.id === 'string') forceFields.set(ff.id, ff);
    }
  }

  // Visual layers
  if (Array.isArray(visual.layers)) {
    for (const rawLayer of visual.layers as Record<string, unknown>[]) {
      const { kind, variant } = splitShape(String(rawLayer.shape ?? 'spark'));
      const layerName =
        rawLayer.layer === 'back' || rawLayer.layer === 'light' || rawLayer.layer === 'front'
          ? rawLayer.layer
          : defaultLayerForKind(kind);
      const targetArr = layerName === 'back' ? back : layerName === 'light' ? light : front;

      const count = Math.max(0, Math.min(400, Math.trunc(typeof rawLayer.count === 'number' ? rawLayer.count : 12)));
      const colors = parseColors(rawLayer.colors, [{ r: 1, g: 1, b: 1, a: 1 }]);
      const emitter = (rawLayer.emitter ?? {}) as Record<string, unknown>;
      const timing = (rawLayer.timing ?? {}) as Record<string, unknown>;
      const velocity = (rawLayer.velocity ?? {}) as Record<string, unknown>;
      const forces = (rawLayer.forces ?? {}) as Record<string, unknown>;
      const modifiers = (rawLayer.modifiers ?? {}) as Record<string, unknown>;
      const motionRaw = rawLayer.motion as Record<string, unknown> | undefined;
      const curvesRaw = rawLayer.curves as Record<string, unknown> | undefined;

      const baseStart = timing.start !== undefined ? resolveT(timing.start) : 0;
      const delaySpan = parseSpan(timing.delay, [0, 0]);
      const lifeSpan = parseSpan(timing.life, [0.8, 1.2]);
      const sizeSpan = parseSpan(rawLayer.size, [6, 10]);

      const gravity = (typeof forces.gravity === 'number' ? forces.gravity : 0) * stageScale;
      const drag = typeof forces.drag === 'number' ? forces.drag : 0;

      const trailSpan = parseSpan(modifiers.trail, [0, 0]);
      const spinSpan = parseSpan(modifiers.spin, [0, 0]);
      const flipSpan = parseSpan(modifiers.flip, [0, 0]);
      const swaySpan = parseSpan(modifiers.sway, [0, 0]);
      const swayRateSpan = parseSpan(modifiers.swayRate, [2.2, 3.4]);
      const bobSpan = parseSpan(modifiers.bob, [0, 0]);
      const phaseSpan = modifiers.phase !== undefined ? parseSpan(modifiers.phase, [0, Math.PI * 2]) : null;
      const depthSpan = modifiers.depth !== undefined ? parseSpan(modifiers.depth, [0, 1]) : null;
      const twinkle = Boolean(modifiers.twinkle);
      const orientToPath = Boolean(modifiers.orient);
      const beatsList = Array.isArray(modifiers.beats) ? (modifiers.beats as number[]) : [];
      const material = typeof rawLayer.material === 'string' ? (rawLayer.material as ParticleMaterial) : null;
      const stretch = typeof rawLayer.stretch === 'number' ? clamp(rawLayer.stretch, 0, 8) : 0;
      const layerGlyphs = Array.isArray(rawLayer.glyphs) && rawLayer.glyphs.length > 0 ? (rawLayer.glyphs as string[]) : visualGlyphs;

      const sizeCurve = Array.isArray(curvesRaw?.sizeOverLife)
        ? (curvesRaw!.sizeOverLife as [number, number][]).map(([t, value]) => ({ t, value })).sort((a, b) => a.t - b.t)
        : [];
      const opacityCurve = Array.isArray(curvesRaw?.opacityOverLife)
        ? (curvesRaw!.opacityOverLife as [number, number][]).map(([t, value]) => ({ t, value })).sort((a, b) => a.t - b.t)
        : [];
      const colorCurve = Array.isArray(curvesRaw?.colorOverLife)
        ? (curvesRaw!.colorOverLife as [number, unknown][]).map(([t, c]) => ({ t, color: parseColor(c) })).sort((a, b) => a.t - b.t)
        : [];

      const ff = typeof rawLayer.forceField === 'string' ? forceFields.get(rawLayer.forceField) : undefined;

      for (let i = 0; i < count; i++) {
        const delay = baseStart + sampleSpan(delaySpan, layerRng.unit());
        const life = Math.max(0.05, sampleSpan(lifeSpan, layerRng.unit()));
        const size = sampleSpan(sizeSpan, layerRng.unit()) * stageScale;
        const color = layerRng.pick(colors);

        // Emitter origin
        let ox = 0.5 * width;
        let oy = 0.5 * height;
        const eType = typeof emitter.type === 'string' ? emitter.type : 'point';
        if (eType === 'point') {
          const pt = resolveAnchor(emitter.at ?? [0.5, 0.5], delay, characters, events, width, height);
          const offX = emitter.offsetX !== undefined ? sampleSpan(parseSpan(emitter.offsetX, [0, 0]), layerRng.unit()) * stageScale : 0;
          const offY = emitter.offsetY !== undefined ? sampleSpan(parseSpan(emitter.offsetY, [0, 0]), layerRng.unit()) * stageScale : 0;
          ox = pt.x + offX;
          oy = pt.y + offY;
        } else if (eType === 'area') {
          const xSpan = parseSpan(emitter.x, [0, 1]);
          const ySpan = parseSpan(emitter.y, [0, 1]);
          ox = sampleSpan(xSpan, layerRng.unit()) * width;
          oy = sampleSpan(ySpan, layerRng.unit()) * height;
        } else if (eType === 'ring') {
          const pt = resolveAnchor(emitter.at ?? [0.5, 0.5], delay, characters, events, width, height);
          const rSpan = parseSpan(emitter.radius, [40, 80]);
          const r = sampleSpan(rSpan, layerRng.unit()) * stageScale;
          const a = layerRng.range(0, Math.PI * 2);
          ox = pt.x + Math.cos(a) * r;
          oy = pt.y + Math.sin(a) * r;
        } else if (eType === 'line') {
          const from = resolveAnchor(emitter.from ?? [0.2, 0.5], delay, characters, events, width, height);
          const to = resolveAnchor(emitter.to ?? [0.8, 0.5], delay, characters, events, width, height);
          const u = layerRng.unit();
          ox = from.x + (to.x - from.x) * u;
          oy = from.y + (to.y - from.y) * u;
        }

        // Velocity
        let vx = 0;
        let vy = 0;
        if (velocity.x !== undefined || velocity.y !== undefined) {
          vx = sampleSpan(parseSpan(velocity.x, [0, 0]), layerRng.unit()) * stageScale;
          vy = sampleSpan(parseSpan(velocity.y, [0, 0]), layerRng.unit()) * stageScale;
        } else {
          const spd = sampleSpan(parseSpan(velocity.speed, [0, 0]), layerRng.unit()) * stageScale;
          const ang = sampleSpan(parseSpan(velocity.angle, [0, Math.PI * 2]), layerRng.unit());
          vx = Math.cos(ang) * spd;
          vy = Math.sin(ang) * spd;
        }

        // Motion
        let motion: ParticleMotion = { type: 'ballistic' };
        if (motionRaw && typeof motionRaw.type === 'string') {
          switch (motionRaw.type) {
            case 'wave':
              motion = {
                type: 'wave',
                amplitude: sampleSpan(parseSpan(motionRaw.amplitude, [12, 20]), layerRng.unit()) * stageScale,
                frequency: sampleSpan(parseSpan(motionRaw.frequency, [2, 4]), layerRng.unit()),
              };
              break;
            case 'orbit':
            case 'orbital': {
              const c = resolveAnchor(motionRaw.center ?? [0.5, 0.5], delay, characters, events, width, height);
              motion = {
                type: 'orbital',
                centerX: c.x,
                centerY: c.y,
                startRadius: sampleSpan(parseSpan(motionRaw.radius ?? motionRaw.startRadius, [50, 120]), layerRng.unit()) * stageScale,
                radialVelocity: sampleSpan(parseSpan(motionRaw.radialVelocity, [0, 0]), layerRng.unit()) * stageScale,
                angularVelocity: sampleSpan(parseSpan(motionRaw.angularVelocity ?? motionRaw.speed, [2.5, 4.5]), layerRng.unit()),
              };
              break;
            }
            case 'homing': {
              const tgt = resolveAnchor(motionRaw.target ?? [0.5, 0.5], delay + life, characters, events, width, height);
              motion = {
                type: 'homing',
                targetX: tgt.x,
                targetY: tgt.y,
                arcHeight: sampleSpan(parseSpan(motionRaw.arcHeight, [20, 60]), layerRng.unit()) * stageScale,
              };
              break;
            }
            case 'bounce':
              motion = {
                type: 'bounce',
                floorY: (typeof motionRaw.floorY === 'number' ? motionRaw.floorY : 0.85) * height,
                restitution: sampleSpan(parseSpan(motionRaw.restitution, [0.55, 0.75]), layerRng.unit()),
              };
              break;
            case 'spring': {
              const tgt = resolveAnchor(motionRaw.target ?? [0.5, 0.5], delay, characters, events, width, height);
              motion = {
                type: 'spring',
                targetX: tgt.x,
                targetY: tgt.y,
                stiffness: sampleSpan(parseSpan(motionRaw.stiffness, [8, 14]), layerRng.unit()),
                damping: sampleSpan(parseSpan(motionRaw.damping, [2, 4]), layerRng.unit()),
              };
              break;
            }
            case 'figureEight': {
              const c = resolveAnchor(motionRaw.center ?? [0.5, 0.5], delay, characters, events, width, height);
              motion = {
                type: 'figureEight',
                centerX: c.x,
                centerY: c.y,
                radiusX: sampleSpan(parseSpan(motionRaw.radiusX, [60, 100]), layerRng.unit()) * stageScale,
                radiusY: sampleSpan(parseSpan(motionRaw.radiusY, [40, 70]), layerRng.unit()) * stageScale,
                rate: sampleSpan(parseSpan(motionRaw.rate, [2, 3.5]), layerRng.unit()),
              };
              break;
            }
            case 'bezier': {
              const c1 = resolveAnchor(motionRaw.control1 ?? [0.3, 0.3], delay, characters, events, width, height);
              const c2 = resolveAnchor(motionRaw.control2 ?? [0.7, 0.3], delay, characters, events, width, height);
              const tgt = resolveAnchor(motionRaw.target ?? [0.5, 0.5], delay, characters, events, width, height);
              motion = { type: 'bezier', c1x: c1.x, c1y: c1.y, c2x: c2.x, c2y: c2.y, tx: tgt.x, ty: tgt.y };
              break;
            }
            case 'glide':
              motion = {
                type: 'glide',
                amplitude: sampleSpan(parseSpan(motionRaw.amplitude, [16, 28]), layerRng.unit()) * stageScale,
                rate: sampleSpan(parseSpan(motionRaw.rate, [2.0, 3.5]), layerRng.unit()),
                lift: sampleSpan(parseSpan(motionRaw.lift, [10, 20]), layerRng.unit()) * stageScale,
              };
              break;
            case 'gust':
              motion = {
                type: 'gust',
                strength: sampleSpan(parseSpan(motionRaw.strength, [60, 120]), layerRng.unit()) * stageScale,
                rate: sampleSpan(parseSpan(motionRaw.rate, [1.5, 3.0]), layerRng.unit()),
                lag: typeof motionRaw.lag === 'number' ? motionRaw.lag : 0.01,
              };
              break;
          }
        }

        // Pre-bake forceField into a deterministic 60 Hz ParticleTrack
        if (ff) {
          const dt = 1 / 60;
          const steps = Math.max(2, Math.ceil(life / dt) + 1);
          const pts = new Float32Array(steps * 2);
          let px = ox;
          let py = oy;
          let pvx = vx;
          let pvy = vy;
          const center = resolveAnchor(ff.at ?? [0.5, 0.5], delay, characters, events, width, height);
          const strength = (typeof ff.strength === 'number' ? ff.strength : 180) * stageScale;
          const ffKind = typeof ff.kind === 'string' ? ff.kind : 'vortex';
          for (let s = 0; s < steps; s++) {
            pts[s * 2] = px;
            pts[s * 2 + 1] = py;
            const dx = center.x - px;
            const dy = center.y - py;
            const dist = Math.max(12, Math.hypot(dx, dy));
            if (ffKind === 'vortex') {
              pvx += ((-dy / dist) * strength + (dx / dist) * strength * 0.25) * dt;
              pvy += ((dx / dist) * strength + (dy / dist) * strength * 0.25) * dt;
            } else if (ffKind === 'attractor') {
              pvx += (dx / dist) * strength * dt;
              pvy += (dy / dist) * strength * dt;
            } else if (ffKind === 'repeller') {
              pvx -= (dx / dist) * strength * dt;
              pvy -= (dy / dist) * strength * dt;
            }
            pvy += gravity * dt;
            if (drag > 0) {
              const damp = Math.exp(-drag * dt);
              pvx *= damp;
              pvy *= damp;
            }
            px += pvx * dt;
            py += pvy * dt;
          }
          motion = { type: 'track', dt, points: pts };
        }

        // Bolt or stroke default points
        const points: { x: number; y: number }[] = [];
        if (kind === 'bolt') {
          const from = resolveAnchor(emitter.from ?? emitter.at ?? [0.5, 0.1], delay, characters, events, width, height);
          const to = resolveAnchor(emitter.to ?? [0.5, 0.65], delay, characters, events, width, height);
          const segs = 10;
          for (let s = 0; s <= segs; s++) {
            const u = s / segs;
            const jitter = s === 0 || s === segs ? 0 : layerRng.range(-24, 24) * stageScale;
            points.push({ x: from.x + (to.x - from.x) * u + jitter, y: from.y + (to.y - from.y) * u + jitter * 0.3 });
          }
        }

        const particle: CompiledParticle = {
          kind,
          variant,
          color,
          originX: ox,
          originY: oy,
          vx,
          vy,
          gravity,
          drag,
          delay,
          life,
          size,
          trail: sampleSpan(trailSpan, layerRng.unit()),
          twinkle,
          spin: sampleSpan(spinSpan, layerRng.unit()),
          flip: sampleSpan(flipSpan, layerRng.unit()),
          sway: sampleSpan(swaySpan, layerRng.unit()) * stageScale,
          swayRate: sampleSpan(swayRateSpan, layerRng.unit()),
          phase: phaseSpan ? sampleSpan(phaseSpan, layerRng.unit()) : layerRng.range(0, Math.PI * 2),
          bob: sampleSpan(bobSpan, layerRng.unit()) * stageScale,
          beats: beatsList,
          glyph: layerGlyphs.length > 0 ? layerRng.pick(layerGlyphs) : '✨',
          points,
          orientToPath,
          motion,
          material,
          stretch,
          sizeCurve,
          opacityCurve,
          colorCurve,
          depth: depthSpan ? sampleSpan(depthSpan, layerRng.unit()) : null,
        };
        targetArr.push(particle);

        // Sub-emitters (birth / death)
        if (Array.isArray(rawLayer.subEmitters)) {
          for (const sub of rawLayer.subEmitters as Record<string, unknown>[]) {
            const trig = sub.trigger === 'birth' ? 0 : life;
            const subOrigin = evaluateParticlePosition(particle, trig);
            const subCount = Math.min(24, Math.trunc(typeof sub.count === 'number' ? sub.count : 6));
            const subShape = splitShape(String(sub.shape ?? 'spark'));
            const subColors = parseColors(sub.colors, colors);
            const subLife = parseSpan(sub.life, [0.3, 0.6]);
            const subSize = parseSpan(sub.size, [2, 4]);
            const subSpeed = parseSpan(sub.speed, [60, 180]);
            const subTarget = defaultLayerForKind(subShape.kind) === 'light' ? light : front;
            for (let k = 0; k < subCount; k++) {
              const a = layerRng.range(0, Math.PI * 2);
              const spd = sampleSpan(subSpeed, layerRng.unit()) * stageScale;
              subTarget.push({
                kind: subShape.kind,
                variant: subShape.variant,
                color: layerRng.pick(subColors),
                originX: subOrigin.x,
                originY: subOrigin.y,
                vx: Math.cos(a) * spd,
                vy: Math.sin(a) * spd,
                gravity: 260 * stageScale,
                drag: 1.5,
                delay: delay + trig,
                life: sampleSpan(subLife, layerRng.unit()),
                size: sampleSpan(subSize, layerRng.unit()) * stageScale,
                trail: subShape.kind === 'spark' ? 0.14 : 0,
                twinkle: subShape.kind === 'star',
                spin: 0,
                flip: 0,
                sway: 0,
                swayRate: 0,
                phase: layerRng.range(0, Math.PI * 2),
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
              });
            }
          }
        }
      }
    }
  }

  // Visual lights
  if (Array.isArray(visual.lights)) {
    (visual.lights as Record<string, unknown>[]).forEach((l, idx) => {
      const start = resolveT(l.start ?? 0);
      const end = l.end !== undefined ? resolveT(l.end) : start + 3.0;
      const pos = resolveAnchor(l.at ?? [0.5, 0.5], start, characters, events, width, height);
      lights.push({
        id: typeof l.id === 'string' ? l.id : `light_${idx}`,
        x: pos.x,
        y: pos.y,
        color: parseColor(l.color, { r: 1, g: 0.9, b: 0.7, a: 1 }),
        intensity: parseParamCurve(l.intensity, 1, resolveT),
        radius: parseParamCurve(l.radius, 220, resolveT),
        start,
        end,
        falloff: typeof l.falloff === 'number' ? l.falloff : 1.4,
        rim: typeof l.rim === 'number' ? l.rim : 0.6,
      });
    });
  }

  // Visual shader passes
  if (Array.isArray(visual.passes)) {
    (visual.passes as Record<string, unknown>[]).forEach((p, idx) => {
      const kind = String(p.kind ?? 'bloom') as PassKind;
      const start = resolveT(p.start ?? 0);
      const end = p.end !== undefined ? resolveT(p.end) : start + 3.5;
      const pos = resolveAnchor(p.at ?? [0.5, 0.5], start, characters, events, width, height);
      const cols = parseColors(p.colors ?? (p.color ? [p.color] : []), [
        { r: 1, g: 1, b: 1, a: 1 },
        { r: 0.1, g: 0.15, b: 0.35, a: 1 },
      ]);
      passes.push({
        kind,
        target: p.target === 'timeline' ? 'timeline' : 'effect',
        x: pos.x,
        y: pos.y,
        radius: parseParamCurve(p.radius, 180, resolveT),
        strength: parseParamCurve(p.strength, 0.5, resolveT),
        width: (typeof p.width === 'number' ? p.width : 30) * stageScale,
        start,
        end,
        colorA: cols[0]!,
        colorB: cols[1] ?? cols[0]!,
        seed: Number(derive(seed, BigInt(0x70a5 + idx)) & 0xffffn),
      });
    });
  }

  // Washes (flashes, vignettes, shakes)
  const washes = (visual.washes ?? {}) as Record<string, unknown>;
  if (Array.isArray(washes.flashes)) {
    for (const f of washes.flashes as Record<string, unknown>[]) {
      flashes.push({
        time: resolveT(f.t ?? 0),
        color: parseColor(f.color, { r: 1, g: 1, b: 1, a: 1 }),
        strength: typeof f.strength === 'number' ? f.strength : 0.25,
        life: typeof f.life === 'number' ? f.life : 0.15,
      });
    }
  }
  if (Array.isArray(washes.vignettes)) {
    for (const v of washes.vignettes as Record<string, unknown>[]) {
      vignettes.push({
        time: resolveT(v.t ?? 0),
        color: parseColor(v.color, { r: 0, g: 0, b: 0, a: 1 }),
        strength: typeof v.strength === 'number' ? v.strength : 0.4,
        life: typeof v.life === 'number' ? v.life : 1.0,
      });
    }
  }
  if (Array.isArray(washes.shakes)) {
    const shakeRng = new SplitMix(derive(seed, 0x54a4en));
    for (const s of washes.shakes as Record<string, unknown>[]) {
      shakes.push({
        time: resolveT(s.t ?? 0),
        amplitude: (typeof s.amplitude === 'number' ? s.amplitude : 6) * stageScale,
        life: typeof s.life === 'number' ? s.life : 0.3,
        frequency: typeof s.frequency === 'number' ? s.frequency : 24,
        phase: shakeRng.range(0, Math.PI * 2),
      });
    }
  }

  // Visual text formation metadata
  let text: CompiledTextSpec | null = null;
  if (visual.text && typeof visual.text === 'object') {
    const t = visual.text as Record<string, unknown>;
    const pos = t.position === 'center' || t.position === 'bottom' ? t.position : 'top';
    const defaultY = pos === 'top' ? 0.24 : pos === 'center' ? 0.43 : 0.7;
    text = {
      position: pos,
      anchorY: typeof t.anchorY === 'number' ? t.anchorY : defaultY,
      delay: typeof t.delay === 'number' ? t.delay : 0.5,
      shape: typeof t.shape === 'string' ? t.shape : 'spark',
      spawn: typeof t.spawn === 'string' ? t.spawn : 'burst',
      hold: typeof t.hold === 'string' ? t.hold : 'gentleBob',
      disperse: typeof t.disperse === 'string' ? t.disperse : 'crackle',
      colors: parseColors(t.colors, [{ r: 1, g: 0.92, b: 0.65, a: 1 }]),
      additive: Boolean(t.additive),
      minBackdrop: typeof t.minBackdrop === 'number' ? t.minBackdrop : 0.18,
    };
  }

  // Audio tracks & cues (exact 4-draw deterministic variation per track event)
  const audioCues: CompiledAudioCue[] = [];
  const audioObj = (raw.audio ?? {}) as Record<string, unknown>;
  const masterAudioGain = typeof audioObj.gain === 'number' ? clamp(audioObj.gain, 0, 2) : 1;
  const audioRng = new SplitMix(derive(seed, EffectStreams.audio));

  const pushAudioEvent = (ev: Record<string, unknown>, varies: boolean) => {
    const baseTime = resolveT(ev.t ?? 0);
    const baseGain = (typeof ev.gain === 'number' ? ev.gain : typeof ev.intensity === 'number' ? ev.intensity : 0.8) * masterAudioGain;
    const pitchSpan = parseSpan(ev.pitch, [1, 1]);
    const gainJitter = typeof ev.gainJitter === 'number' ? clamp(ev.gainJitter, 0, 0.25) : 0;
    const timingJitter = typeof ev.timingJitter === 'number' ? clamp(ev.timingJitter, 0, 0.03) : 0;

    let sound = typeof ev.sound === 'string' ? ev.sound : 'pop';
    let time = baseTime;
    let intensity = baseGain;
    let pitch = pitchSpan[0];

    if (varies) {
      const pick = audioRng.unit();
      const pitchDraw = audioRng.unit();
      const gainDraw = audioRng.unit() * 2 - 1;
      const timeDraw = audioRng.unit() * 2 - 1;
      if (Array.isArray(ev.variants) && ev.variants.length > 0) {
        const variants = ev.variants as { sound?: string; weight?: number }[];
        const total = variants.reduce((acc, v) => acc + Math.max(v.weight ?? 1, 0), 0);
        let target = pick * total;
        sound = variants[variants.length - 1]!.sound ?? sound;
        for (const v of variants) {
          target -= Math.max(v.weight ?? 1, 0);
          if (target < 0) {
            sound = v.sound ?? sound;
            break;
          }
        }
      }
      intensity = baseGain * (1 + gainDraw * gainJitter);
      time = Math.max(0, baseTime + timeDraw * timingJitter);
      pitch = pitchSpan[0] + (pitchSpan[1] - pitchSpan[0]) * pitchDraw;
    }

    const loop = ev.loop as Record<string, unknown> | undefined;
    const env = ev.envelope as Record<string, unknown> | undefined;
    const pan = typeof ev.x === 'number' ? clamp(ev.x * 2 - 1, -1, 1) : 0;
    audioCues.push({
      time,
      sound,
      intensity: clamp(intensity, 0, 2),
      pitch: clamp(pitch, 0.25, 4.0),
      pan,
      variation: audioRng.next(),
      loopUntil: loop?.until !== undefined ? resolveT(loop.until) : null,
      crossfade: typeof loop?.crossfade === 'number' ? loop.crossfade : 0.02,
      attack: typeof env?.attack === 'number' ? env.attack : 0,
      release: typeof env?.release === 'number' ? env.release : 0,
    });
  };

  if (Array.isArray(audioObj.tracks)) {
    for (const tr of audioObj.tracks as Record<string, unknown>[]) {
      if (Array.isArray(tr.events)) {
        for (const ev of tr.events as Record<string, unknown>[]) pushAudioEvent(ev, true);
      }
    }
  }
  if (Array.isArray(audioObj.cues)) {
    for (const ev of audioObj.cues as Record<string, unknown>[]) pushAudioEvent(ev, false);
  }

  // Haptics (recorded for inspection; never blocks Web playback)
  const haptics: CompiledHapticEvent[] = [];
  const hapticsObj = (raw.haptics ?? {}) as Record<string, unknown>;
  if (Array.isArray(hapticsObj.tracks)) {
    for (const tr of hapticsObj.tracks as Record<string, unknown>[]) {
      if (Array.isArray(tr.events)) {
        for (const ev of tr.events as Record<string, unknown>[]) {
          haptics.push({
            time: resolveT(ev.t ?? 0),
            kind: String(ev.kind ?? 'tap'),
            intensity: typeof ev.intensity === 'number' ? ev.intensity : 0.5,
            style: typeof ev.style === 'string' ? ev.style : undefined,
            duration: typeof ev.duration === 'number' ? ev.duration : undefined,
          });
        }
      }
    }
  }

  // Compute total duration
  let maxEnd = 1.5;
  for (const ch of characters) maxEnd = Math.max(maxEnd, ch.end);
  for (const p of back) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const p of light) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const p of front) maxEnd = Math.max(maxEnd, p.delay + p.life);
  for (const l of lights) maxEnd = Math.max(maxEnd, l.end);
  for (const ps of passes) maxEnd = Math.max(maxEnd, ps.end);
  for (const a of audioCues) maxEnd = Math.max(maxEnd, (a.loopUntil ?? a.time) + 0.35);

  const quality = (raw.quality ?? {}) as Record<string, unknown>;
  const posterTime = quality.poster !== undefined ? resolveT(quality.poster) : maxEnd * 0.4;

  return {
    id,
    name,
    summary,
    seed,
    width,
    height,
    duration: Math.min(maxEnd, 12),
    posterTime: clamp(posterTime, 0, maxEnd),
    space,
    backdrop,
    camera,
    characters,
    back,
    light,
    front,
    lights,
    passes,
    flashes,
    vignettes,
    shakes,
    text,
    audioCues,
    haptics,
    events,
    diagnostics,
  };
}
