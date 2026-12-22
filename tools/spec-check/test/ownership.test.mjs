// Ownership, lineage and sharing (S15-S17, wire rules W1-W2). See docs/studio/RECIPE_SHARING.md and ADR-0021.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkShareable, contentHash, loadSpec, validateRecipe } from '../src/load.mjs';

const spec = loadSpec();
const makeOriginal = () => ({
  format: 'halo-emoji.recipe',
  schema: 5,
  id: 'example.minimal_snow',
  meta: {
    name: 'Minimal Snow',
    summary: 'Soft snowfall behind a native snowflake hero.',
    category: 'nature',
    revision: 1,
    origin: 'human',
    author: { kind: 'creator', id: 'cr_aaaaaaaaaaaaaaaaaaaaaaaaaa' },
    sharing: { permission: 'public' },
  },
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
    }],
  },
});
const remix = () => {
  const orig = makeOriginal();
  const origHash = contentHash(orig);
  return {
    ...orig,
    id: 'example.minimal_snow_remix',
    meta: {
      ...orig.meta,
      name: 'Minimal Snow Remix',
      revision: 2,
      author: { kind: 'creator', id: 'cr_bbbbbbbbbbbbbbbbbbbbbbbbbb' },
      parentHash: origHash,
      rootHash: origHash,
      lineage: [{
        id: orig.id,
        revision: 1,
        hash: origHash,
        author: orig.meta.author,
        relation: 'remix',
        permission: 'public',
      }],
    },
  };
};
const rules = (recipe) => validateRecipe(recipe, spec).problems.map((p) => p.rule);

test('the remix example is valid and shareable', () => {
  const r = remix();
  assert.deepEqual(validateRecipe(r, spec).problems, []);
  assert.deepEqual(checkShareable(r), []);
});

test('S15: an ancestor may not appear twice or be the recipe itself', () => {
  const r = remix();
  r.meta.lineage.push(structuredClone(r.meta.lineage[0]));
  assert.ok(rules(r).includes('S15'));
  const s = remix();
  s.meta.lineage[0].id = s.id;
  assert.ok(rules(s).includes('S15'));
});

test('S16: a derived or shared recipe names a well-formed author', () => {
  const r = remix();
  delete r.meta.author;
  assert.ok(rules(r).includes('S16'));
  const s = remix();
  s.meta.lineage[0].author.id = 'creator';
  assert.ok(rules(s).includes('S16'));
});

test('S16 and schema: creator ids are pseudonymous, never account identifiers', () => {
  for (const id of ['@alice:example.org', 'alice@example.org', '+44 20 7946 0000']) {
    const r = remix();
    r.meta.author.id = id;
    assert.ok(rules(r).some((x) => x === 'schema' || x === 'S16'), id);
  }
  const r = remix();
  r.meta.author.id = '5550123456';
  assert.match(validateRecipe(r, spec).problems.find((p) => p.rule === 'S16').message, /pseudonymous/);
});

test('S16: anonymous attribution carries no id, and other kinds need one', () => {
  const r = remix();
  r.meta.lineage[0].author = { kind: 'anonymous' };
  assert.ok(!rules(r).includes('S16'));
  r.meta.lineage[0].author.id = 'cr_' + 'a'.repeat(26);
  assert.ok(rules(r).includes('S16'));
  const s = remix();
  delete s.meta.author.id;
  assert.ok(rules(s).includes('S16'));
});

test('S15: parentHash and rootHash follow the lineage', () => {
  const r = remix();
  r.meta.parentHash = 'sha256:' + '0'.repeat(64);
  assert.ok(rules(r).includes('S15'));
  const s = remix();
  delete s.meta.rootHash;
  assert.ok(rules(s).includes('S15'));
  const o = makeOriginal();
  o.meta.parentHash = 'sha256:' + '0'.repeat(64);
  assert.ok(rules(o).includes('S15'));
});

test('S17: an anonymous ancestor is never treated as the remixer', () => {
  const r = remix();
  r.meta.lineage[0].author = { kind: 'anonymous' };
  r.meta.lineage[0].permission = 'recipient-only';
  assert.ok(rules(r).includes('S17'));
});

test('S17: only public recipes by someone else may be remixed', () => {
  for (const permission of ['recipient-only', 'remix-restricted', undefined]) {
    const r = remix();
    if (permission) r.meta.lineage[0].permission = permission;
    else delete r.meta.lineage[0].permission;
    assert.ok(rules(r).includes('S17'), String(permission));
  }
});

test('S17: authors may remix their own recipes whatever the permission', () => {
  const r = remix();
  r.meta.lineage[0].author = structuredClone(r.meta.author);
  r.meta.lineage[0].permission = 'recipient-only';
  assert.ok(!rules(r).includes('S17'));
});

test('schema: lineage entries keep id, revision, author and relation', () => {
  const r = remix();
  delete r.meta.lineage[0].author;
  assert.ok(rules(r).includes('schema'));
});

test('W1: shared recipes are limited to 128 KB of canonical JSON', () => {
  const r = remix();
  r.meta.summary = 'x'.repeat(200);
  r.meta.tags = Array.from({ length: 16 }, (_, i) => `t${i}`);
  r.extensions = { 'x.pad': { blob: 'y'.repeat(129 * 1024) } };
  assert.ok(checkShareable(r).some((p) => p.rule === 'W1'));
  r.extensions['x.pad'].blob = 'y'.repeat(100 * 1024);
  assert.ok(!checkShareable(r).some((p) => p.rule === 'W1'));
});

test('W2: shared recipes carry an author and a sharing permission', () => {
  const r = remix();
  delete r.meta.sharing;
  delete r.meta.author;
  assert.deepEqual(checkShareable(r).map((p) => p.path).sort(), ['/meta/author', '/meta/sharing']);
});

