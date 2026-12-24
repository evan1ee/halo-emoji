import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { compareEvaluations } from '../src/creative-quality.mjs';
import { IMAGE, imageMeasures, imageQuality, strobes } from '../src/image-quality.mjs';

const read = (rel) => JSON.parse(readFileSync(new URL(`../../../${rel}`, import.meta.url), 'utf8'));
const { effects } = read('docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
const steps = (character, from, count, points = 20) => Array.from({ length: count }, (_, i) => ({ character, t: from + i / 60, points }));
const metrics = ({ burned = [], softness = 1.2, moves = [] } = {}) => ({
  duration: 2, frames: Array.from({ length: 21 }, (_, i) => ({ t: i / 10, energy: 0.1, lit: 0.2, burned: burned[i] ?? 0 })), image: { softness, steps: moves },
});
const failed = (m) => imageQuality(m).checks.filter((c) => c.pass === false).map((c) => c.id);

test('each fault fails its own check and no other', () => {
  assert.deepEqual(failed(metrics()), []);
  assert.deepEqual(failed(metrics({ softness: IMAGE.softness + 0.1 })), ['sharpness']);
  assert.deepEqual(failed(metrics({ burned: [0, 0, 0.08] })), ['clipping'], 'too much at once');
  assert.deepEqual(failed(metrics({ burned: Array(8).fill(0.02) })), ['clipping'], 'a little for too long');
  assert.deepEqual(failed(metrics({ burned: [0, 0.03, 0.03] })), [], 'a hit may burn out');
  assert.deepEqual(failed(metrics({ moves: steps('a', 0.5, IMAGE.run) })), ['strobing']);
});

test('strobing is an unbroken run of one character, not a pop, a slow move or two characters in turn', () => {
  assert.deepEqual(strobes(steps('a', 0.5, IMAGE.run - 1)), []);
  assert.deepEqual(strobes(steps('a', 0.5, 30, IMAGE.step - 1)), []);
  assert.deepEqual(strobes([...steps('a', 0.5, 4), ...steps('a', 1, 4)]), []);
  assert.deepEqual(strobes([...steps('a', 0.5, 4), ...steps('b', 0.5 + 4 / 60, 4)]), []);
  assert.deepEqual(strobes([...steps('a', 0.5, 7), ...steps('b', 0.5, 9, 30)]).map((r) => [r.character, r.frames, r.points]), [['b', 9, 30], ['a', 7, 20]]);
});

test('what was not measured is neither a pass nor a failure', () => {
  const old = { duration: 2, frames: [{ t: 0, energy: 0.1, lit: 0.2 }] };
  assert.deepEqual(imageQuality(old).checks.map((c) => c.pass), [null, null, null]);
  assert.equal(imageQuality(undefined), null);
});

test('a finding names who can fix it and a gap that is recorded', () => {
  const gaps = new Set(read('spec/capabilities/catalog.json').gaps.map((g) => g.id));
  const recipe = { characters: [{ id: 'z' }, { id: 'a' }] };
  const q = imageQuality(metrics({ softness: 4, burned: [0.2], moves: steps('a', 0.5, 10) }), recipe);
  assert.equal(q.advisory, true);
  assert.deepEqual(q.findings.map((f) => [f.id, f.cause]), [['sharpness', 'engine'], ['clipping', 'recipe'], ['strobing', 'engine']]);
  for (const f of q.findings) assert.ok(gaps.has(f.gap), f.gap);
  assert.deepEqual(q.findings[2].paths, ['/characters/1']);
});

test('every catalogue recipe is measured, and the baseline is what engine work must improve', () => {
  const failing = { sharpness: 0, clipping: 0, strobing: 0 };
  for (const [id, e] of Object.entries(effects)) for (const c of imageQuality(e.dark).checks) {
    assert.notEqual(c.pass, null, `${id} ${c.id} was not measured`);
    if (!c.pass) failing[c.id] += 1;
  }
  assert.deepEqual(failing, { sharpness: 14, clipping: 0, strobing: 11 });
  for (const [id, e] of Object.entries(effects)) assert.ok(imageMeasures(e.dark).softnessFull <= IMAGE.softness, `${id} is soft at full resolution`);
});

test('a comparison shows each measure before and after', () => {
  const of = (m) => ({ imageQuality: { measures: imageMeasures(m) } });
  const { image } = compareEvaluations(of(metrics({ softness: 3, moves: steps('a', 0.5, 10) })), of(metrics({ softness: 1.4 })));
  assert.deepEqual(image.softness, { before: 3, after: 1.4 });
  assert.deepEqual(image.strobes, { before: 1, after: 0 });
  assert.deepEqual(compareEvaluations({}, {}).image.burnedPeak, { before: null, after: null });
});
