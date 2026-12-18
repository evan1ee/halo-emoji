/**
 * The per-send performance step (variation version 2, ADR-0031) on a plan: the same transform as iOS
 * `EffectScript.applyPerformance` (`EffectVariation.swift`), proven against the `plans` vectors in
 * spec/conformance/send_seed_v1.json. A Web planner calls it once, after composition and version 1's variation, before
 * fitting or thinning; every device then holds the same plan for the same message.
 *
 * Only the fields the step reads or writes are typed here; a planner's particles and keyframes carry the rest unchanged.
 */
import { characterPerformance, keepsParticle } from './experienceCore.ts';
import type { EffectPerformance } from './experienceCore.ts';

/** iOS `EffectScript.Particle.Kind` names. */
export type ParticleKind = string;
/** iOS `EffectScript.Particle.Motion` case names (`ballistic`, `glide`, `gust`, `wave`, `bounce`, `homing`, …). */
export type ParticleMotion = string;

export interface PlanParticle {
  kind: ParticleKind;
  motion: ParticleMotion;
  vx: number;
  vy: number;
  spin: number;
  swayRate: number;
  flip: number;
}

export interface PlanKeyframe {
  rotation: number;
  scaleX: number;
  scaleY: number;
  flipX: boolean;
}

export interface PerformancePlan<P extends PlanParticle = PlanParticle, K extends PlanKeyframe = PlanKeyframe> {
  back: P[];
  light: P[];
  front: P[];
  characters: { keyframes: K[] }[];
}

/** The airborne kinds that wind carries and the performance turns (iOS `EffectScript.drifting`). */
export const DRIFTING_KINDS: ReadonlySet<string> = new Set(['smoke', 'flake', 'bokeh', 'confetti', 'bubble', 'balloon', 'glow', 'star', 'heart']);
/** The fine kinds the performance may thin (iOS `EffectScript.thinnable`). */
export const THINNABLE_KINDS: ReadonlySet<string> = new Set(['spark', 'confetti', 'flake', 'star', 'bokeh', 'pixel']);
/** A kind is thinned in a layer only when the layer has at least this many of it. */
export const THINNING_MINIMUM = 16;
/** Free-drift motions whose heading may turn (iOS `EffectScript.turnable`). */
export const TURNABLE_MOTIONS: ReadonlySet<string> = new Set(['ballistic', 'glide', 'gust', 'wave']);

/** Applies `perf` (a send's performance) to `plan` in place (null: nothing changes). Returns the plan. */
export function applyPerformance<P extends PlanParticle, K extends PlanKeyframe>(
  plan: PerformancePlan<P, K>, perf: EffectPerformance | null,
): PerformancePlan<P, K> {
  if (!perf) return plan;
  const v = perf;
  const turn = (v.turn * Math.PI) / 180, cosT = Math.cos(turn), sinT = Math.sin(turn);
  const spin = v.spinSign * v.spinScale;
  const perform = (particles: P[], layer: number): P[] => {
    for (const p of particles) {
      if (turn !== 0 && DRIFTING_KINDS.has(p.kind) && TURNABLE_MOTIONS.has(p.motion)) {
        const { vx, vy } = p;
        p.vx = vx * cosT - vy * sinT;
        p.vy = vx * sinT + vy * cosT;
      }
      p.spin *= spin;
      p.swayRate *= v.tempo;
      p.flip *= v.tempo;
    }
    if (v.thin <= 0) return particles;
    const counts = new Map<string, number>();
    for (const p of particles) if (THINNABLE_KINDS.has(p.kind)) counts.set(p.kind, (counts.get(p.kind) ?? 0) + 1);
    return particles.filter((p, index) =>
      !THINNABLE_KINDS.has(p.kind) || (counts.get(p.kind) ?? 0) < THINNING_MINIMUM || p.motion === 'bounce'
        || keepsParticle(v, layer, index));
  };
  plan.back = perform(plan.back, 1);
  plan.light = perform(plan.light, 2);
  plan.front = perform(plan.front, 3);
  const lone = plan.characters.length === 1;
  plan.characters.forEach((track, index) => {
    const { rock, scale } = characterPerformance(v, index);
    const mirror = v.mirror && lone && !track.keyframes.some((k) => k.flipX);
    const turnBy = mirror ? -rock : rock;
    for (const k of track.keyframes) {
      k.rotation *= turnBy;
      k.scaleX *= scale;
      k.scaleY *= scale;
    }
  });
  return plan;
}
