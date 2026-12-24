import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { PRESENCE, QUALITY, compareEvaluations, evaluateQuality, presence, renderedMeasures } from '../src/creative-quality.mjs';
import { diversityReport, fingerprintRecipe } from '../src/fingerprint.mjs';

const root = new URL('../../../', import.meta.url);
const read = (rel) => JSON.parse(readFileSync(new URL(rel, root), 'utf8'));
const evidence = read('docs/quality/evidence/halo_emoji_v1_frame_metrics.json');

// A plan shaped like `HaloFXRender inspect` output, so the pure evaluator can be tested without the Swift host.
const plan = (over = {}) => ({
  ok: true, duration: 3.6, budget: { pass: true, peakParticles: 100, peakSoftFill: 0.5, limits: { peakParticles: 500, peakSoftFill: 12 } },
  characters: [{ id: 'lead', role: 'lead', start: 0, end: 3.6 }],
  audioCues: [{ t: 0.3 }, { t: 1.2 }, { t: 1.4 }, { t: 2.4 }], haptics: [{ t: 1.4 }], flashes: [{ t: 1.4, strength: 0.2 }], shakes: [{ t: 1.4, amplitude: 8 }],
  ...over,
});
const passGates = { failed: [], energy: 0.1, dead: 0, maxEmojiPx: 150, clipped: false };

function evaluateLibrary(id, over = {}) {
  const recipe = read(`recipes/library/${id}.v5.json`);
  const metrics = evidence.effects[id].dark;
  const fingerprint = fingerprintRecipe(recipe, { metrics });
  const p = plan({ characters: [{ id: recipe.characters[0].id, role: 'lead', start: 0, end: metrics.duration }], ...over.plan });
  return evaluateQuality({
    recipe,
    validation: { ok: true, problems: [], playable: { ios: true } },
    share: { problems: [] },
    plan: p, planRepeat: structuredClone(p),
    renders: { dark: { metrics, budget: p.budget }, light: { metrics: evidence.effects[id].light, budget: p.budget } },
    gates: { dark: passGates, light: passGates },
    fingerprint,
    diversity: diversityReport(fingerprint, [{ id: 'elsewhere', fingerprint: fingerprintRecipe(read('recipes/library/tornado_chaos.v5.json')) }]),
    ...over.evidence,
  });
}

test('a catalogue recipe with passing evidence is accepted and scored on every dimension', () => {
  const e = evaluateLibrary('meteor_impact');
  assert.equal(e.technical.pass, true, JSON.stringify(e.blocking));
  assert.equal(e.accepted, true, JSON.stringify(e.blocking));
  for (const d of ['screen_presence', 'emoji_identity', 'motion', 'temporal_arc', 'visual_impact', 'composition', 'sensory', 'originality']) {
    assert.ok(e.creative.dimensions[d].score >= QUALITY.minDimension, `${d} ${e.creative.dimensions[d].score}`);
  }
  assert.deepEqual(e.humanReview.required, ['blind_recognizability']);
});

test('image quality is reported beside the verdict and never changes it', () => {
  const clean = evaluateLibrary('meteor_impact');
  const poor = structuredClone(evidence.effects.meteor_impact.dark);
  poor.image = { softness: 9, steps: Array.from({ length: 60 }, (_, i) => ({ character: 'x', t: i / 60, points: 90 })) };
  for (const f of poor.frames) f.burned = 0.5;
  const e = evaluateLibrary('meteor_impact', { evidence: { renders: { dark: { metrics: poor, budget: plan().budget } } } });
  assert.equal(e.imageQuality.findings.length, 3);
  assert.equal(e.accepted, clean.accepted);
  assert.deepEqual(e.blocking, clean.blocking);
  assert.deepEqual(e.creative, clean.creative);
});

test('a value that will not play lowers the dimension it was meant for, and nothing else', () => {
  const clean = evaluateLibrary('meteor_impact');
  const losses = [
    { message: 'a vortex has almost no reach', paths: ['/visual/fields/0/vortices/0/radius'] },
    { message: '`fx.fire.smoke` has no parameter `wind`', paths: ['/fx/0/params/wind', '/fx/1/params/wind'] },
    { message: 'curves here do not follow events', paths: ['/haptics/tracks/0/events/0/curves/intensity/curve/0/0'] },
  ];
  const score = (e, d) => e.creative.dimensions[d].score;
  const lossy = evaluateLibrary('meteor_impact', { evidence: { losses } });
  for (const d of ['motion', 'visual_impact', 'sensory']) assert.ok(score(lossy, d) < score(clean, d), `${d} ${score(clean, d)} -> ${score(lossy, d)}`);
  for (const d of ['emoji_identity', 'temporal_arc', 'composition', 'originality']) assert.equal(score(lossy, d), score(clean, d), d);
  assert.ok(lossy.creative.mean < clean.creative.mean);
  const found = lossy.weakest.flatMap((w) => w.findings).filter((f) => f.strategy === 'plays-as-written');
  assert.deepEqual(found.map((f) => f.paths).sort(), losses.map((l) => l.paths).sort(), 'each finding names the values to change');
  // Every further kind of loss costs more, so fixing one always shows.
  const worse = evaluateLibrary('meteor_impact', { evidence: { losses: [...losses, { message: 'another', paths: ['/visual/layers/0/stretch'] }] } });
  assert.ok(score(worse, 'motion') < score(lossy, 'motion'));
  assert.deepEqual(evaluateLibrary('meteor_impact', { evidence: { losses: [] } }).creative, clean.creative);
});

test('a technical failure blocks acceptance however high the creative scores are', () => {
  const unsynced = evaluateLibrary('meteor_impact', { plan: { audioCues: [{ t: 0.3 }, { t: 2.4 }] } });
  assert.equal(unsynced.accepted, false);
  assert.ok(unsynced.blocking.some((b) => b.startsWith('T9-av-sync')));
  assert.ok(unsynced.creative.mean >= QUALITY.minMean, 'the creative mean alone would have passed');

  const bright = evaluateLibrary('meteor_impact', { plan: { flashes: [{ t: 1.4, strength: 0.45 }] } });
  assert.ok(bright.blocking.some((b) => b.startsWith('T8-flash-comfort')));

  const p = plan();
  const nondeterministic = evaluateLibrary('meteor_impact', { evidence: { planRepeat: { ...p, duration: 3.7 } } });
  assert.ok(nondeterministic.blocking.some((b) => b.startsWith('T6-deterministic')));

  const drift = evaluateLibrary('meteor_impact', { evidence: { variants: [plan(), plan({ audioCues: [{ t: 0.3 }, { t: 1.6 }, { t: 1.4 }, { t: 2.4 }] })] } });
  assert.ok(drift.blocking.some((b) => b.startsWith('T7-variation-stable')));
});

test('a duplicate blocks acceptance; a similar recipe passes only when it declares the remix in its lineage', () => {
  const recipe = read('recipes/library/heart_explosion.v5.json');
  const fp = fingerprintRecipe(recipe);
  const base = {
    recipe, validation: { ok: true, problems: [], playable: { ios: true } }, share: { problems: [] }, plan: plan(), planRepeat: plan(),
    renders: { dark: { metrics: evidence.effects.heart_explosion.dark, budget: plan().budget } }, gates: { dark: passGates, light: passGates }, fingerprint: fp,
  };
  const dup = evaluateQuality({ ...base, diversity: diversityReport(fp, [{ id: 'heart_explosion_original', fingerprint: fp }]) });
  assert.equal(dup.accepted, false);
  assert.ok(dup.blocking.some((b) => b.startsWith('diversity: duplicate')));

  const similar = { verdict: 'similar', maxSimilarity: 0.75, nearest: [{ id: 'kiss_burst', composition: 0.75 }], advice: [] };
  assert.ok(evaluateQuality({ ...base, diversity: similar }).blocking.some((b) => b.startsWith('diversity: similar')));
  const remix = { ...recipe, meta: { ...recipe.meta, lineage: [{ id: 'kiss_burst' }] } };
  assert.ok(!evaluateQuality({ ...base, recipe: remix, diversity: similar }).blocking.some((b) => b.startsWith('diversity')));
});

test('a minimal sparkle recipe fails creatively and every finding points at the components to change', () => {
  const recipe = {
    format: 'halo-emoji.recipe', schema: 5, id: 'ai.happy_sparkle', meta: { name: 'Happy Sparkle' },
    characters: [{ id: 'lead', role: 'lead', emoji: '😄', at: [0.5, 0.52], scale: 1.2, duration: 2.0 }],
    fx: [{ fx: 'fx.magic.sparkles', at: { character: 'lead' }, start: 0.2, duration: 1.5 }],
  };
  const fingerprint = fingerprintRecipe(recipe);
  const metrics = { duration: 2, frames: Array.from({ length: 21 }, (_, i) => ({ t: i / 10, energy: 0.02, lit: 0.03, motion: 0.001, emojiHeightPx: 120 })) };
  const e = evaluateQuality({
    recipe, validation: { ok: true, problems: [], playable: { ios: true } }, share: { problems: [] },
    plan: plan({ audioCues: [], haptics: [], flashes: [], shakes: [], duration: 2 }), planRepeat: plan({ audioCues: [], haptics: [], flashes: [], shakes: [], duration: 2 }),
    renders: { dark: { metrics, budget: plan().budget } }, gates: { dark: passGates, light: passGates }, fingerprint,
    diversity: diversityReport(fingerprint, []),
  });
  assert.equal(e.accepted, false);
  assert.ok(e.creative.mean < QUALITY.minMean);
  assert.ok(e.weakest.length >= 3);
  for (const w of e.weakest) for (const f of w.findings) {
    assert.ok(f.paths.length > 0, `${w.dimension}/${f.id} has no paths`);
    assert.ok(f.strategy, `${w.dimension}/${f.id} has no strategy`);
  }
});

test('the catalogue reaches the screen presence bar, and the exceptions are named', () => {
  const at = (staging) => Object.entries(evidence.effects).filter(([, e]) => !presence(renderedMeasures(e.dark), staging).pass).map(([id]) => id).sort();
  // Both are quiet by intent. emoji_fight is not, and only just passes since its fast emoji leave streaks (0.111 of the show nearly
  // empty, 0.12 allowed): its emoji are still a little small and its stage too dark.
  assert.deepEqual(at('full'), ['heartbreak', 'wilting_rose']);
  const fight = presence(renderedMeasures(evidence.effects.emoji_fight.dark));
  assert.equal(fight.checks.find((c) => c.id === 'hero-fills-frame').pass, false);
  assert.equal(fight.checks.find((c) => c.id === 'peak-surges').pass, null, 'not measured is not a failure');
  assert.ok(!at('quiet').includes('heartbreak') && !at('quiet').includes('wilting_rose'));
});

test('a small emoji on a black frame is refused whatever its other scores; a quiet staging needs a large emoji', () => {
  const thin = structuredClone(evidence.effects.meteor_impact.dark);
  for (const f of thin.frames) Object.assign(f, { emojiHeightPx: f.emojiHeightPx ? 110 : 0, lit: 0.04, energy: 0.03 });
  const e = evaluateLibrary('meteor_impact', { evidence: { renders: { dark: { metrics: thin, budget: plan().budget } } } });
  assert.equal(e.accepted, false);
  assert.ok(e.blocking.some((b) => b.startsWith('creative screen_presence') && b.includes(`wants ${PRESENCE.heroPx}`)), JSON.stringify(e.blocking));
  assert.equal(presence(renderedMeasures(thin), 'quiet').pass, false);
  const large = { ...thin, frames: thin.frames.map((f) => ({ ...f, emojiHeightPx: 220 })) };
  assert.equal(presence(renderedMeasures(large), 'quiet').pass, true);
  assert.equal(presence(renderedMeasures(large)).pass, false, 'a large emoji alone does not carry a full staging');
});

test('rendered measures and evaluation deltas', () => {
  const m = renderedMeasures(evidence.effects.bomb_explosion.dark);
  assert.ok(m.peakEnergy > 0.1 && m.endRatio < 0.1);
  const before = { accepted: false, blocking: ['a', 'b'], creative: { mean: 3, dimensions: { motion: { score: 2 } } } };
  const after = { accepted: true, blocking: ['b'], creative: { mean: 4, dimensions: { motion: { score: 4 } } } };
  const d = compareEvaluations(before, after);
  assert.deepEqual(d.fixed, ['a']);
  assert.equal(d.dimensions.motion.delta, 2);
});
