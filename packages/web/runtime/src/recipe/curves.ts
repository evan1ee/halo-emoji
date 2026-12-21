/**
 * Easing, color, span, and keyframed curve math matching iOS HaloFXCore.
 */
import type {
  CharacterEase,
  ColorCurveKey,
  ColorInput,
  CurveKeyframe,
  ParamInput,
  RGBA,
  ScalarCurveKey,
  SpanInput,
  TimeRef,
} from './types.ts';

export const clamp = (v: number, lo: number, hi: number): number => Math.min(Math.max(v, lo), hi);

export function evaluateEase(ease: CharacterEase | undefined, raw: number): number {
  const u = clamp(raw, 0, 1);
  switch (ease ?? 'easeInOut') {
    case 'linear':
      return u;
    case 'easeIn':
      return u * u;
    case 'easeOut':
      return 1 - (1 - u) * (1 - u);
    case 'easeInOut':
      return u < 0.5 ? 2 * u * u : 1 - Math.pow(-2 * u + 2, 2) / 2;
    case 'outBack': {
      const c1 = 1.70158;
      const c3 = c1 + 1;
      const m = u - 1;
      return 1 + c3 * m * m * m + c1 * m * m;
    }
    case 'hold':
      return u < 1 ? 0 : 1;
    case 'elastic':
      if (u <= 0 || u >= 1) return u;
      return Math.pow(2, -10 * u) * Math.sin((u * 10 - 0.75) * ((2 * Math.PI) / 3)) + 1;
    case 'bounce': {
      const n1 = 7.5625;
      const d1 = 2.75;
      if (u < 1 / d1) return n1 * u * u;
      if (u < 2 / d1) {
        const v = u - 1.5 / d1;
        return n1 * v * v + 0.75;
      }
      if (u < 2.5 / d1) {
        const v = u - 2.25 / d1;
        return n1 * v * v + 0.9375;
      }
      const v = u - 2.625 / d1;
      return n1 * v * v + 0.984375;
    }
    case 'anticipate': {
      const c1 = 1.70158;
      return (c1 + 1) * u * u * u - c1 * u * u;
    }
    case 'outExpo':
      return u >= 1 ? 1 : 1 - Math.pow(2, -10 * u);
    case 'inOutBack': {
      const c2 = 1.70158 * 1.525;
      return u < 0.5
        ? (Math.pow(2 * u, 2) * ((c2 + 1) * 2 * u - c2)) / 2
        : (Math.pow(2 * u - 2, 2) * ((c2 + 1) * (u * 2 - 2) + c2) + 2) / 2;
    }
  }
}

export function parseColor(input: unknown, fallback: RGBA = { r: 1, g: 1, b: 1, a: 1 }): RGBA {
  if (typeof input === 'string') {
    const s = input.trim();
    if (s.startsWith('#') && (s.length === 7 || s.length === 9)) {
      const hex = s.slice(1);
      const r = parseInt(hex.slice(0, 2), 16) / 255;
      const g = parseInt(hex.slice(2, 4), 16) / 255;
      const b = parseInt(hex.slice(4, 6), 16) / 255;
      const a = hex.length === 8 ? parseInt(hex.slice(6, 8), 16) / 255 : 1;
      if (!Number.isNaN(r) && !Number.isNaN(g) && !Number.isNaN(b) && !Number.isNaN(a)) {
        return { r, g, b, a };
      }
    }
    return fallback;
  }
  if (Array.isArray(input) && (input.length === 3 || input.length === 4)) {
    const [r, g, b, a = 1] = input as number[];
    if (typeof r === 'number' && typeof g === 'number' && typeof b === 'number' && typeof a === 'number') {
      return { r: clamp(r, 0, 1), g: clamp(g, 0, 1), b: clamp(b, 0, 1), a: clamp(a, 0, 1) };
    }
  }
  return fallback;
}

export function parseColors(input: unknown, fallback: RGBA[]): RGBA[] {
  if (!Array.isArray(input) || input.length === 0) return fallback;
  const out = input.map((c) => parseColor(c as ColorInput)).filter(Boolean);
  return out.length > 0 ? out : fallback;
}

export function rgbaToCss(c: RGBA, alphaScale = 1): string {
  const a = clamp(c.a * alphaScale, 0, 1);
  return `rgba(${Math.round(clamp(c.r, 0, 1) * 255)},${Math.round(clamp(c.g, 0, 1) * 255)},${Math.round(clamp(c.b, 0, 1) * 255)},${a.toFixed(4)})`;
}

export function mixColor(a: RGBA, b: RGBA, u: number): RGBA {
  return {
    r: a.r + (b.r - a.r) * u,
    g: a.g + (b.g - a.g) * u,
    b: a.b + (b.b - a.b) * u,
    a: a.a + (b.a - a.a) * u,
  };
}

export function parseSpan(input: unknown, fallback: readonly [number, number]): readonly [number, number] {
  if (typeof input === 'number' && Number.isFinite(input)) return [input, input];
  if (Array.isArray(input) && input.length === 2 && typeof input[0] === 'number' && typeof input[1] === 'number') {
    return [input[0], input[1]];
  }
  return fallback;
}

export function sampleSpan(span: readonly [number, number], u: number): number {
  return span[0] + (span[1] - span[0]) * u;
}

export function resolveTimeRef(
  ref: unknown,
  events: Record<string, { time: number }> = {},
  beats: Record<string, number> = {},
  acts: Record<string, { start: number; end: number }> = {},
  tempoBpm = 120,
): number {
  if (typeof ref === 'number' && Number.isFinite(ref)) return Math.max(0, ref);
  if (ref && typeof ref === 'object') {
    const o = ref as Record<string, unknown>;
    if (typeof o.at === 'string') {
      const base = beats[o.at] ?? acts[o.at]?.start ?? 0;
      return Math.max(0, base + (typeof o.offset === 'number' ? o.offset : 0));
    }
    if (typeof o.act === 'string') {
      const act = acts[o.act];
      if (!act) return 0;
      const u = typeof o.u === 'number' ? clamp(o.u, 0, 1) : 0;
      return Math.max(0, act.start + (act.end - act.start) * u);
    }
    if (typeof o.on === 'string') {
      const ev = events[o.on];
      const base = ev ? ev.time : 0;
      return Math.max(0, base + (typeof o.offset === 'number' ? o.offset : 0));
    }
    if (typeof o.beat === 'number') {
      const secPerBeat = 60 / Math.max(tempoBpm, 1);
      return Math.max(0, o.beat * secPerBeat + (typeof o.offset === 'number' ? o.offset : 0));
    }
  }
  return 0;
}

export function parseParamCurve(
  input: ParamInput | unknown,
  fallback: number,
  resolveT: (ref: TimeRef | unknown) => number,
): CurveKeyframe[] {
  if (typeof input === 'number' && Number.isFinite(input)) {
    return [{ t: 0, value: input, ease: 'linear' }];
  }
  if (input && typeof input === 'object' && Array.isArray((input as { curve?: unknown }).curve)) {
    const rows = (input as { curve: unknown[] }).curve;
    const keys: CurveKeyframe[] = [];
    for (const row of rows) {
      if (Array.isArray(row) && row.length >= 2 && typeof row[1] === 'number') {
        keys.push({
          t: resolveT(row[0]),
          value: row[1],
          ease: (typeof row[2] === 'string' ? row[2] : 'linear') as CharacterEase,
        });
      }
    }
    if (keys.length > 0) {
      keys.sort((a, b) => a.t - b.t);
      return keys;
    }
  }
  return [{ t: 0, value: fallback, ease: 'linear' }];
}

export function evaluateCurve(keys: readonly CurveKeyframe[], time: number, fallback = 0): number {
  if (keys.length === 0) return fallback;
  if (time <= keys[0]!.t) return keys[0]!.value;
  const last = keys[keys.length - 1]!;
  if (time >= last.t) return last.value;
  for (let i = 0; i < keys.length - 1; i++) {
    const a = keys[i]!;
    const b = keys[i + 1]!;
    if (time <= b.t) {
      const span = Math.max(b.t - a.t, 1e-9);
      const u = evaluateEase(b.ease, (time - a.t) / span);
      return a.value + (b.value - a.value) * u;
    }
  }
  return last.value;
}

export function evaluateScalarCurve(keys: readonly ScalarCurveKey[], progress: number, fallback = 1): number {
  if (keys.length === 0) return fallback;
  const u = clamp(progress, 0, 1);
  if (u <= keys[0]!.t) return keys[0]!.value;
  const last = keys[keys.length - 1]!;
  if (u >= last.t) return last.value;
  for (let i = 0; i < keys.length - 1; i++) {
    const a = keys[i]!;
    const b = keys[i + 1]!;
    if (u <= b.t) {
      const span = Math.max(b.t - a.t, 1e-6);
      return a.value + (b.value - a.value) * ((u - a.t) / span);
    }
  }
  return last.value;
}

export function evaluateColorCurve(keys: readonly ColorCurveKey[], progress: number, fallback: RGBA): RGBA {
  if (keys.length === 0) return fallback;
  const u = clamp(progress, 0, 1);
  if (u <= keys[0]!.t) return keys[0]!.color;
  const last = keys[keys.length - 1]!;
  if (u >= last.t) return last.color;
  for (let i = 0; i < keys.length - 1; i++) {
    const a = keys[i]!;
    const b = keys[i + 1]!;
    if (u <= b.t) {
      const span = Math.max(b.t - a.t, 1e-6);
      return mixColor(a.color, b.color, (u - a.t) / span);
    }
  }
  return last.color;
}
