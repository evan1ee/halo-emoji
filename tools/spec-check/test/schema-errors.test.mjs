// Schema errors are summarised so an author (or an AI agent) gets one actionable line per mistake.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { loadSpec, validateRecipe } from '../src/load.mjs';

const spec = loadSpec();
const recipe = (motion) => ({
  format: 'halo-emoji.recipe', schema: 5, id: 'test.schema_errors', meta: { name: 'Errors', summary: 'Schema error summaries.' },
  characters: [{ id: 'a', role: 'lead', emoji: '🙂', at: [0.5, 0.5] }],
  visual: { layers: [{ shape: 'spark', layer: 'light', count: 3, colors: ['#ffffff'], emitter: { type: 'point', at: [0.5, 0.5] }, timing: { delay: [0, 0], life: [1, 1] }, size: [2, 2], motion }] },
});

test('a type-discriminated oneOf reports only the chosen branch', () => {
  const { ok, problems } = validateRecipe(recipe({ type: 'orbit', center: [0.5, 0.5], radius: [1, 2] }), spec);
  assert.equal(ok, false);
  assert.deepEqual(problems, [{ rule: 'schema', path: '/visual/layers/0/motion', message: 'must NOT have additional property `center`' }]);
});

test('an unknown discriminator lists the allowed types once', () => {
  const { problems } = validateRecipe(recipe({ type: 'spiral', radius: [1, 2] }), spec);
  assert.equal(problems.length, 1);
  assert.equal(problems[0].path, '/visual/layers/0/motion/type');
  assert.match(problems[0].message, /^must be one of: ballistic, wave, orbit/);
});

test('missing fields of the chosen branch are named; enums list their values', () => {
  const { problems } = validateRecipe(recipe({ type: 'wave' }), spec);
  assert.deepEqual(problems.map((p) => p.message), ["must have required property 'amplitude'", "must have required property 'frequency'"]);
  const bad = recipe({ type: 'ballistic' });
  bad.audio = { tracks: [{ role: 'melody', events: [{ t: 0, sound: 'pop' }] }] };
  const enumProblem = validateRecipe(bad, spec).problems.find((p) => p.path === '/audio/tracks/0/role');
  assert.match(enumProblem.message, /^must be one of: impact, buildup, ambient, detail$/);
});
