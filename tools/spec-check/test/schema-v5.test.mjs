import assert from 'node:assert/strict';
import test from 'node:test';
import { loadSpec, readJSON, validateRecipe } from '../src/load.mjs';
import { isSingleNativeEmoji } from '../src/semantic.mjs';

const spec = loadSpec();
const clone = (v) => structuredClone(v);

test('schema v5: emoji-hello example validates cleanly', () => {
  const recipe = readJSON('recipes/examples/emoji-hello.v5.json');
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, true, JSON.stringify(res.problems));
  assert.ok(res.capabilities.includes('emoji.character'));
  assert.ok(res.capabilities.includes('emoji.keyframes'));
  assert.ok(res.capabilities.includes('emoji.glyph-swap'));
  assert.equal(res.playable.ios, true);
  assert.equal(res.playable.web, true);
});

test('isSingleNativeEmoji handles ZWJ, VS16, flags, keycaps and rejects plain text or multiples', () => {
  for (const ok of ['😀', '😡', '❤️', '👨‍👩‍👧', '🇯🇵', '1️⃣', '🥊', '🧧']) {
    assert.equal(isSingleNativeEmoji(ok), true, `expected ${ok} to be valid`);
  }
  for (const bad of ['', 'hello', 'A', '😀😡', '123', '!?', '★', '❤', '1', '1\uFE0F', 'A\u20E3']) {
    assert.equal(isSingleNativeEmoji(bad), false, `expected ${bad} to be rejected`);
  }
});

test('S18: duplicate character id and non-emoji character are rejected', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.characters[1].id = 'hero';
  recipe.characters[0].emoji = 'not-emoji';
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S18' && p.path === '/characters/1/id'));
  assert.ok(res.problems.some((p) => p.rule === 'S18' && p.path === '/characters/0/emoji'));
});

test('S18: deprecated shape.emblem.* is forbidden in schema 5 recipes (ADR-0030)', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.visual = {
    layers: [{
      shape: 'emblem.bomb',
      layer: 'front',
      count: 1,
      colors: ['#ff0000'],
      emitter: { type: 'point', at: [0.5, 0.5] },
      timing: { delay: 0, life: 1.0 },
      size: 64,
    }],
  };
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S18' && p.message.includes('shape.emblem')));
});

test('S20: unknown event reference and cyclic action event dependencies are rejected', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.capabilities.push('interaction.action.attack', 'interaction.action.dodge');
  recipe.actions = [
    { id: 'a1', kind: 'interaction.action.attack', actor: 'hero', target: 'partner', start: { on: 'a2.end' }, duration: 0.4 },
    { id: 'a2', kind: 'interaction.action.dodge', actor: 'partner', from: 'hero', start: { on: 'a1.peak' }, duration: 0.3 },
  ];
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S20' && p.message.includes('cyclic')));
});

test('Phase 3 showcase recipes (angry-reaction & laughing-reaction) validate cleanly', () => {
  for (const file of ['recipes/examples/angry-reaction.v5.json', 'recipes/examples/laughing-reaction.v5.json']) {
    const recipe = readJSON(file);
    const res = validateRecipe(recipe, spec);
    assert.equal(res.ok, true, `${file}: ${JSON.stringify(res.problems)}`);
    assert.equal(res.playable.ios, true);
  }
});

test('S19: unknown expression capability and unknown character target are rejected', () => {
  const recipe = clone(readJSON('recipes/examples/angry-reaction.v5.json'));
  recipe.expressions[0].character = 'ghost';
  recipe.expressions[0].expression = 'expression.angry.nonexistent';
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S19' && p.path === '/expressions/0/character'));
  assert.ok(res.problems.some((p) => p.rule === 'S1' && p.path === '/expressions/0/expression'));
});

test('Phase 4 FX showcase recipes (bomb, celebration, firecracker, red-envelope, electric-power) validate cleanly', () => {
  const files = [
    'recipes/examples/bomb-explosion.v5.json',
    'recipes/examples/celebration.v5.json',
    'recipes/examples/firecracker.v5.json',
    'recipes/examples/red-envelope-rain.v5.json',
    'recipes/examples/electric-power.v5.json',
  ];
  for (const file of files) {
    const recipe = readJSON(file);
    const res = validateRecipe(recipe, spec);
    assert.equal(res.ok, true, `${file}: ${JSON.stringify(res.problems)}`);
    assert.equal(res.playable.ios, true);
  }
});

test('S19: unknown FX preset and unknown character anchor are rejected', () => {
  const recipe = clone(readJSON('recipes/examples/bomb-explosion.v5.json'));
  recipe.fx[0].fx = 'fx.impact.nonexistent';
  recipe.fx[0].at = { character: 'ghost' };
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S1' && p.path === '/fx/0/fx'));
  assert.ok(res.problems.some((p) => p.rule === 'S19' && p.path === '/fx/0/at'));
});

test('Phase 5 interaction showcase recipes (emoji-fight, love, rose-presentation) validate cleanly', () => {
  const files = [
    'recipes/examples/emoji-fight.v5.json',
    'recipes/examples/love.v5.json',
    'recipes/examples/rose-presentation.v5.json',
  ];
  for (const file of files) {
    const recipe = readJSON(file);
    const res = validateRecipe(recipe, spec);
    assert.equal(res.ok, true, `${file}: ${JSON.stringify(res.problems)}`);
    assert.equal(res.playable.ios, true);
  }
});

test('registry 32: a part that repeats needs its capability, a length and an end', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 32;
  recipe.stage = { ...recipe.stage, loop: { from: 0.5, to: 1.5, times: 4 } };
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S13' && p.message.includes('`stage.loop`')));
  recipe.requires.capabilities = [...recipe.requires.capabilities, 'stage.loop'];
  assert.deepEqual(validateRecipe(recipe, spec).problems, []);
  recipe.stage.loop = { from: 0.5, to: 0.7, times: 4 };
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S4' && p.path === '/stage/loop'));
  recipe.stage.loop = { from: 0, to: 3, times: 5 };
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S4' && p.path === '/stage/loop'));
});

test('registry 31: a focus needs its capability, and a depth it focuses by needs no moving camera', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 31;
  recipe.stage = { ...recipe.stage, camera: { focus: { curve: [[0, 0.9], [1, 0.1]] }, aperture: 0.6 } };
  recipe.characters[0].depth = 0.9;
  const undeclared = validateRecipe(recipe, spec);
  assert.ok(undeclared.problems.some((p) => p.rule === 'S13' && p.message.includes('`stage.focus`')), JSON.stringify(undeclared.problems));
  assert.ok(!undeclared.problems.some((p) => p.message.includes('stage.camera-depth')));
  recipe.requires.capabilities = [...recipe.requires.capabilities, 'stage.focus', 'timeline.curves'];
  const declared = validateRecipe(recipe, spec);
  assert.equal(declared.ok, true, JSON.stringify(declared.problems));
});

test('registry 29: a named place on an emoji needs its capability and a character', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json')), id = recipe.characters[0].id;
  recipe.requires.registry = 29;
  recipe.fx = [{ fx: 'fx.fire.smoke', at: { character: id, part: 'mouth' }, start: 0.2, duration: 0.8 }];
  const undeclared = validateRecipe(recipe, spec);
  assert.ok(undeclared.problems.some((p) => p.rule === 'S13' && p.message.includes('`emoji.parts`')));
  recipe.requires.capabilities = [...new Set([...recipe.requires.capabilities, 'fx.fire.smoke', 'emoji.parts'])];
  const declared = validateRecipe(recipe, spec);
  assert.equal(declared.ok, true, JSON.stringify(declared.problems));
  recipe.fx[0].at.part = 'nose';
  assert.equal(validateRecipe(recipe, spec).ok, false);
});

test('registry 35: a character that touches others needs its capability', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 35;
  recipe.characters[0].contact = 0;
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S13' && p.message.includes('`emoji.contact`')));
  recipe.requires.capabilities.push('emoji.contact');
  assert.equal(validateRecipe(recipe, spec).ok, true);
  recipe.characters[0].contact = 1.2;
  assert.equal(validateRecipe(recipe, spec).ok, false);
});

test('registry 34: whole-body acting needs its capability, and none at 0', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 34;
  recipe.expressions = [{ character: recipe.characters[0].id, expression: 'expression.happy.joy', start: 0.2, duration: 1, acting: 0 }];
  recipe.requires.capabilities = [...new Set([...recipe.requires.capabilities, 'expression.happy.joy'])];
  assert.equal(validateRecipe(recipe, spec).ok, true);
  recipe.expressions[0].acting = 0.8;
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S13' && p.message.includes('`emoji.acting`')));
  recipe.requires.capabilities.push('emoji.acting');
  assert.equal(validateRecipe(recipe, spec).ok, true);
  recipe.expressions[0].acting = 1.2;
  assert.equal(validateRecipe(recipe, spec).ok, false);
});

test('registry 28: bending a glyph and a loose body each need their capability', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 28;
  recipe.characters[0].jiggle = 0.6;
  recipe.characters[0].keyframes = [{ t: 0.4, bend: 0.5, bulge: -0.2 }, { t: 0.8, squash: 0.4, squashAngle: 0.8 }];
  const needs = ['emoji.flex', 'emoji.jiggle'];
  const undeclared = validateRecipe(recipe, spec);
  for (const id of needs) assert.ok(undeclared.problems.some((p) => p.rule === 'S13' && p.message.includes(`\`${id}\``)), id);
  recipe.requires.capabilities = [...new Set([...recipe.requires.capabilities, ...needs])];
  const declared = validateRecipe(recipe, spec);
  assert.equal(declared.ok, true, JSON.stringify(declared.problems));
  recipe.characters[0].keyframes[0].bend = 1.4;
  assert.equal(validateRecipe(recipe, spec).ok, false);
});

test('registry 19: emoji look, wobble, glyph blend, smooth path, ghost, shadow, extended eases and layer glyphs each need their capability', () => {
  const recipe = clone(readJSON('recipes/examples/emoji-hello.v5.json'));
  recipe.requires.registry = 19;
  const hero = recipe.characters[0];
  hero.path = 'smooth';
  hero.ghost = { count: 3, spacing: 0.05, opacity: 0.4, tint: '#66ccff' };
  hero.shadow = { ground: 0.7, opacity: 0.3 };
  hero.keyframes = [
    { t: 0.4, glow: 0.8, glowColor: '#ffcc33', skewX: 0.3, ease: 'elastic' },
    { t: 0.8, wobble: 1, melt: 0.5 },
    { t: 1.2, emoji: '😍', swap: 'blend' },
  ];
  recipe.visual = { ...(recipe.visual ?? {}), layers: [...(recipe.visual?.layers ?? []),
    { shape: 'glyph', layer: 'front', count: 6, colors: ['#ffffff'], emitter: { type: 'point', at: [0.5, 0.5] },
      velocity: { speed: 60, angle: [0, 6.28] }, timing: { delay: 0, life: 1 }, size: 30, glyphs: ['💖', '🍀'] }] };
  const needs = ['emoji.look', 'emoji.wobble', 'emoji.glyph-blend', 'emoji.smooth-path', 'emoji.ghost', 'emoji.shadow',
    'emoji.extended-ease', 'emoji.particle-glyphs'];
  const undeclared = validateRecipe(recipe, spec);
  for (const id of needs) assert.ok(undeclared.problems.some((p) => p.rule === 'S13' && p.message.includes(`\`${id}\``)), id);
  recipe.requires.capabilities = [...new Set([...recipe.requires.capabilities, ...needs, 'shape.glyph'])];
  const declared = validateRecipe(recipe, spec);
  assert.equal(declared.ok, true, JSON.stringify(declared.problems));
  recipe.visual.layers.at(-1).glyphs = ['A'];
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S18' && p.path.endsWith('/glyphs/0')));
  recipe.visual.glyphs = ['⭐️', '★'];
  assert.ok(validateRecipe(recipe, spec).problems.some((p) => p.rule === 'S18' && p.path === '/visual/glyphs/1'));
});
