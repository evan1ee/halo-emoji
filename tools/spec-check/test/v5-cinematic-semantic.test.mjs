// Semantic rules for what the cinematic architecture added to schema 5: templates, time references everywhere, lights,
// force fields, sub-emitters and the camera. Each case is a recipe the runtime could not play as written.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadSpec, readJSON, validateRecipe } from '../src/load.mjs';
import { EXPANDED_LIMITS, expandTemplates } from '../src/templates.mjs';

const spec = loadSpec();
const base = () => {
  const r = structuredClone(readJSON('recipes/library/firecracker_burst.v5.json'));
  return r;
};
/** `rule path` of every problem after `change`. */
const problems = (change) => {
  const r = base();
  change(r);
  return validateRecipe(r, spec).problems.map((p) => `${p.rule} ${p.path}`);
};

test('the recipe every case starts from is valid', () => assert.deepEqual(problems(() => {}), []));

test('S21: an instance must name a template that exists', () => {
  assert.deepEqual(problems((r) => { r.instances[0].template = 'nope'; }), ['S21 /instances/0/template']);
  assert.deepEqual(problems((r) => { r.instances[0].template = 'constructor'; }), ['S21 /instances/0/template']);
});

test('template contents are checked like the rest of the recipe, once, at their place in the template', () => {
  const found = problems((r) => {
    const t = r.templates.pop_core;
    t.fx[0].fx = 'fx.no.such';
    t.audio[0].sound = 'nosuch';
    t.haptics[0].kind = 'nosuch';
  });
  assert.deepEqual(found, ['S1 /templates/pop_core/fx/0/fx', 'S1 /templates/pop_core/audio/0', 'S1 /templates/pop_core/haptics/0/kind']);
});

test('a template that no instance plays is still checked', () => {
  assert.deepEqual(problems((r) => { r.templates.spare = { audio: [{ t: 0, sound: 'nosuch' }] }; }), ['S1 /templates/spare/audio/0']);
});

test('unknown fields in template audio and haptics are structural errors', () => {
  assert.ok(problems((r) => { r.templates.pop_core.audio[0].volume = 1; }).every((p) => p.startsWith('schema')));
  assert.ok(problems((r) => { delete r.templates.pop_core.haptics[0].kind; }).some((p) => p.startsWith('schema')));
});

test('S12: an instance counts toward the length of the show', () => {
  assert.deepEqual(problems((r) => { r.instances[0].start = 4.9; }), ['S12 /']);
});

test('S3/S20: times inside washes, lights and templates resolve', () => {
  assert.deepEqual(problems((r) => { r.visual.washes = { flashes: [{ t: { on: 'ghost' }, color: '#ffffff', strength: 0.1, life: 0.1 }] }; }),
    ['S20 /visual/washes/flashes/0/t']);
  assert.deepEqual(problems((r) => { r.visual.lights[0].start = { at: 'ghost' }; }), ['S3 /visual/lights/0/start']);
  assert.deepEqual(problems((r) => { r.templates.pop_core.fx[0].start = { at: 'ghost' }; }), ['S3 /templates/pop_core/fx/0/start']);
});

test('S12 hears an event fire at emitsAt, not always halfway', () => {
  const late = (emitsAt) => problems((r) => {
    r.characters[0].id = r.characters[0].id ?? 'hero';
    r.actions = [{ id: 'long', kind: 'interaction.action.celebrate', actor: r.characters[0].id, start: 1, duration: 3.9, emits: 'go', emitsAt }];
    r.requires.capabilities.push('interaction.action.celebrate');
    r.fx = [...(r.fx ?? []), { fx: 'fx.light.glow', at: [0.5, 0.5], start: { on: 'go' }, duration: 1 }];
  });
  assert.deepEqual(late(0.5), []);
  assert.deepEqual(late(1), ['S12 /']);
});

test('S3/S5: force fields and sub-emitters must be able to act', () => {
  assert.deepEqual(problems((r) => { r.visual.layers[1].forceField = 'ghost'; }), ['S3 /visual/layers/1/forceField']);
  assert.deepEqual(problems((r) => { r.visual.forceFields.push(structuredClone(r.visual.forceFields[0])); }), ['S3 /visual/forceFields/1/id']);
  assert.deepEqual(problems((r) => { r.visual.layers[0].subEmitters[0].shape = 'ghost'; }), ['S1 /visual/layers/0/subEmitters/0/shape']);
  assert.deepEqual(problems((r) => { r.visual.layers[0].subEmitters[0].trigger = 'onBounce'; }), ['S5 /visual/layers/0/subEmitters/0/trigger']);
  assert.deepEqual(problems((r) => { r.visual.layers[1].subEmitters = [{ trigger: 'pathHead', count: 2, shape: 'spark', layer: 'light' }]; }),
    ['S5 /visual/layers/1/subEmitters/0/trigger']);
});

test('a force field takes exactly what the runtime reads', () => {
  const field = (change) => problems((r) => change(r.visual.forceFields[0]));
  assert.deepEqual(field((f) => { f.curl.evolve = 1; f.vortices = [{ at: [0.5, 0.5], strength: 80, radius: 60, inflow: 0.4 }]; }), []);
  assert.ok(field((f) => { f.curl.rate = 1; }).some((p) => p.startsWith('schema')));
  assert.ok(field((f) => { delete f.curl.strength; }).some((p) => p.startsWith('schema')));
  assert.ok(field((f) => { f.attractors = [{ at: [0.5, 0.5], strength: 100 }]; }).some((p) => p.startsWith('schema')));
});

test('S13: the cinematic blocks have to be declared', () => {
  for (const id of ['visual.lights', 'visual.forceFields', 'visual.subEmitters', 'stage.camera', 'recipe.templates']) {
    const r = base();
    r.requires.capabilities = r.requires.capabilities.filter((c) => c !== id);
    const found = validateRecipe(r, spec).problems;
    assert.deepEqual(found.map((p) => p.rule), ['S13'], id);
    assert.match(found[0].message, new RegExp(id.replace('.', '\\.')));
  }
});

test('times add up: seconds, beats and acts combine with an event, and two events are refused', () => {
  const source = {
    timeline: { acts: [{ id: 'mid', start: 1, end: 2 }], beats: [{ id: 'drop', t: 0.4 }] },
    templates: { t: { audio: [{ t: 0.1, sound: 'pop' }, { t: { at: 'drop', offset: 0.1 }, sound: 'pop' }, { t: { act: 'mid', u: 0.5 }, sound: 'pop' }] } },
  };
  const times = (start) => expandTemplates({ ...source, instances: [{ template: 't', start }] }).recipe.audio.tracks[0].events.map((e) => e.t);
  const near = (found, wanted) => found.forEach((t, i) => assert.ok(Math.abs((t.offset ?? t) - wanted[i]) < 1e-9, JSON.stringify(found)));
  near(times(1), [1.1, 1.5, 2.5]);
  near(times({ at: 'drop' }), [0.5, 0.9, 1.9]);
  const onEvent = times({ on: 'hit', offset: 0.2 });
  assert.ok(onEvent.every((t) => t.on === 'hit'));
  near(onEvent, [0.3, 0.7, 1.7]);

  const twice = expandTemplates({ templates: { t: { fx: [{ start: { on: 'a' } }] } }, instances: [{ template: 't', start: { on: 'b' } }] });
  assert.deepEqual(twice.problems.map((p) => `${p.rule} ${p.path}`), ['S21 /instances/0/start']);
});

test('S21: templates cannot expand past what the schema allows a recipe to hold', () => {
  const { $defs: d, properties } = readJSON('spec/recipe/v5/recipe.schema.json');
  const visual = d.visual.properties;
  assert.deepEqual(EXPANDED_LIMITS, {
    fx: properties.fx.maxItems, 'visual.layers': visual.layers.maxItems, 'visual.lights': visual.lights.maxItems,
    'visual.washes.vignettes': visual.washes.properties.vignettes.maxItems,
    'visual.washes.flashes': visual.washes.properties.flashes.maxItems,
    'visual.washes.shakes': visual.washes.properties.shakes.maxItems,
    'audio.tracks': d.audio.properties.tracks.maxItems, 'haptics.tracks': d.haptics.properties.tracks.maxItems,
    'audio.events': d.audio.properties.tracks.items.properties.events.maxItems,
    'haptics.events': d.haptics.properties.tracks.items.properties.events.maxItems,
  });
  const light = { at: [0.5, 0.5], color: '#ffffff', intensity: 1, radius: 100, start: 0, end: 0.2 };
  assert.deepEqual(problems((r) => { r.templates.pop_core.lights = [light, light]; }), ['S21 /instances']);
});
