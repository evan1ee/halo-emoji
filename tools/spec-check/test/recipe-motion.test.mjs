import test from 'node:test';
import assert from 'node:assert/strict';
import { loadSpec, validateRecipe } from '../src/load.mjs';

const spec = loadSpec();

function makeMotionRecipe(id, capability, motion) {
  return {
    format: 'halo-emoji.recipe',
    schema: 5,
    id,
    meta: { name: `Motion ${id}`, category: 'reaction', revision: 1, origin: 'human' },
    requires: {
      runtime: '>=0.2',
      registry: spec.registry.registry,
      capabilities: ['emoji.character', 'shape.spark', 'audio.space.studio', capability],
      fallback: 'none',
    },
    stage: { space: 'studio' },
    characters: [{ id: 'hero', emoji: '✨', at: [0.5, 0.5] }],
    visual: {
      layers: [
        {
          shape: 'spark',
          layer: 'light',
          count: 8,
          emitter: { type: 'area', x: [0.2, 0.8], y: [0.2, 0.4] },
          velocity: { x: [-20, 20], y: [0, 20] },
          colors: ['#FFAA33'],
          timing: { delay: [0, 0.2], life: [1.0, 1.4] },
          size: [4, 6],
          motion,
        },
      ],
    },
  };
}

test('all five newly exposed motion capabilities validate and are iOS-playable', () => {
  const cases = [
    ['homing', 'motion.homing', { type: 'homing', to: [0.5, 0.2], arcHeight: 50 }],
    ['bounce', 'motion.bounce', { type: 'bounce', floor: 0.9, restitution: 0.6 }],
    ['fig8', 'motion.figureEight', { type: 'figureEight', center: [0.5, 0.5], radiusX: 70, radiusY: 35, rate: 1.8 }],
    ['bezier', 'motion.bezier', { type: 'bezier', control1: [0.2, 0.1], control2: [0.8, 0.9], to: [0.9, 0.5] }],
    ['gust', 'motion.gust', { type: 'gust', strength: 60, rate: 1.25, lag: 0.006 }],
  ];
  for (const [id, cap, motion] of cases) {
    const res = validateRecipe(makeMotionRecipe(id, cap, motion), spec);
    assert.equal(res.ok, true, `${id} should validate: ${JSON.stringify(res.problems)}`);
    assert.equal(res.playable.ios, true, `${id} should be playable on iOS`);
  }
});

test('invalid parameters for the five new motions are rejected by schema validation', () => {
  const bad = [
    ['bad_bounce', 'motion.bounce', { type: 'bounce', floor: 0.9, restitution: 0.95 }],
    ['bad_fig8', 'motion.figureEight', { type: 'figureEight', radiusX: 0, radiusY: 30, rate: 1 }],
    ['bad_gust', 'motion.gust', { type: 'gust', strength: 40, rate: 0 }],
    ['bad_bezier', 'motion.bezier', { type: 'bezier', control1: [0.2, 0.2], to: [0.8, 0.8] }],
    ['bad_homing', 'motion.homing', { type: 'homing', to: [0.5, 0.5], arcHeight: 2000 }],
  ];
  for (const [id, cap, motion] of bad) {
    const res = validateRecipe(makeMotionRecipe(id, cap, motion), spec);
    assert.equal(res.ok, false, `${id} should fail validation`);
  }
});

test('S13 rejects undeclared motion capability for newly exposed motions', () => {
  const recipe = makeMotionRecipe('undeclared_homing', 'motion.homing', { type: 'homing', to: [0.5, 0.5] });
  recipe.requires.capabilities = ['shape.spark', 'audio.space.studio'];
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((e) => e.rule === 'S13' && e.message.includes('motion.homing')));
});
