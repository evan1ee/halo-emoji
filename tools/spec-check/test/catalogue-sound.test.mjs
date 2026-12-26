import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, readJSON } from '../src/load.mjs';

const shows = readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).map((f) => readJSON(`recipes/library/${f}`));
const events = (recipe) => recipe.audio.tracks.flatMap((t) => t.events);

test('a catalogue sound is placed on the screen: x runs from 0 (left) to 1 (right), not from -1', () => {
  const off = shows.flatMap((r) => events(r).filter((e) => e.x < 0 || e.x > 1).map((e) => `${r.id}: ${e.sound} at x ${e.x}`));
  assert.deepEqual(off, []);
});

test('every catalogue show has more than its hits: at least two kinds of track', () => {
  const thin = shows.filter((r) => new Set(r.audio.tracks.map((t) => t.role)).size < 2).map((r) => r.id);
  assert.deepEqual(thin, []);
});
