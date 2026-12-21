/**
 * Expression Library (exact port of packages/ios/Sources/HaloFXCore/ExpressionLibrary.swift).
 * All 26 reusable emotional presets, 12 procedural motion patterns, and anchored overlay cues.
 */
import { SplitMix } from '@halo-fx/core';
import { clamp, evaluateEase } from '../recipe/curves.ts';
import type { CharacterOverlayPose, ExpressionLayer } from '../recipe/types.ts';

type MotionPattern =
  | 'bounce' | 'shake' | 'droop' | 'pop' | 'recoil' | 'tremble'
  | 'pulse' | 'tilt' | 'orbitSway' | 'swell' | 'brace' | 'hopTilt';

export interface ExpressionPreset {
  kind: string;
  motion: MotionPattern;
  frequency: number;
  ampX: number;
  ampY: number;
  rotAmp: number;
  squashAmp: number;
  defaultOverlay: string | null;
  overlayOffsetX: number;
  overlayOffsetY: number;
}

export interface ExpressionDelta {
  dx: number;
  dy: number;
  scaleXMul: number;
  scaleYMul: number;
  dRotation: number;
  glyphOverride: string | null;
  overlay: CharacterOverlayPose | null;
}

export const MIN_SCALE_FACTOR = 0.65;
export const MAX_SCALE_FACTOR = 1.45;
export const clampExpressionScale = (v: number): number => clamp(v, MIN_SCALE_FACTOR, MAX_SCALE_FACTOR);

export const EXPRESSION_PRESETS: Record<string, ExpressionPreset> = {
  'expression.happy.joy': { kind: 'expression.happy.joy', motion: 'bounce', frequency: 3.2, ampX: 0.0, ampY: 0.028, rotAmp: 0.06, squashAmp: 0.14, defaultOverlay: null, overlayOffsetX: 0.45, overlayOffsetY: -0.45 },
  'expression.happy.excited': { kind: 'expression.happy.excited', motion: 'bounce', frequency: 5.2, ampX: 0.008, ampY: 0.042, rotAmp: 0.10, squashAmp: 0.20, defaultOverlay: '✨', overlayOffsetX: 0.48, overlayOffsetY: -0.48 },
  'expression.happy.laughing': { kind: 'expression.happy.laughing', motion: 'hopTilt', frequency: 4.8, ampX: 0.010, ampY: 0.032, rotAmp: 0.16, squashAmp: 0.18, defaultOverlay: '💦', overlayOffsetX: 0.48, overlayOffsetY: -0.30 },
  'expression.angry.angry': { kind: 'expression.angry.angry', motion: 'shake', frequency: 14.0, ampX: 0.014, ampY: 0.004, rotAmp: 0.07, squashAmp: 0.10, defaultOverlay: null, overlayOffsetX: 0.42, overlayOffsetY: -0.42 },
  'expression.angry.furious': { kind: 'expression.angry.furious', motion: 'shake', frequency: 22.0, ampX: 0.022, ampY: 0.008, rotAmp: 0.11, squashAmp: 0.16, defaultOverlay: '💢', overlayOffsetX: 0.44, overlayOffsetY: -0.44 },
  'expression.angry.frustrated': { kind: 'expression.angry.frustrated', motion: 'tilt', frequency: 6.5, ampX: 0.010, ampY: 0.004, rotAmp: 0.14, squashAmp: 0.10, defaultOverlay: null, overlayOffsetX: 0.42, overlayOffsetY: -0.42 },
  'expression.sad.sad': { kind: 'expression.sad.sad', motion: 'droop', frequency: 1.2, ampX: 0.0, ampY: 0.022, rotAmp: -0.07, squashAmp: 0.08, defaultOverlay: null, overlayOffsetX: 0.40, overlayOffsetY: -0.35 },
  'expression.sad.crying': { kind: 'expression.sad.crying', motion: 'tremble', frequency: 9.0, ampX: 0.005, ampY: 0.014, rotAmp: -0.05, squashAmp: 0.09, defaultOverlay: '💧', overlayOffsetX: 0.40, overlayOffsetY: 0.10 },
  'expression.sad.disappointed': { kind: 'expression.sad.disappointed', motion: 'droop', frequency: 0.9, ampX: 0.0, ampY: 0.030, rotAmp: -0.11, squashAmp: 0.10, defaultOverlay: null, overlayOffsetX: 0.40, overlayOffsetY: -0.35 },
  'expression.surprise.surprised': { kind: 'expression.surprise.surprised', motion: 'pop', frequency: 2.5, ampX: 0.0, ampY: 0.038, rotAmp: 0.04, squashAmp: 0.22, defaultOverlay: '❗', overlayOffsetX: 0.45, overlayOffsetY: -0.50 },
  'expression.surprise.shocked': { kind: 'expression.surprise.shocked', motion: 'recoil', frequency: 16.0, ampX: 0.024, ampY: 0.020, rotAmp: -0.14, squashAmp: 0.22, defaultOverlay: '⚡', overlayOffsetX: 0.46, overlayOffsetY: -0.48 },
  'expression.surprise.amazed': { kind: 'expression.surprise.amazed', motion: 'swell', frequency: 1.8, ampX: 0.0, ampY: 0.018, rotAmp: 0.05, squashAmp: 0.16, defaultOverlay: '✨', overlayOffsetX: 0.48, overlayOffsetY: -0.46 },
  'expression.fear.scared': { kind: 'expression.fear.scared', motion: 'tremble', frequency: 20.0, ampX: 0.016, ampY: 0.008, rotAmp: 0.06, squashAmp: 0.14, defaultOverlay: null, overlayOffsetX: 0.44, overlayOffsetY: -0.40 },
  'expression.fear.nervous': { kind: 'expression.fear.nervous', motion: 'tremble', frequency: 12.0, ampX: 0.010, ampY: 0.005, rotAmp: 0.04, squashAmp: 0.08, defaultOverlay: '💦', overlayOffsetX: 0.44, overlayOffsetY: -0.38 },
  'expression.love.loving': { kind: 'expression.love.loving', motion: 'pulse', frequency: 2.4, ampX: 0.0, ampY: 0.012, rotAmp: 0.09, squashAmp: 0.15, defaultOverlay: '❤️', overlayOffsetX: 0.46, overlayOffsetY: -0.46 },
  'expression.love.shy': { kind: 'expression.love.shy', motion: 'tilt', frequency: 3.0, ampX: 0.008, ampY: 0.010, rotAmp: 0.12, squashAmp: 0.09, defaultOverlay: null, overlayOffsetX: 0.44, overlayOffsetY: -0.42 },
  'expression.love.affectionate': { kind: 'expression.love.affectionate', motion: 'pulse', frequency: 1.8, ampX: 0.010, ampY: 0.016, rotAmp: 0.08, squashAmp: 0.12, defaultOverlay: '💕', overlayOffsetX: 0.46, overlayOffsetY: -0.46 },
  'expression.confusion.confused': { kind: 'expression.confusion.confused', motion: 'tilt', frequency: 1.6, ampX: 0.004, ampY: 0.004, rotAmp: 0.20, squashAmp: 0.06, defaultOverlay: '❓', overlayOffsetX: 0.46, overlayOffsetY: -0.48 },
  'expression.confusion.dizzy': { kind: 'expression.confusion.dizzy', motion: 'orbitSway', frequency: 3.6, ampX: 0.022, ampY: 0.014, rotAmp: 0.18, squashAmp: 0.10, defaultOverlay: '💫', overlayOffsetX: 0.0, overlayOffsetY: -0.58 },
  'expression.confidence.proud': { kind: 'expression.confidence.proud', motion: 'swell', frequency: 1.5, ampX: 0.0, ampY: 0.015, rotAmp: -0.04, squashAmp: 0.14, defaultOverlay: '✨', overlayOffsetX: 0.46, overlayOffsetY: -0.46 },
  'expression.confidence.cool': { kind: 'expression.confidence.cool', motion: 'tilt', frequency: 2.0, ampX: 0.006, ampY: 0.008, rotAmp: 0.08, squashAmp: 0.07, defaultOverlay: null, overlayOffsetX: 0.44, overlayOffsetY: -0.44 },
  'expression.confidence.determined': { kind: 'expression.confidence.determined', motion: 'brace', frequency: 2.2, ampX: 0.010, ampY: 0.008, rotAmp: 0.09, squashAmp: 0.14, defaultOverlay: null, overlayOffsetX: 0.44, overlayOffsetY: -0.44 },
  'expression.pain.hurt': { kind: 'expression.pain.hurt', motion: 'recoil', frequency: 11.0, ampX: 0.026, ampY: 0.012, rotAmp: -0.22, squashAmp: 0.22, defaultOverlay: '💥', overlayOffsetX: 0.42, overlayOffsetY: -0.42 },
  'expression.pain.stunned': { kind: 'expression.pain.stunned', motion: 'orbitSway', frequency: 2.8, ampX: 0.018, ampY: 0.010, rotAmp: 0.16, squashAmp: 0.10, defaultOverlay: '💫', overlayOffsetX: 0.0, overlayOffsetY: -0.58 },
  'expression.mischief.playful': { kind: 'expression.mischief.playful', motion: 'hopTilt', frequency: 3.8, ampX: 0.012, ampY: 0.024, rotAmp: 0.14, squashAmp: 0.14, defaultOverlay: null, overlayOffsetX: 0.44, overlayOffsetY: -0.44 },
  'expression.mischief.teasing': { kind: 'expression.mischief.teasing', motion: 'hopTilt', frequency: 4.5, ampX: 0.016, ampY: 0.018, rotAmp: 0.18, squashAmp: 0.15, defaultOverlay: '✨', overlayOffsetX: 0.45, overlayOffsetY: -0.44 },
};

export function evaluateExpression(layer: ExpressionLayer, time: number): ExpressionDelta | null {
  const end = layer.start + layer.duration;
  if (time < layer.start || time > end) return null;
  const age = time - layer.start;
  const remaining = end - time;
  const inW = layer.blendIn > 0 ? Math.min(age / layer.blendIn, 1) : 1;
  const outW = layer.blendOut > 0 ? Math.min(remaining / layer.blendOut, 1) : 1;
  const envelope = evaluateEase('easeInOut', Math.min(inW, outW));
  const w = envelope * layer.intensity;
  if (w <= 1e-5) return null;

  const p = EXPRESSION_PRESETS[layer.kind];
  if (!p) return null;

  const rng = new SplitMix(layer.seed);
  const phase = (Number(rng.next() & 0xffffn) / 65535.0) * Math.PI * 2;
  const theta = age * p.frequency * Math.PI * 2 + phase;

  let dx = 0;
  let dy = 0;
  let sx = 1;
  let sy = 1;
  let rot = 0;

  switch (p.motion) {
    case 'bounce': {
      const hop = Math.abs(Math.sin(age * p.frequency * Math.PI));
      dy = -p.ampY * hop * w;
      const sq = (hop - 0.5) * 2 * p.squashAmp * w;
      sx = 1 - sq * 0.65;
      sy = 1 + sq;
      rot = Math.sin(theta * 0.5) * p.rotAmp * w;
      break;
    }
    case 'shake': {
      dx = Math.sin(theta) * p.ampX * w;
      dy = Math.cos(theta * 1.37) * p.ampY * w;
      rot = Math.sin(theta * 0.9) * p.rotAmp * w;
      const sq = Math.abs(Math.sin(theta * 0.5)) * p.squashAmp * w;
      sx = 1 + sq;
      sy = 1 - sq * 0.65;
      break;
    }
    case 'droop': {
      const sink = Math.sin(Math.min(age / Math.max(layer.duration, 0.1), 1) * Math.PI);
      dy = p.ampY * sink * w;
      rot = p.rotAmp * sink * w;
      sx = 1 + p.squashAmp * 0.5 * sink * w;
      sy = 1 - p.squashAmp * sink * w;
      break;
    }
    case 'pop': {
      const burst = Math.exp(-age * 5.0) * Math.sin(age * p.frequency * Math.PI * 2);
      dy = -p.ampY * Math.max(burst, 0) * w;
      const stretch = Math.max(burst, -0.4) * p.squashAmp * w;
      sx = 1 - stretch * 0.5;
      sy = 1 + stretch;
      rot = burst * p.rotAmp * w;
      break;
    }
    case 'recoil': {
      const decay = Math.exp(-age * 4.5);
      dx = -p.ampX * decay * w + Math.sin(theta) * p.ampX * 0.25 * decay * w;
      dy = -p.ampY * decay * 0.5 * w;
      rot = p.rotAmp * decay * w;
      sx = 1 + p.squashAmp * 0.6 * decay * w;
      sy = 1 - p.squashAmp * 0.5 * decay * w;
      break;
    }
    case 'tremble': {
      dx = Math.sin(theta) * p.ampX * w;
      dy = Math.sin(theta * 1.61) * p.ampY * w;
      rot = Math.sin(theta * 0.73) * p.rotAmp * w;
      sx = 1 - p.squashAmp * 0.45 * w;
      sy = 1 - p.squashAmp * 0.35 * w;
      break;
    }
    case 'pulse': {
      const beat = Math.pow(Math.max(0, Math.sin(age * p.frequency * Math.PI)), 2);
      dy = -p.ampY * beat * w;
      const swell = beat * p.squashAmp * w;
      sx = 1 + swell;
      sy = 1 + swell;
      rot = Math.sin(age * p.frequency * Math.PI) * p.rotAmp * w;
      break;
    }
    case 'tilt': {
      const wave = Math.sin(theta);
      dx = wave * p.ampX * w;
      dy = Math.abs(wave) * p.ampY * w;
      rot = wave * p.rotAmp * w;
      sx = 1 + Math.abs(wave) * p.squashAmp * 0.4 * w;
      sy = 1 - Math.abs(wave) * p.squashAmp * 0.3 * w;
      break;
    }
    case 'orbitSway': {
      dx = Math.cos(theta) * p.ampX * w;
      dy = Math.sin(theta) * p.ampY * w;
      rot = Math.sin(theta) * p.rotAmp * w;
      sx = 1 + Math.sin(theta * 2) * p.squashAmp * 0.5 * w;
      sy = 1 - Math.sin(theta * 2) * p.squashAmp * 0.5 * w;
      break;
    }
    case 'swell': {
      const breath = 0.5 + 0.5 * Math.sin(theta - Math.PI * 0.5);
      dy = -p.ampY * breath * w;
      const s = p.squashAmp * breath * w;
      sx = 1 + s;
      sy = 1 + s;
      rot = p.rotAmp * breath * w;
      break;
    }
    case 'brace': {
      const hold = Math.min(age / Math.max(layer.blendIn, 0.08), 1);
      dx = p.ampX * hold * w;
      dy = p.ampY * hold * w;
      rot = p.rotAmp * hold * w;
      sx = 1 + p.squashAmp * hold * w;
      sy = 1 - p.squashAmp * 0.6 * hold * w;
      break;
    }
    case 'hopTilt': {
      const hop = Math.abs(Math.sin(age * p.frequency * Math.PI));
      const side = Math.sin(age * p.frequency * Math.PI * 0.5);
      dx = side * p.ampX * w;
      dy = -hop * p.ampY * w;
      rot = side * p.rotAmp * w;
      const sq = (hop - 0.5) * 2 * p.squashAmp * w;
      sx = 1 - sq * 0.6;
      sy = 1 + sq;
      break;
    }
  }

  let overlay: CharacterOverlayPose | null = null;
  const emoji = layer.overlayEmoji ?? p.defaultOverlay;
  if (emoji) {
    const pulse = 0.92 + 0.14 * Math.sin(age * Math.max(p.frequency, 3.0) * Math.PI);
    overlay = {
      emoji,
      offsetX: p.overlayOffsetX,
      offsetY: p.overlayOffsetY - 0.04 * Math.abs(Math.sin(age * 4.0 * Math.PI)),
      scale: 0.42 * pulse,
      rotation: Math.sin(age * 5.0 * Math.PI) * 0.14,
      opacity: clamp(w, 0, 1),
    };
  }

  return {
    dx,
    dy,
    scaleXMul: clampExpressionScale(sx),
    scaleYMul: clampExpressionScale(sy),
    dRotation: rot,
    glyphOverride: layer.glyphSwap ?? null,
    overlay,
  };
}
