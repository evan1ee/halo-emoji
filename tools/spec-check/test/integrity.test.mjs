// Canonical serialisation, content hashes, signed manifests and the blocklist. See docs/security/RECIPE_INTEGRITY.md.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ancestorManifest, blockedBy, canonicalJSON, contentHash, signedManifest } from '../src/integrity.mjs';
import { loadSpec, readJSON } from '../src/load.mjs';

const remix = () => structuredClone(readJSON('recipes/examples/minimal-snow-remix.v4.json'));
const zeros = (c) => `sha256:${c.repeat(64)}`;

test('canonical JSON sorts keys and drops whitespace', () => {
  assert.equal(canonicalJSON({ b: [1, { d: 2, c: 'x' }], a: true }), '{"a":true,"b":[1,{"c":"x","d":2}]}');
});

test('the content hash ignores key order, $schema and the top-level signature', () => {
  const r = remix();
  const h = contentHash(r);
  assert.match(h, /^sha256:[0-9a-f]{64}$/);
  const reordered = Object.fromEntries(Object.entries(r).reverse());
  reordered.$schema = '../../spec/recipe/v4/recipe.schema.json';
  reordered.signature = { alg: 'Ed25519', keyId: `key_${'a'.repeat(26)}`, value: 'A'.repeat(86) };
  assert.equal(contentHash(reordered), h);
});

test('the content hash changes when content or attribution changes', () => {
  const h = contentHash(remix());
  const r = remix();
  r.visual.layers[0].count += 1;
  assert.notEqual(contentHash(r), h);
  const s = remix();
  s.meta.author = { kind: 'anonymous' };
  assert.notEqual(contentHash(s), h);
});

test('the example lineage hash is the real hash of its original', () => {
  const original = readJSON('recipes/examples/minimal.v4.json');
  const r = remix();
  original.meta = { ...original.meta, revision: 1, author: r.meta.lineage[0].author, sharing: { permission: 'public' } };
  assert.equal(r.meta.lineage[0].hash, contentHash(original));
});

test('the signed manifest names id, creator, revision and hashes', () => {
  const r = remix();
  assert.deepEqual(Object.keys(signedManifest(r)).sort(), ['contentHash', 'creatorId', 'format', 'parentHash', 'recipeId', 'revision', 'rootHash', 'version']);
  assert.equal(signedManifest(r).creatorId, r.meta.author.id);
  assert.equal(ancestorManifest(r.meta.lineage[0]).contentHash, r.meta.parentHash);
  r.meta.author = { kind: 'anonymous' };
  assert.equal(signedManifest(r).creatorId, null);
});

test('the blocklist matches exact content, and ancestry only at lineage scope', () => {
  const spec = loadSpec();
  const r = remix();
  const list = (entries) => ({ format: 'halo-fx.blocklist', revision: 1, entries });
  const own = { hash: contentHash(r), scope: 'content', reason: 'abuse' };
  const rootContent = { hash: r.meta.rootHash, scope: 'content', reason: 'abuse' };
  const rootLineage = { hash: r.meta.rootHash, scope: 'lineage', reason: 'abuse' };
  for (const l of [list([own]), list([rootContent, rootLineage])]) assert.ok(spec.validateBlocklistStructure(l));
  assert.deepEqual(blockedBy(r, list([own])), [own]);
  assert.deepEqual(blockedBy(r, list([rootContent])), []);
  assert.deepEqual(blockedBy(r, list([rootLineage])), [rootLineage]);
  assert.deepEqual(blockedBy(r, list([{ hash: zeros('1'), scope: 'lineage', reason: 'other' }])), []);
});
