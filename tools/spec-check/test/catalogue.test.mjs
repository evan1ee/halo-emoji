import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkCatalogue } from '../src/catalogue.mjs';

const base = () => ({
  format: 'halo-fx-catalogue',
  version: 1,
  categories: [{ id: 'love', name: 'Love' }],
  effects: [{ id: 'kiss_burst', emoji: '😘', name: 'Kiss', category: 'love', meaning: 'Kisses', engines: ['particle', 'audio'],
    recipeVersion: 1, status: 'implemented' }],
});
const recipe = { id: 'kiss_burst', name: 'Kiss', category: 'love', version: 1, cues: [], haptics: [],
  audio: { tracks: [{ events: [{ t: 0, sound: 'kissPop' }] }] } };

test('a consistent catalogue has no problems', () => {
  assert.deepEqual(checkCatalogue(base(), [recipe]), []);
});

test('an engine that does not exist is refused', () => {
  const c = base();
  c.effects[0].engines.push('fluid');
  assert.match(checkCatalogue(c, [recipe]).join(), /engine fluid does not exist/);
});

test('implemented needs a recipe with the same name, category and version', () => {
  assert.match(checkCatalogue(base(), []).join(), /no recipe has this id/);
  assert.match(checkCatalogue(base(), [{ ...recipe, version: 2 }]).join(), /version 2/);
  assert.match(checkCatalogue(base(), [{ ...recipe, name: 'Kisses' }]).join(), /name/);
});

test('audio and haptic claims must match the recipe', () => {
  const c = base();
  c.effects[0].engines.push('haptic');
  assert.match(checkCatalogue(c, [recipe]).join(), /haptic/);
});

test('specified entries need no recipe; ids and emoji are unique', () => {
  const c = base();
  c.effects[0].status = 'specified';
  c.effects.push({ ...c.effects[0] });
  const problems = checkCatalogue(c, []).join();
  assert.match(problems, /duplicate id/);
  assert.match(problems, /already used/);
});
