import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  RULES, audit, modernisation, originalityScore, performanceScore, potentialScore, select,
} from '../src/effect-audit.mjs';

const feature = (over = {}) => ({ motions: { ballistic: 10 }, materials: {}, cues: [], haptics: [], ...over });
const row = (id, over = {}) => ({
  id, index: 0, category: 'celebrate', family: 'Field rise', total: 4, p95: 3,
  scores: { visual: 4, originality: 4, performance: 5, potential: 3 }, ...over,
});
const census = (ids, pairs = {}) => ({
  ids, matrix: ids.map((a) => ids.map((b) => (a === b ? 1 : pairs[`${a}|${b}`] ?? pairs[`${b}|${a}`] ?? 0.1))),
});

test('performance follows the ADR-0016 budgets', () => {
  assert.equal(performanceScore(4), 5);
  assert.equal(performanceScore(5.5), 4);
  assert.equal(performanceScore(8), 3);
  assert.equal(performanceScore(11), 2);
  assert.equal(performanceScore(11.6), 1);
});

test('originality falls with rendered similarity, and the halo template loses a point', () => {
  assert.equal(originalityScore(0.4, 'Field rise'), 5);
  assert.equal(originalityScore(0.9, 'Field rise'), 1);
  assert.equal(originalityScore(0.4, 'Centre-glyph halo'), 4);
  assert.equal(originalityScore(0.9, 'Centre-glyph halo'), 1);
});

test('technical potential counts sensory design, materials, motion variety and family', () => {
  assert.equal(potentialScore(feature(), 'Centre-glyph halo'), 1);
  assert.equal(potentialScore(feature({
    cues: [1, 2, 3, 4, 5], haptics: [1, 2], materials: { billow: 3 }, motions: { ballistic: 50, glide: 50 },
  }), 'Field rise'), 5);
});

test('below the visual floor is archived whatever the total', () => {
  const rows = [row('a', { total: 5, scores: { visual: 3, originality: 5, performance: 5, potential: 5 } })];
  const { effects } = select(rows, census(['a']));
  assert.equal(effects[0].status, 'archive');
  assert.match(effects[0].reason, /visual 3/);
});

test('an exceptional effect is never displaced by a family cap filled with weaker effects', () => {
  const strong = ['a', 'b', 'c', 'd'].map((id, i) => row(id, { index: i + 1, total: 4.5 }));
  const star = row('star', { index: 9, total: 3, scores: { visual: 5, originality: 2, performance: 2, potential: 2 } });
  const { effects } = select([...strong, star], census(['a', 'b', 'c', 'd', 'star']));
  assert.equal(effects.find((e) => e.id === 'star').status, 'release');
  assert.equal(effects.filter((e) => e.status === 'release').length, RULES.familyCap);
});

test('a near-duplicate of a pick is archived as a variant', () => {
  const rows = [row('a', { total: 4.5 }), row('b', { family: 'Traverse', total: 4.4 })];
  const { effects } = select(rows, census(['a', 'b'], { 'a|b': 0.9 }));
  assert.equal(effects.find((e) => e.id === 'b').status, 'archive');
  assert.match(effects.find((e) => e.id === 'b').reason, /variant of a/);
});

test('category floors are seated first and unmet floors are reported, not filled', () => {
  const rows = [
    ...Array.from({ length: 6 }, (_, i) => row(`c${i}`, { family: `F${i}`, total: 4.9 })),
    row('f1', { category: 'fun', family: 'G', total: 3 }),
  ];
  // Six higher-scoring celebrate effects compete for 4 seats: the floor still seats the lone fun effect.
  const { effects, gaps } = select(rows, census(rows.map((r) => r.id)), { ...RULES, target: 4 });
  assert.equal(effects.find((e) => e.id === 'f1').status, 'release');
  assert.equal(effects.filter((e) => e.status === 'release' && e.category === 'celebrate').length, 3);
  assert.deepEqual(gaps, [{ category: 'fun', picked: 1 }]);
});

test('modernisation flags budget overruns and thin sensory design', () => {
  assert.deepEqual(modernisation(row('x', { p95: 3 })), []);
  assert.match(modernisation(row('x', { p95: 9.7 }))[0], /60 FPS/);
  assert.match(modernisation(row('x', { p95: 5 }))[0], /120 FPS/);
  assert.match(modernisation(row('x', { scores: { visual: 4, originality: 4, performance: 5, potential: 2 } }))[0], /sensory/);
});

test('the committed audit is deterministic and respects every rule', () => {
  const a = audit(); const b = audit();
  assert.deepEqual(a, b);
  const release = a.effects.filter((e) => e.status === 'release');
  assert.equal(release.length, RULES.target);
  assert.ok(release.every((e) => e.scores.visual >= RULES.minVisual));
  const count = (key) => release.reduce((m, e) => ({ ...m, [e[key]]: (m[e[key]] ?? 0) + 1 }), {});
  for (const [family, n] of Object.entries(count('family'))) {
    assert.ok(n <= (family === 'Centre-glyph halo' ? RULES.haloCap : RULES.familyCap), family);
  }
  for (const n of Object.values(count('category'))) assert.ok(n <= RULES.categoryMax);
  for (const e of a.effects.filter((x) => x.scores.visual === 5)) assert.equal(e.status, 'release', e.id);
});
