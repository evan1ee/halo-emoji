// Automated visual gates (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 3) over the frame metrics written by
// packages/ios/Tests/HaloFXTests/EffectFrameMetricsTests.swift. Thresholds were calibrated on 2026-12-10 against the
// audit's eight effects rated exceptional (all pass); they are proposed until the human review confirms them.

export const GATES = {
  // Q1 stage use: median mean luma over 20–70% of the show. Reference minimum 0.064.
  q1MinEnergy: 0.06,
  // Q2 arc: share of frames between 0.3 s and 75% of the show with under 1% of the stage lit. Reference maximum 0.14.
  q2MaxDead: 0.15,
  // Q4 clip-art hero: glyph and emblem share of drawn area within 0.3 s of the peak frame. Reference maximum 0.18.
  q4MaxGlyph: 0.25,
};

const median = (values) => {
  const s = [...values].sort((a, b) => a - b);
  if (!s.length) return 0;
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
};

/** One effect's measures and the gates it fails. */
export function evaluateEffect(effect, gates = GATES) {
  const { frames, duration } = effect;
  const energy = median(frames.filter((f) => f.t >= 0.2 * duration && f.t <= 0.7 * duration).map((f) => f.energy));
  const body = frames.filter((f) => f.t >= 0.3 && f.t <= 0.75 * duration);
  const dead = body.length ? body.filter((f) => f.lit < 0.01).length / body.length : 0;
  const peak = frames.reduce((best, f) => (f.energy + f.lit > best.energy + best.lit ? f : best), frames[0]);
  const glyph = Math.max(0, ...frames.filter((f) => Math.abs(f.t - peak.t) <= 0.3 + 1e-9).map((f) => f.glyph));
  const failed = [];
  if (energy < gates.q1MinEnergy) failed.push('Q1');
  if (dead > gates.q2MaxDead) failed.push('Q2');
  if (glyph > gates.q4MaxGlyph) failed.push('Q4');
  return { energy, dead, glyph, peak: peak.t, failed };
}

/** Every effect in a frame-metrics file, split into release effects and the calibration reference. */
export function evaluateFrameMetrics(file, gates = GATES) {
  if (file.format !== 'halo-fx.frame-metrics') throw new Error('frame metrics: unexpected format');
  const results = Object.entries(file.effects).map(([id, effect]) => ({ id, release: effect.release, ...evaluateEffect(effect, gates) }));
  return {
    release: results.filter((r) => r.release),
    reference: results.filter((r) => !r.release),
  };
}
