// The cases behind spec/conformance/integrity_v1.json: canonical JSON, content hashes, blocklist matches and attribution, as
// text and answers every implementation must give. What a case expects is written here by hand; only hashes and signatures
// are computed. `bin/record-integrity-vectors.mjs` writes the file, and Node and Swift are both tested against it.
import { createHash, createPrivateKey, createPublicKey, sign } from 'node:crypto';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { ancestorManifest, contentHash, manifestSigningBytes, signRecipeManifest } from './integrity.mjs';
import { ROOT, readJSON } from './load.mjs';

export const VECTORS_PATH = 'spec/conformance/integrity_v1.json';

/** Number as written in JSON -> as RFC 8785 writes it. */
const NUMBERS = [
  ['0', '0'], ['-0.0', '0'], ['1.0', '1'], ['-7', '-7'], ['4.50', '4.5'], ['0.1', '0.1'], ['2e-3', '0.002'], ['123.456', '123.456'],
  // Longer than Apple's JSON parser keeps as a double (energy_shield's rotation).
  ['-0.019799999999999998', '-0.019799999999999998'], ['0.30000000000000004', '0.30000000000000004'],
  ['0.10000000000000000555111512312578', '0.1'], ['333333333.33333329', '333333333.3333333'],
  // Small numbers stay plain down to 1e-6.
  ['0.0001', '0.0001'], ['0.00005', '0.00005'], ['1e-5', '0.00001'], ['0.000012345678901234567', '0.000012345678901234568'],
  ['0.000001', '0.000001'], ['0.0000001', '1e-7'], ['1.5e-7', '1.5e-7'], ['1e-27', '1e-27'], ['5e-324', '5e-324'],
  // Large ones stay plain up to 1e21, and integers past 2^53 are doubles.
  ['9007199254740992', '9007199254740992'], ['9007199254740993', '9007199254740992'], ['-9007199254740993', '-9007199254740992'],
  ['1e19', '10000000000000000000'], ['12345678901234567890', '12345678901234567000'], ['123456789012345680000', '123456789012345680000'],
  ['1e21', '1e+21'], ['1E30', '1e+30'], ['1.7976931348623157e308', '1.7976931348623157e+308'],
];

const TEXTS = [
  ['keys sort by UTF-16', '{"b":1,"a":[true,false,null],"\\u20ac":2,"\\ud83d\\ude00":3,"\\ufb33":4}', '{"a":[true,false,null],"b":1,"€":2,"😀":3,"\ufb33":4}'],
  ['strings escape as ECMAScript does', '{"s":"a/b \\u003c \\u0001 \\t \\" \\\\ \\u007f \\u2028 é"}', '{"s":"a/b < \\u0001 \\t \\" \\\\ \u007f \u2028 é"}'],
];

const hash = (letter) => `sha256:${letter.repeat(64)}`;
const creator = (letter) => ({ kind: 'creator', id: `cr_${letter.repeat(26)}` });
const PARENT = hash('c'), ROOT_HASH = hash('d'), BANNED = hash('b');

/** A key for these vectors alone, derived from a public label: it protects nothing. */
function vectorKey(label) {
  const seed = createHash('sha256').update(`halo-fx integrity vectors: ${label}`).digest();
  return createPrivateKey({ key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed]), format: 'der', type: 'pkcs8' });
}

/** A remix of one recipe, whose lineage entry has `extra`. */
function remix(extra = {}, meta = {}) {
  return {
    format: 'halo-emoji.recipe', schema: 5, id: 'test.remix',
    meta: {
      name: 'Remix', revision: 1, author: creator('a'), sharing: { permission: 'public' }, parentHash: PARENT, rootHash: ROOT_HASH,
      lineage: [{ id: 'test.parent', revision: 1, author: creator('a'), relation: 'remix', permission: 'public', hash: PARENT, rootHash: ROOT_HASH, ...extra }],
      ...meta,
    },
  };
}

function blocklistCases() {
  const own = remix();
  const cases = [
    ['the recipe itself, by content', own, contentHash(own), 'content', true],
    ['the recipe itself, by lineage', own, contentHash(own), 'lineage', true],
    ['its parentHash', remix({}, { parentHash: BANNED }), BANNED, 'lineage', true],
    ['its rootHash', remix({}, { rootHash: BANNED }), BANNED, 'lineage', true],
    ['an ancestor\'s hash', remix({ hash: BANNED }), BANNED, 'lineage', true],
    ['an ancestor\'s own parentHash', remix({ parentHash: BANNED }), BANNED, 'lineage', true],
    ['an ancestor\'s own rootHash', remix({ rootHash: BANNED }), BANNED, 'lineage', true],
    ['an ancestor, listed by content only', remix({ parentHash: BANNED }), BANNED, 'content', false],
    ['nothing it names', own, BANNED, 'lineage', false],
  ];
  return cases.map(([name, recipe, banned, scope, blocked]) => ({
    name, recipe, entries: [{ hash: hash('e'), scope: 'lineage', reason: 'other' }, { hash: banned, scope, reason: 'abuse' }], blockedBy: blocked ? banned : null,
  }));
}

function attributionCases() {
  const key = vectorKey('creator a');
  const publicKey = createPublicKey(key).export({ format: 'jwk' }).x;
  const cutoff = '2026-06-01T00:00:00Z', before = '2026-05-31T23:59:59Z';
  const keyDirectory = {
    'key-good': { creatorId: creator('a').id, publicKey },
    'key-stolen': { creatorId: creator('a').id, publicKey, compromisedSince: cutoff },
    'key-revoked': { creatorId: creator('a').id, publicKey, revokedAt: cutoff },
  };
  /** A remix whose ancestor is signed with `keyId`; `extra` is added to the entry afterwards, as a forger would. */
  const signedAncestor = (keyId, extra = {}) => {
    const recipe = remix();
    const [entry] = recipe.meta.lineage;
    entry.signature = { alg: 'Ed25519', keyId, value: sign(null, manifestSigningBytes(ancestorManifest(entry)), key).toString('base64url') };
    Object.assign(entry, extra);
    return recipe;
  };
  const signedTop = (json) => {
    const recipe = JSON.parse(json);
    return `${json.slice(0, -1)},"signature":${JSON.stringify(signRecipeManifest(recipe, key, 'key-good'))}}`;
  };
  const verified = { status: 'verified' }, unsigned = { status: 'unsigned' };
  const stolen = { status: 'invalid', reason: 'key compromised' }, revoked = { status: 'invalid', reason: 'key revoked' };
  const ancestor = (name, keyId, extra, date, lineage) => ({
    name, json: JSON.stringify(signedAncestor(keyId, extra)), ...(date ? { ancestorSignedAt: { 'test.parent': date } } : {}),
    ok: lineage.status !== 'invalid', top: unsigned, lineage: [lineage],
  });
  // Kept as text: the numbers must reach each parser as they were written.
  const long = '{"id":"test.long","meta":{"revision":1,"author":{"kind":"creator","id":"' + creator('a').id + '"}},"rotation":-0.019799999999999998,"drift":0.00001}';
  return {
    keyDirectory,
    cases: [
      { name: 'long and small numbers keep their signature', json: signedTop(long), ok: true, top: verified, lineage: [] },
      { name: 'the last digit of a long number is signed', json: signedTop(long).replace('-0.019799999999999998', '-0.0198'), ok: false, top: { status: 'invalid', reason: 'bad signature' }, lineage: [] },
      ancestor('an ancestor signed with a good key', 'key-good', {}, null, verified),
      ancestor('a stolen key, with no date', 'key-stolen', {}, null, stolen),
      ancestor('a stolen key, backdated inside the recipe', 'key-stolen', { signedAt: '2020-01-01T00:00:00Z' }, null, stolen),
      ancestor('a stolen key, dated before the theft by the caller', 'key-stolen', {}, before, verified),
      ancestor('a stolen key, dated after the theft by the caller, whatever the recipe says', 'key-stolen', { signedAt: '2020-01-01T00:00:00Z' }, cutoff, stolen),
      ancestor('a revoked key, dated before by the caller', 'key-revoked', {}, before, verified),
      ancestor('a revoked key, dated after by the caller, whatever the recipe says', 'key-revoked', { signedAt: '2020-01-01T00:00:00Z' }, cutoff, revoked),
    ],
  };
}

export function integrityVectors() {
  const canonical = [
    ...NUMBERS.map(([json, text]) => ({ name: `number ${json}`, json: `{"v":${json}}`, canonical: `{"v":${text}}` })),
    ...TEXTS.map(([name, json, text]) => ({ name, json, canonical: text })),
  ].map((c) => ({ ...c, contentHash: `sha256:${createHash('sha256').update(c.canonical, 'utf8').digest('hex')}` }));
  const catalogue = Object.fromEntries(readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).sort()
    .map((f) => [f, contentHash(readJSON(`recipes/library/${f}`))]));
  return {
    $comment: 'Generated by tools/spec-check/bin/record-integrity-vectors.mjs from src/integrity-vectors.mjs. Do not edit.',
    format: 'halo-fx.integrity-vectors', version: 1,
    canonical, catalogue, blocklist: blocklistCases(), attribution: attributionCases(),
  };
}
