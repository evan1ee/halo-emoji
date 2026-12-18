/**
 * The Web Experience Core: the platform-independent part of an effect instance, matching iOS bit for bit.
 *
 * "One Effect Definition. One Experience Instance. One Deterministic Simulation Specification. Multiple Native Rendering
 * Backends." iOS (`EffectNoise.swift`, `Experience/EffectVariation.swift`) and this file implement the same specification
 * (docs/effects/experience/HALO_CROSS_PLATFORM_EXPERIENCE_CORE.md and HALO_PROCEDURAL_VARIATION_SPECIFICATION.md); both are
 * proven against the same committed vectors, spec/conformance/experience_core_v1.json.
 *
 * All 64-bit integer arithmetic is BigInt masked to unsigned 64 bits, as Swift's wrapping `&*`, `&+` on `UInt64`.
 */
import { SplitMix } from './splitMix.ts';

const MASK64 = 0xffff_ffff_ffff_ffffn;
const GAMMA = 0x9e37_79b9_7f4a_7c15n;
const MUL1 = 0xbf58_476d_1ce4_e5b9n;
const MUL2 = 0x94d0_49bb_1331_11ebn;
const LATTICE_J = 0xc2b2_ae3d_27d4_eb4fn;
const LATTICE_K = 0x1656_67b1_9e37_79f9n;
const TWO_52 = 4503599627370496; // 2^52

/** Swift `UInt64(bitPattern: Int64(x))` for an integral double. */
function bits(x: number): bigint {
  return BigInt.asUintN(64, BigInt(Math.trunc(x)));
}

/** Swift `.rounded()`: half away from zero (JS `Math.round` rounds half up). */
function roundHalfAway(x: number): number {
  return Math.sign(x) * Math.round(Math.abs(x));
}

// MARK: Noise and stream derivation (iOS `EffectNoise`)

/** A per-block seed derived from a show seed without drawing from its random stream. */
export function derive(seed: bigint, salt: bigint): bigint {
  let h = (seed ^ ((salt * GAMMA) & MASK64)) & MASK64;
  h = ((h ^ (h >> 30n)) * MUL1) & MASK64;
  h = ((h ^ (h >> 27n)) * MUL2) & MASK64;
  return h ^ (h >> 31n);
}

function lattice(i: number, j: number, k: number, seed: bigint): number {
  let h = seed ^ ((bits(i) * GAMMA) & MASK64);
  h ^= (bits(j) * LATTICE_J) & MASK64;
  h ^= (bits(k) * LATTICE_K) & MASK64;
  h = ((h ^ (h >> 30n)) * MUL1) & MASK64;
  h = ((h ^ (h >> 27n)) * MUL2) & MASK64;
  h ^= h >> 31n;
  return Number(h >> 11n) / TWO_52 - 1;
}

const fade = (t: number) => t * t * t * (t * (t * 6 - 15) + 10);
const mix = (a: number, b: number, t: number) => a + (b - a) * t;

/** Smooth 3-D value noise in about [−1, 1]: hashed lattice values, quintic fade. */
export function valueNoise(x: number, y: number, z: number, seed: bigint): number {
  const xi = Math.floor(x), yi = Math.floor(y), zi = Math.floor(z);
  const u = fade(x - xi), v = fade(y - yi), w = fade(z - zi);
  const x00 = mix(lattice(xi, yi, zi, seed), lattice(xi + 1, yi, zi, seed), u);
  const x10 = mix(lattice(xi, yi + 1, zi, seed), lattice(xi + 1, yi + 1, zi, seed), u);
  const x01 = mix(lattice(xi, yi, zi + 1, seed), lattice(xi + 1, yi, zi + 1, seed), u);
  const x11 = mix(lattice(xi, yi + 1, zi + 1, seed), lattice(xi + 1, yi + 1, zi + 1, seed), u);
  return mix(mix(x00, x10, v), mix(x01, x11, v), w);
}

/** Fractal sum of `octaves` noise layers, each twice the frequency and half the amplitude; about [−1, 1]. */
export function fbm(x: number, y: number, z: number, seed: bigint, octaves = 4): number {
  let sum = 0, amp = 0.5, freq = 1, norm = 0;
  for (let octave = 0; octave < Math.max(1, octaves); octave++) {
    sum += amp * valueNoise(x * freq, y * freq, z * freq, (seed + BigInt(octave)) & MASK64);
    norm += amp;
    amp *= 0.5;
    freq *= 2;
  }
  return sum / norm;
}

// MARK: Streams

/** Named stream salts. A salt is never reused; the visual, audio, haptic and interaction streams live with composition. */
export const EffectStreams = {
  playback: 0x9a7bn,
  event: 0xe7e7n,
  temporal: 0x7e39n,
  /** Variation version 2 (ADR-0031): the per-send performance. */
  performance: 0x9e2fn,
  /** Under `performance`: the per-particle keep test of fine-particle thinning (a hash, never a draw). */
  thinning: 0x7a1dn,
  audio: 0xa0d1n,
  haptic: 0x4a71n,
  interaction: 0x1a7en,
  depth: 0xde97n,
  character: 0xc4a2n,
  expression: 0xe895n,
  fx: 0xf800n,
  interactionSim: 0x1a75n,
} as const;

const streamRng = (seed: bigint, salt: bigint) => new SplitMix(derive(seed, salt));

// MARK: Profiles

export type Invariant = 'color' | 'energy' | 'wind' | 'flicker' | 'performance';

/** Per-send performance bounds (variation version 2, ADR-0031); iOS `EffectVariationProfile.Performance`. */
export interface PerformanceProfile {
  /** Heading change of free-drifting particles, ± degrees. */
  turn: number;
  /** Whether the whole show's particle spin may run the other way. */
  spin: boolean;
  spinJitter: number;
  /** Secondary-motion tempo (sway, flutter, flap), ± fraction. */
  tempo: number;
  /** Up to this share of fine particles left out. */
  thin: number;
  /** Each character's rocking amplitude, ± fraction. */
  rock: number;
  /** Each character's size, ± fraction. */
  scale: number;
  /** Whether a lone character's rocking may start the other way. */
  mirror: boolean;
}

const performanceBounds = (p: Partial<PerformanceProfile>): PerformanceProfile => ({
  turn: 4, spin: true, spinJitter: 0.12, tempo: 0.08, thin: 0.06, rock: 0.15, scale: 0.03, mirror: true, ...p,
});

export const PerformanceProfiles = {
  none: performanceBounds({ turn: 0, spin: false, spinJitter: 0, tempo: 0, thin: 0, rock: 0, scale: 0, mirror: false }),
  standard: performanceBounds({}),
} as const;

/** Hard ceilings a performance profile can't exceed, whatever a recipe says. */
export const PerformanceCeilings = { turn: 8, spinJitter: 0.25, tempo: 0.15, thin: 0.12, rock: 0.3, scale: 0.05 } as const;

export interface VariationProfile {
  energy: readonly [number, number];
  eventJitter: number;
  hue: number;
  warmth: number;
  wind: number;
  flicker: number;
  flickerRate: number;
  invariant: ReadonlySet<Invariant>;
  /** Variation version 2 only; version 1 instances ignore it. */
  performance: PerformanceProfile;
}

const profile = (p: Partial<VariationProfile>): VariationProfile => ({
  energy: [0.9, 1.1], eventJitter: 0.08, hue: 6, warmth: 0.06, wind: 0, flicker: 0, flickerRate: 1.6, invariant: new Set(),
  performance: PerformanceProfiles.standard, ...p,
});

export const VariationProfiles = {
  neutral: profile({ energy: [1, 1], eventJitter: 0, hue: 0, warmth: 0, invariant: new Set(['color', 'energy', 'wind', 'flicker', 'performance']),
    performance: PerformanceProfiles.none }),
  standard: profile({}),
  fire: profile({ energy: [0.88, 1.12], eventJitter: 0.1, hue: 4, warmth: 0.1, wind: 14, flicker: 0.14, flickerRate: 2.4,
    performance: performanceBounds({ turn: 2.5 }) }),
  smoke: profile({ energy: [0.9, 1.1], eventJitter: 0.06, hue: 3, warmth: 0.04, wind: 22, flicker: 0.1, flickerRate: 0.7 }),
  cosmic: profile({ energy: [0.88, 1.12], eventJitter: 0.08, hue: 10, warmth: 0.05, wind: 0, flicker: 0.06, flickerRate: 0.5 }),
  weather: profile({ energy: [0.85, 1.15], eventJitter: 0.1, hue: 3, warmth: 0.03, wind: 30, flicker: 0.04, flickerRate: 0.8 }),
  celebration: profile({ energy: [0.9, 1.12], eventJitter: 0.12, hue: 8, warmth: 0.05, wind: 8, flicker: 0.03, flickerRate: 1.2 }),
  symbolic: profile({ energy: [0.92, 1.08], eventJitter: 0.06, hue: 0, warmth: 0, wind: 6, flicker: 0, invariant: new Set(['color', 'flicker']),
    performance: performanceBounds({ turn: 2, spinJitter: 0.08, tempo: 0.05, thin: 0.04, rock: 0.1, scale: 0.02 }) }),
} as const;

export type ProfileFamily = keyof typeof VariationProfiles;

/** Hard ceilings a profile can't exceed, whatever a recipe says. */
export const VariationCeilings = { energy: [0.75, 1.25], eventJitter: 0.2, hue: 15, warmth: 0.15, wind: 60, flicker: 0.3, flickerRate: 4 } as const;

const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);

export function clampProfile(p: VariationProfile): VariationProfile {
  const c = VariationCeilings;
  return {
    energy: [Math.min(Math.max(p.energy[0], c.energy[0]), 1), Math.max(Math.min(p.energy[1], c.energy[1]), 1)],
    eventJitter: clamp(p.eventJitter, 0, c.eventJitter),
    hue: clamp(p.hue, 0, c.hue),
    warmth: clamp(p.warmth, 0, c.warmth),
    wind: clamp(p.wind, 0, c.wind),
    flicker: clamp(p.flicker, 0, c.flicker),
    flickerRate: clamp(p.flickerRate, 0.1, c.flickerRate),
    invariant: p.invariant,
    performance: clampPerformance(p.performance),
  };
}

export function clampPerformance(p: PerformanceProfile): PerformanceProfile {
  const c = PerformanceCeilings;
  return {
    turn: clamp(p.turn, 0, c.turn), spin: p.spin, spinJitter: clamp(p.spinJitter, 0, c.spinJitter),
    tempo: clamp(p.tempo, 0, c.tempo), thin: clamp(p.thin, 0, c.thin), rock: clamp(p.rock, 0, c.rock),
    scale: clamp(p.scale, 0, c.scale), mirror: p.mirror,
  };
}

// An effect's family is declared by its definition (a recipe's `variation.profile`, a preset's table), never guessed from
// its id (audit D6, closed on iOS). Callers pass the family's profile to `makeVariation`.

// MARK: The instance variation

/**
 * Version 1: energy, colour, wind and temporal character (ADR-0006). Version 2 adds the per-send performance (ADR-0031).
 * A message names the version it was sent with and replays with exactly that derivation.
 */
export const VARIATION_VERSION = 2;
/** Every version this core reproduces exactly. */
export const SUPPORTED_VARIATION_VERSIONS = [1, 2] as const;

/** One instance's resolved variation, drawn once at creation and fixed for playback. See `encodeVariation`. */
export interface EffectVariation {
  version: number;
  seed: bigint;
  energy: number;
  eventJitter: number;
  hue: number;
  warmth: number;
  windX: number;
  windY: number;
  flicker: number;
  flickerRate: number;
  temporalSeed: bigint;
  colorInvariant: boolean;
  /** Version 2's per-send performance; null in version 1 and when the profile holds it invariant. */
  performance: EffectPerformance | null;
}

/** One send's performance (variation version 2, ADR-0031); iOS `EffectPerformance`. */
export interface EffectPerformance {
  /** Heading change of free-drifting particles, degrees. */
  turn: number;
  /** −1 runs every particle spin the other way. */
  spinSign: number;
  spinScale: number;
  /** Secondary-motion tempo multiplier. */
  tempo: number;
  /** Share of fine particles left out. */
  thin: number;
  /** A lone character's keyed rotations run the other way. */
  mirror: boolean;
  /** Bounds of each character's rock and size (± fraction); `characterPerformance` draws the values. */
  rock: number;
  characterScale: number;
  /** The seed of the per-character and per-particle draws. */
  seed: bigint;
}

/** Neutral: no variation at all, so version 1's (it has no performance). */
export const NEUTRAL_VARIATION: EffectVariation = {
  version: 1, seed: 0n, energy: 1, eventJitter: 0, hue: 0, warmth: 0, windX: 0, windY: 0, flicker: 0,
  flickerRate: 1.6, temporalSeed: 0n, colorInvariant: true, performance: null,
};

const UNIT = 1 / 9007199254740992; // 1 / 2^53
const unitOf = (h: bigint) => Number(h >> 11n) * UNIT;

/**
 * Draws the instance variation with the derivation of `version` (clamped to the supported range). Version 1 is always six
 * draws from the playback stream in this order, whatever the profile; version 2 adds six draws from the performance stream,
 * so version 1 values never move.
 */
export function makeVariation(seed: bigint, family: VariationProfile, version: number = VARIATION_VERSION): EffectVariation {
  const p = clampProfile(family);
  const rng = streamRng(seed, EffectStreams.playback);
  const uEnergy = (rng.unit() + rng.unit()) / 2;
  const uHue = rng.unit() * 2 - 1, uWarm = rng.unit() * 2 - 1;
  const uWindAngle = rng.unit(), uWindStrength = rng.unit(), uFlicker = rng.unit();
  const resolved = Math.min(Math.max(Math.trunc(version), 1), VARIATION_VERSION);
  const v: EffectVariation = { ...NEUTRAL_VARIATION, version: resolved, seed, temporalSeed: derive(seed, EffectStreams.temporal) };
  v.colorInvariant = p.invariant.has('color');
  if (!p.invariant.has('energy')) {
    v.energy = p.energy[0] + (p.energy[1] - p.energy[0]) * uEnergy;
    v.eventJitter = p.eventJitter;
  }
  if (!v.colorInvariant) {
    v.hue = p.hue * uHue;
    v.warmth = p.warmth * uWarm;
  }
  if (!p.invariant.has('wind') && p.wind > 0) {
    const angle = (uWindAngle < 0.5 ? 0 : Math.PI) + ((uWindAngle % 0.5) - 0.25) * 0.8;
    const strength = p.wind * (0.4 + 0.6 * uWindStrength);
    v.windX = Math.cos(angle) * strength;
    v.windY = Math.sin(angle) * strength;
  }
  if (!p.invariant.has('flicker')) {
    v.flicker = p.flicker * (0.75 + 0.25 * uFlicker);
    v.flickerRate = p.flickerRate;
  }
  if (resolved >= 2 && !p.invariant.has('performance')) v.performance = makePerformance(seed, p.performance);
  return v;
}

/** Always six draws from the performance stream in this order (turn, spin, spin rate, tempo, thin, mirror). */
export function makePerformance(seed: bigint, bounds: PerformanceProfile): EffectPerformance {
  const q = clampPerformance(bounds);
  const rng = streamRng(seed, EffectStreams.performance);
  const uTurn = rng.unit(), uSpin = rng.unit(), uSpinScale = rng.unit();
  const uTempo = rng.unit(), uThin = rng.unit(), uMirror = rng.unit();
  return {
    turn: q.turn * (uTurn * 2 - 1),
    spinSign: q.spin && uSpin < 0.5 ? -1 : 1,
    spinScale: 1 + q.spinJitter * (uSpinScale * 2 - 1),
    tempo: 1 + q.tempo * (uTempo * 2 - 1),
    thin: q.thin * uThin,
    mirror: q.mirror && uMirror < 0.5,
    rock: q.rock,
    characterScale: q.scale,
    seed: derive(seed, EffectStreams.performance),
  };
}

/** Character `index`'s rock (rotation multiplier, ≈1) and size (≈1): two draws from its own derived stream. */
export function characterPerformance(p: EffectPerformance, index: number): { rock: number; scale: number } {
  if (p.rock <= 0 && p.characterScale <= 0) return { rock: 1, scale: 1 };
  const rng = new SplitMix(derive(p.seed, (BigInt(index) + 1n) & MASK64));
  const uRock = rng.unit(), uScale = rng.unit();
  return { rock: 1 + p.rock * (uRock * 2 - 1), scale: 1 + p.characterScale * (uScale * 2 - 1) };
}

/** Whether fine-particle thinning keeps particle `index` of `layer` (1 back, 2 light, 3 front): a hash, never a draw. */
export function keepsParticle(p: EffectPerformance, layer: number, index: number): boolean {
  if (p.thin <= 0) return true;
  const h = derive(derive(p.seed, EffectStreams.thinning), ((BigInt(layer) << 32n) | BigInt(index)) & MASK64);
  return unitOf(h) >= p.thin;
}

/** The energy of the moment at `time` (its 30 ms slot), shared by every modality that acts then. */
export function eventEnergy(v: EffectVariation, time: number): number {
  if (v.eventJitter <= 0) return v.energy;
  const slot = bits(roundHalfAway(time / 0.03));
  const rng = streamRng(derive(v.seed, EffectStreams.event), slot);
  return v.energy * (1 + v.eventJitter * (rng.unit() * 2 - 1));
}

/** Organic change at show time `t` for particle `index`: coherent, continuous, frame-rate independent. */
export function temporal(v: EffectVariation, t: number, index: number): number {
  if (v.flicker <= 0) return 0;
  return v.flicker * fbm(t * v.flickerRate, index * 1.618, 0.5, v.temporalSeed, 2);
}

/** Each modality's artistic reading of the same energy. */
export const ResponseCurves = {
  visualSpeed: (e: number) => Math.sqrt(e),
  flashStrength: (e: number) => e,
  audioLevel: (e: number) => e ** 0.8,
  audioPitch: (e: number) => e ** -0.15,
  hapticLevel: (e: number) => e ** 1.2,
} as const;

/**
 * JSON with the iOS `Codable` field names, for local storage. Seeds are decimal strings here: iOS writes UInt64 as a JSON
 * number, which JS `JSON.parse` can't hold exactly, so the two storage encodings are not interchangeable. Nothing needs them
 * to be: a message carries only its seed (16 hex digits, `messageEffect.ts`) and variation version, and every client
 * re-derives the variation from those.
 */
export function encodeVariation(v: EffectVariation): string {
  return JSON.stringify({
    ...v, seed: v.seed.toString(), temporalSeed: v.temporalSeed.toString(),
    performance: v.performance && { ...v.performance, seed: v.performance.seed.toString() },
  });
}

export function decodeVariation(json: string): EffectVariation | null {
  const o = JSON.parse(json) as Record<string, unknown>;
  // Another version is re-derived from the seed, never mixed.
  if (!(SUPPORTED_VARIATION_VERSIONS as readonly unknown[]).includes(o.version)) return null;
  const stored = o.performance as (Omit<EffectPerformance, 'seed'> & { seed: string }) | null | undefined;
  return {
    ...(o as unknown as EffectVariation),
    seed: BigInt(o.seed as string),
    temporalSeed: BigInt(o.temporalSeed as string),
    performance: stored ? { ...stored, seed: BigInt(stored.seed) } : null,
  };
}
