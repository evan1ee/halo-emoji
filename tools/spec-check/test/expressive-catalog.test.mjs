import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { ROOT, loadSpec, readJSON, validateRecipe } from '../src/load.mjs';
import { fieldPaths } from '../src/schema-paths.mjs';
import { NON_RUNTIME, buildProbes, probeRecipe } from '../src/probes.mjs';
import { buildCatalog, taxonomyProblems } from '../src/capability-catalog.mjs';
import { apart, judge, movement } from '../src/felt.mjs';
import { TOUCH_LIMITS, inertFields, silentDrops, usesOf } from '../src/silent-drops.mjs';

const spec = loadSpec();
const readText = (path) => readFileSync(`${ROOT}/${path}`, 'utf8');
const schema = readJSON('spec/recipe/v5/recipe.schema.json'), registry = readJSON('spec/capabilities/registry.json'), taxonomy = readJSON('spec/capabilities/taxonomy.json');
const evidence = readJSON('spec/conformance/expressive/evidence.json');
const felt = readJSON('spec/conformance/expressive/felt.json');
const unseen = { fields: readJSON('spec/conformance/expressive/unseen-fields.json'), capabilities: readJSON('spec/conformance/expressive/unseen-capabilities.json') };
const probes = buildProbes({ schema, registry, taxonomy });
const problemsOf = (recipe) => validateRecipe(recipe, spec).problems.filter((p) => !p.path.startsWith('/requires'));

test('every Schema 5 field has a probe or a reason not to', () => {
  const probed = new Set([...probes.fields, ...probes.refusals].map((p) => p.id));
  const excused = (path) => Object.keys(NON_RUNTIME).some((n) => path === n || path.startsWith(`${n}.`) || path.startsWith(`${n}[`));
  const paths = fieldPaths(schema).map((p) => p.path);
  assert.deepEqual(paths.filter((p) => !probed.has(p) && !excused(p)), [], 'fields nobody measures');
  assert.deepEqual([...probed].filter((id) => !paths.includes(id)), [], 'probes for fields that do not exist');
});

test('every recipe-addressable capability has a probe', () => {
  const probed = new Set(probes.capabilities.map((p) => p.id));
  const missing = registry.capabilities.filter((c) => c.platforms.ios === 'recipe' && !probed.has(c.id) && !c.id.startsWith('shape.emblem') && c.kind !== 'quality-tier').map((c) => c.id);
  assert.deepEqual(missing, []);
});

test('both sides of every probe are recipes an author could write', () => {
  for (const section of ['fields', 'times', 'eases', 'params', 'casting', 'capabilities']) for (const probe of probes[section]) for (const side of ['a', 'b']) {
    assert.deepEqual(problemsOf(probeRecipe(probes, probe, side).recipe), [], `${section}/${probe.id} (${side})`);
  }
});

test('unknown labels and keys a host cannot carry are refused with their rule', () => {
  for (const probe of probes.refusals) {
    assert.deepEqual(problemsOf(probeRecipe(probes, probe, 'a').recipe), [], `${probe.id} (a)`);
    assert.ok(problemsOf(probeRecipe(probes, probe, 'b').recipe).some((p) => p.rule === probe.rule), `${probe.id} must be refused by ${probe.rule}`);
  }
});

test('the catalog grades every capability from evidence', () => {
  assert.deepEqual(taxonomyProblems({ registry, taxonomy }), []);
  const catalog = buildCatalog({ schema, registry, taxonomy, evidence, unseen, felt, probes });
  assert.deepEqual(catalog.capabilities.map((c) => c.id), registry.capabilities.map((c) => c.id));
  const status = Object.fromEntries(catalog.capabilities.map((c) => [c.id, c.status]));
  assert.equal(status['simulation.gpu-live'], 'planned');
  assert.equal(status['shape.emblem.rose'], 'unsupported');
  for (const c of catalog.capabilities) {
    assert.ok(c.status !== 'partial' || c.caveats?.length, `${c.id} is partial without saying why`);
    for (const p of c.parameters) assert.ok(catalog.parameters[p], `${c.id}: unknown parameter ${p}`);
  }
  // A capability that stops doing anything must lose its grade.
  const broken = structuredClone(evidence);
  broken.changes.capabilities['motion.orbit'] = [];
  assert.equal(buildCatalog({ schema, registry, taxonomy, evidence: broken, unseen, felt, probes }).capabilities.find((c) => c.id === 'motion.orbit').status, 'partial');
});

test('touch is graded from a phone recording, and only while its probe is the recorded one', () => {
  const graded = (recording) => Object.fromEntries(buildCatalog({ schema, registry, taxonomy, evidence, unseen, felt: recording, probes }).capabilities.filter((c) => c.id.startsWith('haptic')).map((c) => [c.id, c]));
  const now = graded(felt);
  for (const [id, c] of Object.entries(now)) assert.equal(c.status, felt.touches[id]?.observed ? 'verified' : 'undertested', id);
  const [id] = Object.entries(felt.touches).find(([, t]) => t.observed);
  const other = (change) => graded({ ...felt, touches: { ...felt.touches, [id]: { ...felt.touches[id], ...change } } })[id];
  assert.equal(other({ probe: 'another' }).status, 'undertested', 'a changed probe needs a new recording');
  const still = other({ observed: false, moves: false });
  assert.equal(still.status, 'undertested');
  assert.ok(still.caveats.some((t) => /more than silence/.test(t)));
  assert.equal(graded({ ...felt, touches: {} })[id].status, 'undertested', 'without a recording, the plan alone is not enough');
});

test('a touch is recognised by movement above silence and apart from its neighbour', () => {
  // 100 samples a second: gravity, a little noise, and a buzz of `size` milli-g from 0.4 s for half a second.
  const show = (size, seed) => Array.from({ length: 200 }, (_, i) => {
    const t = i / 100, noise = Math.sin(i * 12.9898 + seed) * 0.0005, on = t >= 0.4 && t < 0.9 ? (size / 1000) * Math.sin(i * 2.1 + seed) : 0;
    return [t, noise, noise, -1 + noise + on];
  });
  const plays = (size, first) => [1, 2, 3, 4, 5, 6].map((n) => movement(show(size * (1 + n / 100), first + n), { t: 0.4, duration: 0.5 }));
  const all = { silence: plays(0, 0), 'haptic.tap': plays(20, 10), 'haptic.style.medium': plays(20, 20), 'haptic.style.light': plays(6, 30), 'haptic.style.heavy': plays(20, 20), 'haptic.style.soft': plays(0, 40) };
  const found = judge(all, probes);
  assert.equal(found['haptic.tap'].observed, true);
  assert.equal(found['haptic.style.light'].observed, true);
  assert.deepEqual(found['haptic.style.light'].differsIn.includes('peak'), true);
  assert.equal(found['haptic.style.heavy'].observed, false, 'it moves the phone exactly like its neighbour');
  assert.equal(found['haptic.style.heavy'].moves, true);
  assert.equal(found['haptic.style.soft'].observed, false, 'no more than silence');
  assert.equal(apart([1, 2, 3], [3, 4]), false);
});

test('curated FX and action parameters are the ones the runtime reads', () => {
  const read = (file) => readText(`packages/ios/Sources/HaloFXCore/${file}`);
  const fx = new Set([...read('FXLibrary.swift').matchAll(/\b(?:num|int|flag)\("(\w+)"\)/g)].map((m) => m[1]));
  const action = new Set(['InteractionLibrary.swift', 'EffectRecipeV5+Templates.swift'].flatMap((f) => [...read(f).matchAll(/params\["(\w+)"\]/g)].map((m) => m[1])));
  const declared = (prefix) => new Set(Object.entries(taxonomy.params).filter(([id]) => id.startsWith(prefix)).flatMap(([, p]) => Object.keys(p)));
  assert.deepEqual([...declared('fx.')].sort(), [...fx].sort());
  assert.deepEqual([...declared('interaction.')].sort(), [...action].sort());
});

test('silent drops are found where they are written', () => {
  const recipe = {
    characters: [{ id: 'a', start: { at: 'drop' }, keyframes: [{ t: { on: 'x' } }] }],
    stage: { camera: { zoom: { curve: [[0, 1], [{ on: 'x' }, 2, 'elastic']] } } },
    actions: [{ kind: 'interaction.action.attack', actor: 'a', target: 'b', from: 'b', start: 0, duration: 1 }],
    fx: [{ fx: 'fx.fire.smoke', params: { density: 3, count: 4 } }],
    visual: {
      fields: [{ vortices: [{ at: [0.5, 0.5], strength: 40, radius: 0.5 }], layer: { shape: 'spark', stretch: 2, curves: {} } }],
      layers: [{ shape: 'bolt' }, { shape: 'smoke', stretch: 2 }], lights: [{ rim: 1 }],
    },
    haptics: { gain: 0.5, tracks: [{ events: [{ t: 0, kind: 'impact', style: 'heavy' }] }] },
  };
  assert.deepEqual(silentDrops(recipe, evidence, taxonomy).map((d) => d.path).sort(), [
    '/actions/0/from', '/fx/0/params/density', '/visual/fields/0/vortices/0/radius', '/visual/layers/1/stretch',
  ]);
  // What the evidence says is ignored is reported, so a field that stops playing warns again.
  const broken = structuredClone(evidence);
  broken.changes.fields['haptics.tracks[].events[].style'] = [];
  broken.changes.times['characters[].start {beat}'] = ['characters'];
  broken.changes.eases['stage.camera (curve ease) elastic'] = ['dropped'];
  const again = silentDrops(recipe, broken, taxonomy).map((d) => d.path);
  for (const path of ['/haptics/tracks/0/events/0/style', '/characters/0/start', '/stage/camera/zoom/curve/1/2']) assert.ok(again.includes(path), path);
  assert.deepEqual(usesOf({ a: [{ b: 1 }, {}] }, 'a[].b'), [{ value: 1, at: '/a/0/b' }]);
});

test('more touches than a show plays are warned about, by the limits the runtime has', () => {
  const engine = readText('packages/ios/Sources/HaloFXHaptics/EffectHapticsEngine.swift');
  assert.match(engine, new RegExp(`let limit = ${TOUCH_LIMITS.all}\\b`));
  assert.match(engine, new RegExp(`let curvedLimit = ${TOUCH_LIMITS.curved}\\b`));
  const curves = { intensity: { curve: [[0, 0.2], [0.2, 1]] } };
  const lost = (n, touch) => silentDrops({ haptics: { tracks: [{ events: Array.from({ length: n }, (_, i) => ({ t: i / 4, ...touch })) }] } }, evidence, taxonomy).map((d) => d.path);
  for (const [most, touch] of [[TOUCH_LIMITS.all, { kind: 'tap' }], [TOUCH_LIMITS.curved, { kind: 'rumble', duration: 0.2, curves }]]) {
    assert.deepEqual(lost(most, touch), []);
    assert.deepEqual(lost(most + 1, touch), ['/haptics']);
  }
});

/** Every shipped recipe plays all it asks for. */
test('the library loses nothing', () => {
  const found = new Map();
  for (const file of readdirSync(`${ROOT}/recipes/library`).filter((f) => f.endsWith('.v5.json'))) {
    const lost = silentDrops(readJSON(`recipes/library/${file}`), evidence, taxonomy);
    if (lost.length) found.set(file, lost);
  }
  assert.deepEqual([...found], []);
});

test('every reference, ease and drawn capability plays', () => {
  assert.deepEqual(Object.entries(evidence.changes.times).filter(([, parts]) => parts.length), [], 'time references that play unlike their seconds');
  assert.deepEqual(Object.entries(evidence.changes.eases).filter(([, parts]) => ['dropped', 'refused'].includes(parts[0])), [], 'eases a curve loses');
  assert.deepEqual(unseen.capabilities.unseen, [], 'capabilities nobody can see');
  assert.deepEqual(inertFields(evidence), [], 'fields that change nothing');
});
