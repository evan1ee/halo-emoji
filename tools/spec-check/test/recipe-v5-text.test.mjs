import test from 'node:test';
import assert from 'node:assert/strict';
import { loadSpec, validateRecipe } from '../src/load.mjs';

const spec = loadSpec();

function makeV5TextRecipe(textBlock, includeCapability = true) {
  return {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'test.v5_text',
    meta: { name: 'V5 Text Test', origin: 'human' },
    requires: {
      registry: spec.registry.registry,
      capabilities: includeCapability ? ['emoji.character', 'text.formation'] : ['emoji.character'],
      fallback: 'none',
    },
    characters: [{ id: 'hero', emoji: '🎉', at: [0.5, 0.5], scale: 1.1, start: 0, duration: 2.5 }],
    visual: { text: textBlock },
  };
}

test('Schema 5 visual.text accepts inline custom parameters without requiring profile', () => {
  const res = validateRecipe(makeV5TextRecipe({
    shape: 'spark',
    spawn: 'burst',
    hold: 'shimmer',
    disperse: 'crackle',
    colors: ['#FFD166', '#FF4D8D'],
    additive: true,
    minBackdrop: 0.45,
  }), spec);
  assert.equal(res.ok, true, JSON.stringify(res.problems));
  assert.equal(res.playable.ios, true);
});

test('Schema 5 visual.text accepts profile borrow with partial inline overrides', () => {
  const res = validateRecipe(makeV5TextRecipe({ profile: 'fireworks', shape: 'star' }), spec);
  assert.equal(res.ok, true, JSON.stringify(res.problems));
});

test('Schema 5 visual.text rejects empty object, invalid shape, and undeclared text.formation', () => {
  assert.equal(validateRecipe(makeV5TextRecipe({}), spec).ok, false);
  assert.equal(validateRecipe(makeV5TextRecipe({ shape: 'not_a_shape' }), spec).ok, false);
  const missingCap = validateRecipe(makeV5TextRecipe({ shape: 'heart' }, false), spec);
  assert.equal(missingCap.ok, false);
  assert.ok(missingCap.problems.some((p) => p.rule === 'S13' && p.message.includes('text.formation')));
});
