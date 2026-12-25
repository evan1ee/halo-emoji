// Canonical serialisation, content hashes, signed manifests and the blocklist. See docs/security/RECIPE_INTEGRITY.md.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { generateKeyPairSync, sign } from 'node:crypto';
import {
  ancestorManifest,
  blockedBy,
  blocklistSigningBytes,
  canonicalJSON,
  contentHash,
  signedManifest,
  signRecipeManifest,
  verifyBlocklist,
  verifyManifestSignature,
  verifyRecipeAttribution,
} from '../src/integrity.mjs';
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

test('Ed25519 manifest signing verifies creator attribution and rejects tampering (ADR-0023)', () => {
  const creatorA = generateKeyPairSync('ed25519');
  const creatorB = generateKeyPairSync('ed25519');
  const pubX = (kp) => kp.publicKey.export({ format: 'jwk' }).x;
  const orig = makeOriginal();
  const keyDirectory = {
    'key_a1': { creatorId: orig.meta.author.id, publicKey: pubX(creatorA), status: 'active' },
    'key_a_retired': { creatorId: orig.meta.author.id, publicKey: pubX(creatorA), status: 'retired' },
    'key_a_revoked': { creatorId: orig.meta.author.id, publicKey: pubX(creatorA), revokedAt: '2026-06-01T00:00:00Z' },
    'key_a_compromised': { creatorId: orig.meta.author.id, publicKey: pubX(creatorA), compromisedSince: '2026-06-01T00:00:00Z' },
    'key_b1': { creatorId: 'cr_bbbbbbbbbbbbbbbbbbbbbbbbbb', publicKey: pubX(creatorB), status: 'active' },
  };

  // Sign and verify valid recipe
  orig.signature = signRecipeManifest(orig, creatorA.privateKey, 'key_a1');
  const valid = verifyRecipeAttribution(orig, keyDirectory);
  assert.equal(valid.ok, true);
  assert.equal(valid.top.status, 'verified');
  assert.equal(valid.top.creatorId, orig.meta.author.id);
  assert.equal(valid.top.claim, 'signed by registered creator key');

  // Tampered content and tampered attribution fail
  const tamperedContent = structuredClone(orig);
  tamperedContent.visual.layers[0].count += 1;
  assert.equal(verifyRecipeAttribution(tamperedContent, keyDirectory).top.reason, 'bad signature');
  const tamperedAuthor = structuredClone(orig);
  tamperedAuthor.meta.author = { kind: 'creator', id: 'cr_bbbbbbbbbbbbbbbbbbbbbbbbbb' };
  assert.equal(verifyRecipeAttribution(tamperedAuthor, keyDirectory).top.reason, 'creator mismatch');

  // Unsigned import is accepted as unverified
  const { signature: _sig, ...unsigned } = orig;
  const unsignedResult = verifyRecipeAttribution(unsigned, keyDirectory);
  assert.equal(unsignedResult.ok, true);
  assert.equal(unsignedResult.top.status, 'unsigned');

  // Unknown key is accepted as unverified (offline cache tolerance)
  const unknownKey = structuredClone(orig);
  unknownKey.signature = signRecipeManifest(unknownKey, creatorA.privateKey, 'key_unknown');
  const unknownResult = verifyRecipeAttribution(unknownKey, keyDirectory);
  assert.equal(unknownResult.ok, true);
  assert.equal(unknownResult.top.status, 'unverified');
  assert.equal(unknownResult.top.reason, 'unknown key');

  // Creator mismatch against directory key
  const wrongCreator = structuredClone(orig);
  wrongCreator.signature = signRecipeManifest(wrongCreator, creatorB.privateKey, 'key_b1');
  assert.equal(verifyRecipeAttribution(wrongCreator, keyDirectory).top.reason, 'creator mismatch');

  // Key rotation: retired key still verifies
  const retiredSig = signRecipeManifest(orig, creatorA.privateKey, 'key_a_retired');
  assert.equal(verifyManifestSignature(signedManifest(orig), retiredSig, keyDirectory).status, 'verified');

  // Revoked (non-compromised) key accepts before revokedAt, rejects at/after revokedAt
  const revokedSig = signRecipeManifest(orig, creatorA.privateKey, 'key_a_revoked');
  assert.equal(verifyManifestSignature(signedManifest(orig), revokedSig, keyDirectory, { signedAt: '2026-05-01T00:00:00Z' }).status, 'verified');
  assert.equal(verifyManifestSignature(signedManifest(orig), revokedSig, keyDirectory, { signedAt: '2026-06-01T00:00:00Z' }).reason, 'key revoked');

  // Compromised key rejects without timestamp or at/after compromisedSince; accepts strictly earlier
  const compSig = signRecipeManifest(orig, creatorA.privateKey, 'key_a_compromised');
  assert.equal(verifyManifestSignature(signedManifest(orig), compSig, keyDirectory).reason, 'key compromised');
  assert.equal(verifyManifestSignature(signedManifest(orig), compSig, keyDirectory, { signedAt: '2026-06-01T00:00:00Z' }).reason, 'key compromised');
  assert.equal(verifyManifestSignature(signedManifest(orig), compSig, keyDirectory, { signedAt: '2026-05-31T23:59:59Z' }).status, 'verified');

  // Malformed signature rejected
  assert.equal(verifyManifestSignature(signedManifest(orig), { alg: 'RS256', keyId: 'key_a1', value: 'abc' }, keyDirectory).reason, 'malformed signature');

  // Multi-hop remix lineage verification
  const rmx = remix();
  rmx.meta.lineage[0].signature = orig.signature;
  rmx.signature = signRecipeManifest(rmx, creatorB.privateKey, 'key_b1');
  const lineageOk = verifyRecipeAttribution(rmx, keyDirectory);
  assert.equal(lineageOk.ok, true);
  assert.equal(lineageOk.top.status, 'verified');
  assert.equal(lineageOk.lineage.length, 1);
  assert.equal(lineageOk.lineage[0].status, 'verified');

  const lineageBad = structuredClone(rmx);
  lineageBad.meta.lineage[0].revision = 99;
  const badResult = verifyRecipeAttribution(lineageBad, keyDirectory);
  assert.equal(badResult.ok, false);
  assert.equal(badResult.lineage[0].status, 'invalid');
  assert.equal(badResult.lineage[0].reason, 'bad signature');
});
