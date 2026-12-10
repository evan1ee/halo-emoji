import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { evaluateEffect, evaluateFrameMetrics } from '../src/visual-gates.mjs';

const frame = (t, energy, lit, glyph = 0) => ({ t, energy, lit, glyph, boxW: 0, boxH: 0, flat: 0, motion: 0 });
const show = (fn) => ({ duration: 4, frames: Array.from({ length: 41 }, (_, i) => fn(i / 10)) });

test('a full, continuous, light-led show passes', () => {
  assert.deepEqual(evaluateEffect(show((t) => frame(t, 0.1, 0.3))).failed, []);
});

test('a dim show fails Q1, dead air fails Q2, a glyph hero fails Q4', () => {
  assert.deepEqual(evaluateEffect(show((t) => frame(t, 0.02, 0.3))).failed, ['Q1']);
  assert.deepEqual(evaluateEffect(show((t) => frame(t, 0.1, t > 1 && t < 2.5 ? 0 : 0.3))).failed, ['Q2']);
  assert.deepEqual(evaluateEffect(show((t) => frame(t, 0.1, 0.3, 0.6))).failed, ['Q4']);
});

test('the calibration reference passes every gate on the committed evidence', () => {
  const file = JSON.parse(readFileSync(new URL('../../../docs/audit/effects/evidence/frame_metrics.json', import.meta.url), 'utf8'));
  const { reference } = evaluateFrameMetrics(file);
  assert.equal(reference.length, 8);
  for (const r of reference) assert.deepEqual(r.failed, [], r.id);
});
