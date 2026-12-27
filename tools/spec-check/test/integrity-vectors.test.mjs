// The Node half of spec/conformance/integrity_v1.json; IntegrityVectorTests.swift is the iOS half.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { blockedBy, canonicalJSON, contentHash, verifyRecipeAttribution } from '../src/integrity.mjs';
import { VECTORS_PATH, integrityVectors } from '../src/integrity-vectors.mjs';
import { readJSON } from '../src/load.mjs';

const vectors = readJSON(VECTORS_PATH);

test('the committed integrity vectors are current', () => {
  assert.deepEqual(vectors, JSON.parse(JSON.stringify(integrityVectors())), 'run node tools/spec-check/bin/record-integrity-vectors.mjs');
});

test('canonical JSON and content hashes match the vectors', () => {
  for (const c of vectors.canonical) {
    assert.equal(canonicalJSON(JSON.parse(c.json)), c.canonical, c.name);
    assert.equal(contentHash(JSON.parse(c.json)), c.contentHash, c.name);
  }
});

test('the blocklist reaches every hash a recipe names', () => {
  for (const c of vectors.blocklist) assert.equal(blockedBy(c.recipe, c)[0]?.hash ?? null, c.blockedBy, c.name);
});

test('attribution never trusts a date inside the recipe', () => {
  const answer = ({ status, reason }) => (reason ? { status, reason } : { status });
  for (const c of vectors.attribution.cases) {
    const report = verifyRecipeAttribution(JSON.parse(c.json), vectors.attribution.keyDirectory, { ancestorSignedAt: c.ancestorSignedAt });
    assert.deepEqual({ ok: report.ok, top: answer(report.top), lineage: report.lineage.map(answer) }, { ok: c.ok, top: c.top, lineage: c.lineage }, c.name);
  }
});
