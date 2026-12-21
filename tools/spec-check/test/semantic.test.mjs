// Every semantic rule (docs/recipes/RECIPE_VALIDATION.md) has at least one failing case here.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadSpec, readJSON, validateRecipe } from '../src/load.mjs';

const spec = loadSpec();
const base = () => ({
  format: 'halo-emoji.recipe',
  schema: 5,
  id: 'example.minimal_snow',
  meta: { name: 'Minimal Snow', category: 'nature', revision: 1, origin: 'human' },
  requires: {
    registry: 26,
    capabilities: ['emoji.character', 'shape.flake'],
    fallback: 'none',
  },
  characters: [{ id: 'hero', emoji: '❄️', at: [0.5, 0.5] }],
  visual: {
    layers: [{
      shape: 'flake',
      layer: 'front',
      count: 24,
      colors: ['#ffffff'],
      emitter: { type: 'area', x: [0, 1], y: [-0.1, 0] },
      velocity: { x: [-15, 15], y: [40, 80] },
      timing: { delay: [0, 1], life: 2.5 },
      size: [6, 12],
      modifiers: {},
    }],
  },
});
const rules = (recipe) => validateRecipe(recipe, spec).problems.map((p) => p.rule);

test('the minimal example is valid and playable on iOS only (no Web recipe interpreter yet)', () => {
  const result = validateRecipe(base(), spec);
  assert.equal(result.ok, true, JSON.stringify(result.problems));
  assert.deepEqual(result.playable, { ios: true, web: false });
});

test('schema: unknown top-level keys are rejected', () => {
  const r = base();
  r.script = 'alert(1)';
  assert.deepEqual([...new Set(rules(r))], ['schema']);
});

test('schema: assets are reserved and must be empty', () => {
  const r = base();
  r.assets = [{ url: 'https://example.com/a.png' }];
  assert.ok(rules(r).includes('schema'));
});

test('S1: an unregistered shape, sound or material is rejected', () => {
  const r = base();
  r.visual.layers[0].shape = 'dragon';
  r.visual.layers[0].material = 'plasma';
  r.audio = { cues: [{ t: 0, sound: 'laser9000', intensity: 0.5 }] };
  assert.deepEqual(rules(r), ['S1', 'S1', 'S1']);
});

test('S2: a shape on a layer that does not draw it is rejected', () => {
  const r = base();
  r.visual.layers[0].layer = 'back';
  assert.deepEqual(rules(r), ['S2']);
});

test('S3: references to undefined beats, acts and curves are rejected', () => {
  const r = base();
  r.requires.capabilities.push('pass.lens');
  r.visual.layers[0].timing.start = { at: 'drop' };
  r.visual.passes = [{ kind: 'lens', radius: { ref: 'nope' }, start: { act: 'missing' } }];
  assert.deepEqual(rules(r), ['S3', 'S3', 'S3']);
});

test('S1/S5/S18: an emblem is rejected in Schema 5 and unknown variants fail S1/S5', () => {
  const r = base();
  r.visual.layers[0].shape = 'emblem.crown';
  assert.ok(rules(r).includes('S18'));
  r.visual.layers[0].shape = 'emblem';
  assert.ok(rules(r).includes('S5'));
  r.visual.layers[0].shape = 'emblem.dragon';
  assert.ok(rules(r).includes('S1') && rules(r).includes('S18'));
  r.visual.layers[0].shape = 'heart';
  r.visual.layers[0].entrance = 'none';
  assert.ok(rules(r).includes('S5'));
});

test('S5: emitter/velocity combinations must agree', () => {
  const r = base();
  r.visual.layers[0].velocity = { speed: [1, 2] };
  r.visual.layers.push({ ...structuredClone(r.visual.layers[0]), emitter: { type: 'touch' }, velocity: undefined });
  delete r.visual.layers[1].velocity;
  assert.deepEqual(rules(r), ['S5', 'S5']);
});

test('S5/schema: depth is bounded to 0…1 and only for stage layers', () => {
  const r = base();
  r.requires.capabilities.push('modifier.depth', 'interaction.tap');
  r.visual.layers[0].modifiers.depth = [0.2, 1];
  assert.deepEqual(rules(r), []);
  r.visual.layers[0].modifiers.depth = [0, 1.5];
  assert.ok(rules(r).includes('schema'));
  r.visual.layers[0].modifiers.depth = [0, 1];
  const touch = { ...structuredClone(r.visual.layers[0]), emitter: { type: 'touch' }, velocity: { speed: 50, angle: [0, 6.28] } };
  r.interaction = [{ on: 'tap', layer: touch }];
  assert.deepEqual(rules(r), ['S5']);
});

test('S8: jitter beyond the recognisability bounds is rejected', () => {
  const r = base();
  r.requires.capabilities.push('audio.tracks', 'audio.sound.chime');
  r.audio = { tracks: [{ events: [{ t: 0, sound: 'chime', pitch: [0.5, 2], timingJitter: 0.2 }] }] };
  assert.deepEqual(rules(r), ['S8', 'S8']);
});

test('S9: continuous haptics beyond the comfort budget are rejected unless optional', () => {
  const r = base();
  r.requires.capabilities.push('haptic.rumble');
  r.haptics = { tracks: [{ events: [{ t: 0, kind: 'rumble', intensity: 1, duration: 2 }] }] };
  assert.deepEqual(rules(r), ['S9']);
  r.haptics.tracks[0].events[0].optional = true;
  assert.deepEqual(rules(r), []);
});

test('S10: audio tracks cannot be combined with a time remap', () => {
  const r = base();
  r.requires.capabilities.push('timeline.remap', 'audio.tracks', 'audio.sound.chime');
  r.timeline = { remap: [[0, 0], [2, 1]] };
  r.audio = { tracks: [{ events: [{ t: 0, sound: 'chime' }] }] };
  assert.deepEqual(rules(r), ['S10']);
});

test('S11: variation beyond the hard ceilings is rejected', () => {
  const r = base();
  r.variation = { hue: 90, energy: [0.2, 3] };
  assert.deepEqual(rules(r), ['S11', 'S11']);
});

test('S12: content past the 5 second cap is rejected', () => {
  const r = base();
  r.visual.layers[0].timing.life = [4, 6];
  assert.deepEqual(rules(r), ['S12']);
});

test('S13: declared capabilities must cover what is used', () => {
  const r = base();
  r.requires = { capabilities: ['shape.flake'] };
  assert.deepEqual([...new Set(rules(r))], ['S13']);
});
