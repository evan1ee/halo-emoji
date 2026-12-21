// Native macOS full-corpus render E2E suite (ADR-0032).
// Separated from fast unit/manifest tests (`npm run test:unit`) because rendering every draft through
// HaloFXRender takes several minutes on debug builds. Run via `npm run test:mcp:e2e`.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { callTool } from '../src/tools.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '../../..');
const manifest = JSON.parse(readFileSync(join(HERE, 'e2e/prompts.json'), 'utf8'));
const read = (rel) => JSON.parse(readFileSync(join(ROOT, rel), 'utf8'));
const promoted = new Map(manifest.prompts.filter((p) => p.library).map((p) => [p.id, p.library]));
const pathOf = (id) => (promoted.has(id) ? `recipes/library/${promoted.get(id)}.v5.json` : `recipes/drafts/${id}.v5.json`);
const draft = (id) => read(pathOf(id));

test('every draft re-evaluates as accepted through the full render pipeline', { skip: process.platform !== 'darwin' }, () => {
  for (const p of manifest.prompts) {
    const evaluation = callTool('evaluate_recipe', { recipe: draft(p.id), includeImages: false });
    assert.equal(evaluation.accepted, true, `${p.id}: ${JSON.stringify(evaluation.blocking)}`);
    assert.equal(evaluation.technical.pass, true, `${p.id} technical gates`);
    assert.notEqual(evaluation.diversity.verdict, 'duplicate', `${p.id} diversity`);
    assert.ok(evaluation.creative.mean >= 3.2, `${p.id} creative mean ${evaluation.creative.mean}`);
    assert.deepEqual(evaluation.humanReview.required, ['blind_recognizability'], 'blind recognisability stays a human check');
  }
});
