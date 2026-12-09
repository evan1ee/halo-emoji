// Effect quality audit (ADR-0025): scores every measured effect on four criteria and selects the release catalogue
// candidates. Pure functions over the evidence in docs/audit/effects; no clock, no randomness, so the same evidence
// always gives the same scores and the same selection.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { ROOT } from './load.mjs';

export const AUDIT_DIR = 'docs/audit/effects';

/** Weights of the four criteria in the total (sum 1). Visual quality leads: the release is about how effects look. */
export const WEIGHTS = { visual: 0.4, originality: 0.25, performance: 0.2, potential: 0.15 };

/** Selection rules. */
export const RULES = {
  target: 30,
  minVisual: 4, // only strong or exceptional effects are release candidates
  familyCap: 4, // no visual family may dominate the release
  haloCap: 3, // the Centre-glyph halo template is 38% of the originals; it gets at most 3 slots
  duplicateSimilarity: 0.85, // a candidate this close (rendered, Dark) to an earlier pick is a variant, not a new effect
  categoryMin: 3, // every picker category keeps at least this many (if enough strong effects exist)
  categoryMax: 6, // and no category takes more than this
};

/** Frame budgets on the measured device (ms, p95 per frame), from ADR-0016. */
export const FRAME = { promotion: 4, primary: 8 };

const HALO = 'Centre-glyph halo';

export function loadEvidence(root = ROOT) {
  const read = (p) => JSON.parse(readFileSync(resolve(root, AUDIT_DIR, p), 'utf8'));
  return {
    catalogue: read('evidence/catalogue.json').effects,
    features: read('evidence/features.json'),
    perf: read('evidence/device_perf_iphone16.json'),
    census: read('evidence/ios_similarity_census.json').dark,
    review: read('visual_review.json').scores,
  };
}

/** Worst p95 frame time (ms) across Dark and Light, per effect id. */
export function worstP95(perf) {
  const out = {};
  for (const r of perf) out[r.id] = Math.max(out[r.id] ?? 0, r.p95);
  return out;
}

/** Nearest neighbour in the rendered (Dark) similarity census, per effect id. */
export function nearestNeighbours(census) {
  const { ids, matrix } = census;
  const out = {};
  ids.forEach((id, i) => {
    let best = -Infinity; let other = null;
    ids.forEach((jd, j) => { if (j !== i && matrix[i][j] > best) { best = matrix[i][j]; other = jd; } });
    out[id] = { id: other, similarity: best };
  });
  return out;
}

export function similarity(census, a, b) {
  const i = census.ids.indexOf(a); const j = census.ids.indexOf(b);
  return i < 0 || j < 0 ? 0 : census.matrix[i][j];
}

export const performanceScore = (p95) => (p95 <= 4 ? 5 : p95 <= 5.5 ? 4 : p95 <= 8 ? 3 : p95 <= 11 ? 2 : 1);

export function originalityScore(nnSimilarity, family) {
  const base = nnSimilarity < 0.55 ? 5 : nnSimilarity < 0.65 ? 4 : nnSimilarity < 0.75 ? 3 : nnSimilarity < 0.83 ? 2 : 1;
  return Math.max(1, base - (family === HALO ? 1 : 0));
}

/**
 * Technical potential: how much the effect gives the engine and the reader beyond its own picture.
 * 1, plus one each for: full multimodal design (≥ 5 sound cues and ≥ 2 haptic events), advanced materials,
 * motion variety (≥ 2 motion models at ≥ 5% of particles), and a visual family other than the halo template.
 */
export function potentialScore(feature, family) {
  const total = Object.values(feature.motions).reduce((a, b) => a + b, 0) || 1;
  const motionVariety = Object.values(feature.motions).filter((n) => n / total >= 0.05).length >= 2;
  return 1
    + (feature.cues.length >= 5 && feature.haptics.length >= 2 ? 1 : 0)
    + (Object.keys(feature.materials).length > 0 ? 1 : 0)
    + (motionVariety ? 1 : 0)
    + (family !== HALO ? 1 : 0);
}

const round = (x, d = 2) => Math.round(x * 10 ** d) / 10 ** d;

export function scoreAll(ev) {
  const p95 = worstP95(ev.perf);
  const nn = nearestNeighbours(ev.census);
  const features = Object.fromEntries(ev.features.map((f) => [f.id, f]));
  return ev.catalogue.map((c) => {
    const s = {
      visual: ev.review[c.id].visual,
      originality: originalityScore(nn[c.id].similarity, c.family),
      performance: performanceScore(p95[c.id]),
      potential: potentialScore(features[c.id], c.family),
    };
    const total = Object.entries(WEIGHTS).reduce((a, [k, w]) => a + w * s[k], 0);
    return {
      index: c.index, id: c.id, category: c.category, family: c.family, recipeTier: c.recipeTier,
      scores: s, total: round(total),
      p95: p95[c.id], nearest: { id: nn[c.id].id, similarity: round(nn[c.id].similarity, 3) },
      note: ev.review[c.id].note,
    };
  });
}

/**
 * Greedy selection under the rules, in a fixed order: visual-5 effects first, then by total (ties: visual, then
 * registry order). Pass 1 seats the best effects of each category up to `categoryMin`; pass 2 fills to `target`.
 * Both passes apply the visual floor, the family caps, the category cap and the duplicate rule. Returns the rows with a
 * `status` (`release` = candidate for the first release, `archive`), the reason for every archive decision, and the
 * categories that could not reach the floor.
 */
export function select(rows, census, rules = RULES) {
  // Exceptional effects are seated first, so a cap never drops one in favour of a weaker effect.
  const exceptional = (r) => (r.scores.visual === 5 ? 1 : 0);
  const order = [...rows].sort((a, b) => exceptional(b) - exceptional(a) || b.total - a.total
    || b.scores.visual - a.scores.visual || a.index - b.index);
  const picked = []; const perFamily = {}; const perCategory = {};
  const blocker = (r) => {
    const cap = r.family === HALO ? rules.haloCap : rules.familyCap;
    const twin = picked.find((p) => similarity(census, p.id, r.id) >= rules.duplicateSimilarity);
    if (r.scores.visual < rules.minVisual) return `visual ${r.scores.visual} < ${rules.minVisual}`;
    if (twin) return `variant of ${twin.id} (${round(similarity(census, twin.id, r.id), 3)})`;
    if ((perFamily[r.family] ?? 0) >= cap) return `family cap (${r.family}, ${cap})`;
    if ((perCategory[r.category] ?? 0) >= rules.categoryMax) return `category cap (${r.category}, ${rules.categoryMax})`;
    if (picked.length >= rules.target) return 'below the cut';
    return null;
  };
  const take = (r) => {
    picked.push(r);
    perFamily[r.family] = (perFamily[r.family] ?? 0) + 1;
    perCategory[r.category] = (perCategory[r.category] ?? 0) + 1;
  };
  for (const r of order) if ((perCategory[r.category] ?? 0) < rules.categoryMin && !blocker(r)) take(r);
  const decided = new Map();
  for (const r of order) {
    if (picked.includes(r)) continue;
    const reason = blocker(r);
    if (reason) decided.set(r.id, reason); else take(r);
  }
  const categories = [...new Set(rows.map((r) => r.category))].sort();
  const gaps = categories.filter((c) => (perCategory[c] ?? 0) < rules.categoryMin)
    .map((c) => ({ category: c, picked: perCategory[c] ?? 0 }));
  const effects = rows.map((r) => {
    const reason = decided.get(r.id);
    const status = picked.includes(r) ? 'release' : 'archive';
    const out = { ...r, status, rank: order.indexOf(r) + 1 };
    if (status === 'archive') out.reason = reason;
    if (status === 'release') out.modernise = modernisation(r);
    return out;
  });
  return { effects, gaps };
}

/** What a release pick needs before it can pass the acceptance tests. */
export function modernisation(r) {
  const needs = [];
  if (r.p95 > FRAME.primary) needs.push('GPU path required: over the 60 FPS budget on the measured device');
  else if (r.p95 > FRAME.promotion) needs.push('GPU path for 120 FPS: over the ProMotion budget');
  if (r.scores.potential <= 2) needs.push('sensory design pass: thin sound/haptics or a single motion model');
  return needs;
}

export function audit(root = ROOT) {
  const ev = loadEvidence(root);
  const { effects, gaps } = select(scoreAll(ev), ev.census);
  return { weights: WEIGHTS, rules: RULES, frame: FRAME, gaps, effects };
}
