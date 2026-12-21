// Canonical serialisation, content hashes, signed manifests and the blocklist. See docs/security/RECIPE_INTEGRITY.md.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { generateKeyPairSync, sign } from 'node:crypto';
import { ancestorManifest, blockedBy, blocklistSigningBytes, canonicalJSON, contentHash, signedManifest, verifyBlocklist } from '../src/integrity.mjs';
import { loadSpec, readJSON } from '../src/load.mjs';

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
const zeros = (c) => `sha256:${c.repeat(64)}`;

test('canonical JSON sorts keys and drops whitespace', () => {
  assert.equal(canonicalJSON({ b: [1, { d: 2, c: 'x' }], a: true }), '{"a":true,"b":[1,{"c":"x","d":2}]}');
});

test('the content hash ignores key order, $schema and the top-level signature', () => {
  const r = remix();
  const h = contentHash(r);
  assert.match(h, /^sha256:[0-9a-f]{64}$/);
  const reordered = Object.fromEntries(Object.entries(r).reverse());
  reordered.$schema = '../../spec/recipe/v5/recipe.schema.json';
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
  const original = makeOriginal();
  const r = remix();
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
  const list = (entries) => ({ format: 'halo-fx.blocklist', revision: 1, entries, signature: { alg: 'Ed25519', keyId: 'tns-1', value: 'A'.repeat(86) } });
  const own = { hash: contentHash(r), scope: 'content', reason: 'abuse' };
  const rootContent = { hash: r.meta.rootHash, scope: 'content', reason: 'abuse' };
  const rootLineage = { hash: r.meta.rootHash, scope: 'lineage', reason: 'abuse' };
  for (const l of [list([own]), list([rootContent, rootLineage])]) assert.ok(spec.validateBlocklistStructure(l));
  assert.deepEqual(blockedBy(r, list([own])), [own]);
  assert.deepEqual(blockedBy(r, list([rootContent])), []);
  assert.deepEqual(blockedBy(r, list([rootLineage])), [rootLineage]);
  assert.deepEqual(blockedBy(r, list([{ hash: zeros('1'), scope: 'lineage', reason: 'other' }])), []);
});

test('blocklist updates are accepted only when signed by a pinned key and newer', () => {
  const spec = loadSpec();
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const other = generateKeyPairSync('ed25519');
  const trusted = { 'tns-1': publicKey.export({ format: 'jwk' }).x };
  const signed = (doc, key = privateKey, keyId = 'tns-1') => ({
    ...doc, signature: { alg: 'Ed25519', keyId, value: sign(null, blocklistSigningBytes(doc), key).toString('base64url') },
  });
  const doc = { format: 'halo-fx.blocklist', revision: 7, entries: [{ hash: zeros('a'), scope: 'content', reason: 'abuse' }] };
  const good = signed(doc);
  assert.ok(spec.validateBlocklistStructure(good));
  assert.deepEqual(verifyBlocklist(good, trusted, 6), { ok: true });
  assert.equal(verifyBlocklist(good, trusted, 7).reason, 'rollback');
  const tampered = structuredClone(good);
  tampered.entries = [];
  assert.equal(verifyBlocklist(tampered, trusted, 0).reason, 'bad signature');
  assert.equal(verifyBlocklist(signed(doc, other.privateKey), trusted, 0).reason, 'bad signature');
  assert.equal(verifyBlocklist(signed(doc, other.privateKey, 'evil'), trusted, 0).reason, 'untrusted key');
  const { signature, ...unsigned } = good;
  assert.equal(verifyBlocklist(unsigned, trusted, 0).reason, 'unsigned');
  assert.ok(!spec.validateBlocklistStructure(unsigned));
});
