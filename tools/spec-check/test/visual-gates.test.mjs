import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { evaluateEffect, evaluateFrameMetrics, evaluateHaloEmojiEffect, evaluateHaloEmojiFrameMetrics, staleEvidence } from '../src/visual-gates.mjs';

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

test('Halo Emoji gates Q4a/Q4b pass crisp native emoji heroes and reject clip-art emblems or clipped glyphs', () => {
  const emojiShow = (emojiHeightPx, emojiClipped = false) => show((t) => ({
    ...frame(t, 0.12, 0.35),
    emojiHeightPx,
    emojiClipped,
  }));
  assert.deepEqual(evaluateHaloEmojiEffect(emojiShow(96)).failed, []);
  assert.deepEqual(evaluateHaloEmojiEffect(show((t) => ({ ...frame(t, 0.01, 0.35), emojiHeightPx: 96, emojiClipped: false }))).failed, ['Q1']);
  assert.deepEqual(evaluateHaloEmojiEffect(emojiShow(28)).failed, ['Q4b']);
  assert.deepEqual(evaluateHaloEmojiEffect(emojiShow(96, true)).failed, ['Q4b']);
  assert.deepEqual(
    evaluateHaloEmojiEffect(emojiShow(96), { visual: { layers: [{ shape: 'emblem.bomb' }] } }).failed,
    ['Q4a'],
  );
});

test('Halo Emoji frame metrics name each recipe and theme that fails, so a catalogue pass hides none', () => {
  const lit = (energy) => show((t) => ({ ...frame(t, energy, 0.35), emojiHeightPx: 96, emojiClipped: false }));
  const file = { format: 'halo-emoji.frame-metrics', effects: { bright: { dark: lit(0.05), light: lit(0.3) }, dim: { dark: lit(0.01), light: lit(0.3) } } };
  const results = evaluateHaloEmojiFrameMetrics(file, () => ({ visual: { layers: [] }, assets: [] }));
  assert.deepEqual(results.map((r) => [r.id, r.failed]), [['bright', []], ['dim', ['Q1(dark)']]]);
  assert.throws(() => evaluateHaloEmojiFrameMetrics({ format: 'halo-fx.frame-metrics', effects: {} }, () => null));
});

test('the committed Halo Emoji evidence covers the 30-recipe library and fails no gate except those it records', () => {
  const file = JSON.parse(readFileSync(new URL('../../../docs/quality/evidence/halo_emoji_v1_frame_metrics.json', import.meta.url)));
  const recipe = (id) => JSON.parse(readFileSync(new URL(`../../../recipes/library/${id}.v5.json`, import.meta.url)));
  const results = evaluateHaloEmojiFrameMetrics(file, recipe);
  assert.equal(results.length, 30);
  assert.ok(results.every((r) => !r.failed.some((g) => g.startsWith('Q4'))), 'no clip-art, unreadable or clipped emoji');
});

test('the committed evidence was rendered from the recipes as they are, by the backend that plays them', () => {
  const file = JSON.parse(readFileSync(new URL('../../../docs/quality/evidence/halo_emoji_v1_frame_metrics.json', import.meta.url)));
  const recipe = (id) => JSON.parse(readFileSync(new URL(`../../../recipes/library/${id}.v5.json`, import.meta.url)));
  assert.deepEqual(staleEvidence(file, recipe), []);
  const edited = (id) => (id === 'rose_gift' ? { ...recipe(id), revision: 999 } : recipe(id));
  assert.deepEqual(staleEvidence(file, edited), ['rose_gift']);
  for (const [id, themes] of Object.entries(file.effects)) {
    for (const [theme, effect] of Object.entries(themes)) assert.equal(effect.renderer, 'compositor', `${id} ${theme}`);
  }
});
