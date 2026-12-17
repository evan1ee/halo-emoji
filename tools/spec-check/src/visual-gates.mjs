// Automated visual gates (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 3) over the frame metrics written by
// tools/spec-check/bin/record-frame-metrics.mjs (Halo Emoji) and, for the legacy catalogue,
// packages/ios/Tests/HaloFXTests/EffectFrameMetricsTests.swift. Thresholds were calibrated on 2026-12-10 against the
// audit's eight effects rated exceptional (all pass); they are proposed until the human review confirms them.

import { contentHash } from './integrity.mjs';

export const GATES = {
  // Q1 stage use: median mean luma over 20–70% of the show. Reference minimum 0.064.
  q1MinEnergy: 0.06,
  // Q2 arc: share of frames between 0.3 s and 75% of the show with under 1% of the stage lit. Reference maximum 0.14.
  q2MaxDead: 0.15,
  // Q4 clip-art hero (legacy Halo FX v1–v4): glyph and emblem share of drawn area within 0.3 s of the peak frame.
  q4MaxGlyph: 0.25,
};

/** Halo Emoji automated quality gates (ADR-0030, Phase 8): replaces legacy Q4 glyph penalty with Q4a/Q4b. */
export const HALO_EMOJI_GATES = {
  // Q1 calibrated for emoji-centered foreground compositions on 390×844 (HaloFXRender evidence):
  // rejects bare/dim single-emoji frames without surrounding FX (<0.018) while passing emoji+FX scenes.
  q1MinEnergy: 0.018,
  q2MaxDead: 0.15,
  // Q4b: minimum rendered emoji character pixel height on a 390pt stage, and safe-margin bounds.
  q4bMinEmojiPixels: 48,
  q4bSafeMargin: 0.04,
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

/**
 * Halo Emoji quality gate evaluator (ADR-0030, Phase 8):
 * - Q1: stage energy
 * - Q2: no dead air
 * - Q4a: forbids deprecated `shape.emblem.*` clip-art and non-empty `assets`
 * - Q4b: verifies native emoji character visibility, legibility (>=48px) and safe stage framing
 */
export function evaluateHaloEmojiEffect(effect, recipe = null, gates = HALO_EMOJI_GATES) {
  const { frames, duration } = effect;
  const energy = median(frames.filter((f) => f.t >= 0.2 * duration && f.t <= 0.7 * duration).map((f) => f.energy));
  const body = frames.filter((f) => f.t >= 0.3 && f.t <= 0.75 * duration);
  const dead = body.length ? body.filter((f) => f.lit < 0.01).length / body.length : 0;
  const failed = [];
  if (energy < gates.q1MinEnergy) failed.push('Q1');
  if (dead > gates.q2MaxDead) failed.push('Q2');

  // Q4a: no deprecated clip-art emblems or external assets in Halo Emoji recipes.
  const hasEmblem = (recipe?.visual?.layers ?? []).some((l) => String(l.shape ?? '').startsWith('emblem'));
  const hasAssets = (recipe?.assets ?? []).length > 0;
  if (hasEmblem || hasAssets) failed.push('Q4a');

  // Q4b: emoji character presence, legibility (>=48px on 390pt stage), and unclipped framing.
  const emojiFrames = frames.filter((f) => (f.emojiHeightPx ?? 0) > 0);
  const maxEmojiPx = emojiFrames.reduce((m, f) => Math.max(m, f.emojiHeightPx ?? 0), 0);
  const clipped = emojiFrames.some((f) => f.emojiClipped === true);
  if (!emojiFrames.length || maxEmojiPx < gates.q4bMinEmojiPixels || clipped) failed.push('Q4b');

  return { energy, dead, maxEmojiPx, clipped, failed };
}

/**
 * Every recipe in a Halo Emoji frame-metrics file (`halo-emoji.frame-metrics`, one entry per theme), each theme evaluated
 * on its own: a gate failed in either theme is reported as `Q1(dark)` and the like, so no recipe's failure is averaged away.
 */
export function evaluateHaloEmojiFrameMetrics(file, recipeFor, gates = HALO_EMOJI_GATES) {
  if (file.format !== 'halo-emoji.frame-metrics') throw new Error('Halo Emoji frame metrics: unexpected format');
  return Object.entries(file.effects).map(([id, themes]) => {
    const recipe = recipeFor(id);
    const byTheme = Object.fromEntries(Object.entries(themes).map(([theme, effect]) => [theme, evaluateHaloEmojiEffect(effect, recipe, gates)]));
    const failed = Object.entries(byTheme).flatMap(([theme, r]) => r.failed.map((gate) => `${gate}(${theme})`));
    return { id, themes: byTheme, failed };
  });
}

/** The recipes whose content is no longer what the evidence rendered (`recipes` holds the content hash of each). */
export function staleEvidence(file, recipeFor) {
  return Object.keys(file.effects).filter((id) => file.recipes?.[id] !== contentHash(recipeFor(id)));
}
