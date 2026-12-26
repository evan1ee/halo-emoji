// Semantic rules for what the cinematic architecture added to schema 5: templates, time references everywhere, lights,
// force fields, sub-emitters and the camera. Each case is a recipe the runtime could not play as written.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';
import { loadSpec, readJSON, validateRecipe } from '../src/load.mjs';
import { familySize } from '../src/semantic.mjs';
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
    characters: properties.characters.maxItems, expressions: properties.expressions.maxItems, actions: properties.actions.maxItems, fx: properties.fx.maxItems,
    'visual.shapes': visual.shapes.maxItems, 'visual.passes': visual.passes.maxItems, 'visual.layers': visual.layers.maxItems, 'visual.lights': visual.lights.maxItems,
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

test('S5/S19/S20: layers attached to characters and events play as written or are refused', () => {
  const hero = { character: 'hero' };
  const attach = (change) => {
    const r = {
      format: 'halo-emoji.recipe', schema: 5, id: 'ai.anchors', meta: { name: 'Anchors', origin: 'ai' },
      requires: { registry: 21, capabilities: ['emoji.character', 'shape.spark', 'visual.layerAnchors'] },
      characters: [{ id: 'hero', emoji: '🦊', at: [0.2, 0.6], start: 0, duration: 3 }],
      visual: { layers: [{ shape: 'spark', layer: 'light', count: 10, colors: ['#ffd040'], emitter: { type: 'point', at: hero, follow: true }, timing: { delay: 0, life: 1 }, size: 8 }] },
    };
    change(r, r.visual.layers[0]);
    return validateRecipe(r, spec).problems.filter((p) => p.rule !== 'S13').map((p) => `${p.rule} ${p.path}`);
  };
  const at = '/visual/layers/0';
  assert.deepEqual(attach(() => {}), []);
  assert.deepEqual(attach((r, l) => { l.motion = { type: 'orbit', radius: 40, spinRate: 2 }; }), []);
  assert.deepEqual(attach((r, l) => { l.emitter = { type: 'point', at: [0.5, 0.9] }; l.motion = { type: 'homing', to: hero }; }), []);
  assert.deepEqual(attach((r, l) => { l.emitter.at = { character: 'ghost' }; }), [`S19 ${at}/emitter/at`]);
  assert.deepEqual(attach((r, l) => { l.emitter = { type: 'point', at: { event: 'ghost' } }; }), [`S20 ${at}/emitter/at`]);
  assert.deepEqual(attach((r, l) => { l.emitter.at = [0.5, 0.5]; }), [`S5 ${at}/emitter/follow`]);
  for (const motion of [{ type: 'homing', to: [0.5, 0.1] }, { type: 'spring', to: hero, stiffness: 9, damping: 3 }, { type: 'bounce', floor: 0.8, restitution: 0.5 }]) {
    assert.deepEqual(attach((r, l) => { l.motion = motion; }), [`S5 ${at}/emitter/follow`]);
  }
  assert.deepEqual(attach((r, l) => { r.visual.forceFields = [{ id: 'wind', wind: [60, 0] }]; l.forceField = 'wind'; }), [`S5 ${at}/emitter/follow`]);
  assert.deepEqual(attach((r, l) => { r.visual = { fields: [{ wind: [10, 0], layer: l }] }; }), ['S5 /visual/fields/0/layer/emitter/at']);
  assert.deepEqual(attach((r, l) => { l.emitter = { type: 'touch' }; l.motion = { type: 'homing', to: hero }; r.interaction = [{ on: 'tap', layer: l }]; delete r.visual; }), ['S5 /interaction/0/layer/motion/to']);
  // The capability must be declared, so a runtime that cannot attach plays the fallback instead of half the recipe.
  const undeclared = validateRecipe({ ...readJSON('spec/conformance/expressive/concepts/aura.json'), requires: { capabilities: [] } }, spec).problems;
  assert.ok(undeclared.some((p) => p.rule === 'S13' && p.message.includes('visual.layerAnchors')));
});

// Registry 22: what the Swift runtime is held to by the same files and the same cases.
const scene = (parts) => ({ format: 'halo-emoji.recipe', schema: 5, id: 'ai.scene', meta: { name: 'Scene', origin: 'ai' },
  characters: [{ id: 'a', emoji: '🦊', at: [0.3, 0.6] }, { id: 'b', emoji: '🐻', at: [0.7, 0.6] }, { id: 'c', emoji: '🐲', at: [0.5, 0.3] }], ...parts });
const rules = (parts) => validateRecipe(scene(parts), spec).problems.filter((p) => p.rule !== 'S13').map((p) => `${p.rule} ${p.path}`);
const rain = (extra = {}, motion = {}) => ({ shape: 'spark', layer: 'light', count: 12, colors: ['#ffffff'], emitter: { type: 'area', x: [0.3, 0.7], y: [0.1, 0.3] },
  timing: { delay: [0, 0.2], life: 1.5 }, size: 5, velocity: { x: [0, 0], y: [60, 80] }, forces: { gravity: 900 }, motion: { type: 'bounce', floor: 0.8, restitution: 0.3, ...motion }, ...extra });

test('families.json: both validators count a layer and its generations alike (S22)', () => {
  for (const { name, live, total, refused, layer } of readJSON('spec/conformance/expressive/families.json').cases) {
    assert.deepEqual(familySize(layer), { live, total }, name);
    const full = { shape: 'spark', layer: 'light', colors: ['#ffffff'], emitter: { type: 'point', at: [0.5, 0.5] }, size: 4, fixedCount: true, ...layer };
    assert.equal(rules({ visual: { layers: [full] } }).some((p) => p.startsWith('S22')), !!refused, name);
  }
});

test('expansions.json: templates, repeats and beats expand to the same recipe in both validators', () => {
  for (const { name, recipe, expanded } of readJSON('spec/conformance/expressive/expansions.json').cases) {
    const { templates, instances, ...rest } = JSON.parse(JSON.stringify(expandTemplates(recipe).recipe));
    assert.deepEqual(rest, expanded, name);
  }
});

test('S20: an event is announced once, and nothing waits for itself', () => {
  const jump = (start) => ({ kind: 'interaction.move.jump', actor: 'a', start, duration: 0.4 });
  const onA = (extra) => rain({ emitter: { type: 'point', at: { character: 'a' } }, velocity: { speed: [60, 80], angle: [1.5, 1.6] }, ...extra }, { emits: 'landed' });
  assert.deepEqual(rules({ visual: { layers: [onA()] }, actions: [jump({ on: 'landed' })] }), [], 'reacting to it is fine');
  assert.ok(rules({ visual: { layers: [onA()] }, actions: [jump({ on: 'landed', offset: -0.2 })] }).some((p) => p.startsWith('S20')), 'starting ahead of it is not');
  assert.ok(rules({ visual: { layers: [onA()] }, actions: [jump({ on: 'landed', offset: -0.2 }), jump({ on: 'landed' })] }).some((p) => p.startsWith('S20')), 'whatever else also reacts');
  assert.ok(rules({ visual: { layers: [rain({ timing: { start: { on: 'landed' }, delay: 0, life: 1 } }, { emits: 'landed' })] } }).some((p) => p.startsWith('S20')));
  assert.ok(rules({ visual: { layers: [rain({}, { emits: 'x' }), rain({}, { emits: 'x' })] } }).some((p) => p.startsWith('S20')));
  assert.ok(rules({ actions: [jump({ on: 'nobody' })] }).some((p) => p.startsWith('S20')));
});

test('S19: a hand-over needs the characters it is about', () => {
  const casts = { absorb: { actor: 'a', target: 'b' }, shield: { actor: 'a', target: 'b' }, merge: { actors: ['a', 'b'], target: 'c' }, split: { actor: 'a', actors: ['b', 'c'] },
    carry: { actor: 'a', target: 'b', to: [0.5, 0.8] }, throw: { actor: 'a', target: 'b', to: [0.5, 0.8] } };
  for (const [name, cast] of Object.entries(casts)) {
    const act = (c) => rules({ actions: [{ kind: `interaction.action.${name}`, start: 0.2, duration: 1, ...c }] });
    assert.deepEqual(act(cast), [], name);
    for (const bad of [{ actor: 'a' }, { actor: 'a', target: 'a', to: [0.5, 0.5] }, { actors: ['a', 'b'] }, { actor: 'a', actors: ['a', 'b'] }, { actors: ['a', 'b'], target: 'b' }]) {
      assert.ok(act(bad).some((p) => p.startsWith('S19')), `${name} with ${JSON.stringify(bad)}`);
    }
  }
});

test('S5: a grown shape refuses the fields it would ignore', () => {
  const shape = (s) => rules({ visual: { shapes: [{ life: 1, ...s }] } });
  assert.deepEqual(shape({ shape: 'bloom', blade: 'leaf', whorls: 2, tilt: 1, at: { character: 'a' } }), []);
  assert.deepEqual(shape({ shape: 'unfold', mirror: true, spread: 2, flap: 0.3, open: { curve: [[0, 0], [1, 1]] } }), []);
  for (const bad of [{ shape: 'bloom', mirror: true }, { shape: 'unfold', tilt: 1 }, { shape: 'unfold', whorls: 2 }, { shape: 'ring', count: 4 }, { shape: 'bloom', colors: ['#ff0000', '#00ff00', '#0000ff'] }]) {
    assert.ok(shape(bad).some((p) => p.startsWith('S5')), JSON.stringify(bad));
  }
});

test('the concept scenes are valid', () => {
  for (const name of fs.readdirSync(new URL('../../../spec/conformance/expressive/concepts/', import.meta.url)).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5))) {
    assert.deepEqual(validateRecipe(readJSON(`spec/conformance/expressive/concepts/${name}.json`), spec).problems, [], name);
  }
});

test('every rule: the same verdicts as the Swift reader (scene-rules.json)', () => {
  const { head, cases } = readJSON('spec/conformance/expressive/scene-rules.json');
  for (const { name, body, problems: expected } of cases) {
    const found = validateRecipe({ ...head, ...body }, spec).problems.map((p) => `${p.rule} ${p.path}`);
    assert.deepEqual([...new Set(found)].sort(), [...expected].sort(), name);
  }
});

test('a recipe asks for exactly the scene capabilities it uses', () => {
  const scene = readJSON('spec/conformance/expressive/concepts/lagoon.json'), flyby = readJSON('spec/conformance/expressive/concepts/flyby.json'), angler = readJSON('spec/conformance/expressive/concepts/angler.json');
  const used = (r) => [...validateRecipe(r, spec).capabilities];
  for (const id of ['visual.colliders', 'visual.masks', 'visual.liquid', 'stage.camera-depth']) assert.ok(used(scene).includes(id), id);
  for (const id of ['visual.chains', 'visual.liquid', 'stage.camera-depth']) assert.ok(used(angler).includes(id), id);
  for (const id of ['audio.motion', 'audio.ducking', 'haptics.curves']) assert.ok(used(flyby).includes(id), id);
  const plain = { ...base(), audio: { tracks: [{ role: 'impact', events: [{ t: 1, sound: 'boom', gain: 0.5 }] }] } };
  for (const id of ['visual.colliders', 'visual.masks', 'visual.liquid', 'visual.chains', 'stage.camera-depth', 'audio.motion', 'audio.ducking', 'haptics.curves']) assert.ok(!used(plain).includes(id), id);
});
