import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { DIVERSITY, collectionReport, compareFingerprints, diversityReport, fingerprintRecipe } from '../src/fingerprint.mjs';

const root = new URL('../../../', import.meta.url);
const read = (rel) => JSON.parse(readFileSync(new URL(rel, root), 'utf8'));
const library = readdirSync(new URL('recipes/library/', root)).filter((f) => f.endsWith('.v5.json')).sort().map((f) => read(`recipes/library/${f}`));
const corpus = library.map((r) => ({ id: r.id, fingerprint: fingerprintRecipe(r) }));
const preIdentity = JSON.parse(readFileSync(new URL('fixtures/catalogue-pre-identity-002fa58.json', import.meta.url), 'utf8')).recipes;

const swapGlyphs = (recipe) => {
  const r = structuredClone(recipe);
  r.id = 'ai.glyph_swap';
  const cast = ['🐸', '🦄', '🍕', '🎸', '🪐', '🐙'];
  r.characters.forEach((c, i) => { c.emoji = cast[i % cast.length]; (c.keyframes ?? []).forEach((k) => { if (k.emoji) k.emoji = '🐢'; }); });
  return r;
};

test('fingerprints are deterministic and leave the emoji glyphs out of the composition', () => {
  const r = read('recipes/library/meteor_impact.v5.json');
  assert.deepEqual(fingerprintRecipe(r), fingerprintRecipe(structuredClone(r)));
  const cmp = compareFingerprints(fingerprintRecipe(r), fingerprintRecipe(swapGlyphs(r)));
  assert.equal(cmp.composition, 1);
  assert.equal(cmp.cast, 0);
});

test('every catalogue recipe is distinct from every other (nearest neighbour below the "similar" threshold)', () => {
  for (const e of corpus) {
    const d = diversityReport(e.fingerprint, corpus, { excludeId: e.id });
    assert.equal(d.verdict, 'distinct', `${e.id} is ${d.verdict} to ${d.nearest[0].id} (${d.maxSimilarity})`);
    assert.ok(d.maxSimilarity < DIVERSITY.similar);
  }
});

test('changing only the emoji of a catalogue recipe is a duplicate, not a new effect', () => {
  for (const r of library) {
    const d = diversityReport(fingerprintRecipe(swapGlyphs(r)), corpus);
    assert.equal(d.verdict, 'duplicate', r.id);
    assert.equal(d.nearest[0].id, r.id);
  }
});

test('changing values inside the same structure (colours, speeds, counts, sibling sounds) is still a duplicate', () => {
  const sibling = { boom: 'bang', bang: 'boom', cannon: 'boom', whistle: 'swoosh', crackle: 'fizz', heartbeat: 'drumroll', pop: 'bubblePop', shimmer: 'sparklePing', chime: 'bell', splash: 'rain', notePluck: 'harp' };
  for (const base of library) {
    const r = swapGlyphs(base);
    for (const l of r.visual?.layers ?? []) {
      if (typeof l.count === 'number') l.count = Math.round(l.count * 1.5);
      if (l.colors) l.colors = l.colors.map((c) => (/^#[0-9a-f]{6}/i.test(c) ? `#${c.slice(5, 7)}${c.slice(1, 5)}${c.slice(7)}` : c));
      if (l.velocity?.speed) l.velocity.speed = [].concat(l.velocity.speed).map((v) => v * 1.3);
    }
    for (const t of r.audio?.tracks ?? []) for (const e of t.events) e.sound = sibling[e.sound] ?? e.sound;
    const d = diversityReport(fingerprintRecipe(r), corpus);
    assert.ok(d.maxSimilarity >= DIVERSITY.duplicate, `${base.id} variant scored ${d.maxSimilarity}`);
  }
});

test('the current catalogue has no collection habits; its pre-identity-pass version has the audited ones', () => {
  const now = collectionReport(corpus);
  assert.deepEqual(now.habits, []);
  assert.deepEqual(now.duplicates, []);
  const before = collectionReport(preIdentity.map((r) => ({ id: r.id, fingerprint: fingerprintRecipe(r) })));
  const ids = before.habits.map((h) => h.id);
  for (const habit of ['archetype:sparkle-halo', 'archetype:long-silent-fade', 'anchored-hero', 'shape:glow']) assert.ok(ids.includes(habit), `missing ${habit} in ${ids}`);
});

test('archetype detectors name the recipe paths that carry the anti-pattern', () => {
  const old = preIdentity.find((r) => r.id === 'bomb_explosion');
  const ring = fingerprintRecipe(old).archetypes.find((a) => a.id === 'ring-flash-climax');
  assert.ok(ring, 'the old bomb climaxed on a shockwave ring plus a flash');
  assert.ok(ring.paths.some((p) => p.startsWith('/fx/')));
  const flat = fingerprintRecipe({ format: 'halo-emoji.recipe', schema: 5, id: 'ai.flat', meta: { name: 'Flat' }, characters: [{ id: 'a', role: 'lead', emoji: '😄', at: [0.5, 0.5] }], fx: [{ fx: 'fx.magic.sparkles', at: { character: 'a' }, start: 0.2, duration: 1 }, { fx: 'fx.light.glow', at: { character: 'a' }, start: 0.1, duration: 1.5 }] });
  const ids = flat.archetypes.map((a) => a.id);
  assert.ok(ids.includes('static-centred-hero'));
  assert.ok(ids.includes('sparkle-halo'));
  assert.ok(ids.includes('flat-hero'));
});

test('rendered signatures add the energy curve when frame metrics are given', () => {
  const r = read('recipes/library/bomb_explosion.v5.json');
  const ev = read('docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
  const fp = fingerprintRecipe(r, { metrics: ev.effects.bomb_explosion.dark });
  assert.equal(fp.rendered.energy.length, 16);
  assert.equal(Math.max(...fp.rendered.energy), 1);
  assert.equal(compareFingerprints(fp, fp).rendered, 1);
});
