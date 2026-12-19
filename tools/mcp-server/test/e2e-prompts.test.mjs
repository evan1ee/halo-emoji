// End-to-end prompt suite (ADR-0032). Every prompt in test/e2e/prompts.json was turned into a draft by the
// halo-emoji-author skill through these MCP tools. This suite proves the deliverables still hold: each draft is
// valid, re-evaluates as accepted through the full render pipeline, carries a fresh generation report, and the set
// stays diverse — against the library, against itself, and across same-emoji / same-category contrasts.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { callTool, DIVERSITY } from '../src/tools.mjs';
import { collectionReport, compareFingerprints, fingerprintRecipe } from '../../spec-check/src/fingerprint.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '../../..');
const manifest = JSON.parse(readFileSync(join(HERE, 'e2e/prompts.json'), 'utf8'));
const read = (rel) => JSON.parse(readFileSync(join(ROOT, rel), 'utf8'));
// A prompt with `library` was promoted with human approval: its recipe now lives in the library, without a draft report.
const promoted = new Map(manifest.prompts.filter((p) => p.library).map((p) => [p.id, p.library]));
const pathOf = (id) => (promoted.has(id) ? `recipes/library/${promoted.get(id)}.v5.json` : `recipes/drafts/${id}.v5.json`);
const draft = (id) => read(pathOf(id));
const report = (id) => read(`recipes/drafts/${id}.report.json`);
const emojisOf = (recipe) => new Set((recipe.characters ?? []).flatMap((c) => [c.emoji, ...(c.keyframes ?? []).map((k) => k.emoji)]).filter(Boolean));

test('the manifest covers every required prompt category with at least four prompts', () => {
  const counts = {};
  for (const p of manifest.prompts) counts[p.group] = (counts[p.group] ?? 0) + 1;
  for (const group of ['physical', 'celebration', 'emotional', 'nature', 'magical', 'character']) {
    assert.ok(counts[group] >= 4, `${group}: ${counts[group] ?? 0} prompts`);
  }
  assert.ok(counts.open >= 1, 'an open-ended "surprise me" prompt');
  assert.equal(new Set(manifest.prompts.map((p) => p.id)).size, manifest.prompts.length, 'ids are unique');
});

test('every prompt has a valid draft whose generation report matches its bytes and prompt', () => {
  for (const p of manifest.prompts) {
    assert.ok(existsSync(join(ROOT, pathOf(p.id))), `${p.id} recipe exists`);
    const recipe = draft(p.id);
    assert.equal(callTool('validate_recipe', { recipe }).ok, true, `${p.id} validates`);
    if (p.library) {
      assert.equal(recipe.id, p.library, `${p.id} was promoted under its library id`);
      assert.ok(!existsSync(join(ROOT, `recipes/drafts/${p.id}.v5.json`)), `${p.id} leaves no duplicate draft`);
    } else {
      const r = report(p.id);
      assert.equal(r.contentHash, callTool('hash_recipe', { recipe }).contentHash, `${p.id} report is for these bytes`);
      assert.equal(r.prompt, p.prompt, `${p.id} report records the prompt`);
      assert.equal(r.accepted, true, `${p.id} was accepted`);
    }
    assert.ok(emojisOf(recipe).has(p.emoji), `${p.id} casts ${p.emoji}`);
    assert.equal(recipe.meta.origin, 'ai');
    assert.ok(!JSON.stringify(recipe).includes(p.prompt), `${p.id} does not embed the raw prompt (AGENTS.md rule 4)`);
    assert.ok(!recipe.meta.humanApproved, `${p.id} is not marked human-approved by the AI`);
  }
});

test('drafts are distinct from the library and from each other, and the set has no habits', () => {
  const libFiles = readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).map((f) => `recipes/library/${f}`);
  const corpus = libFiles.map((f) => ({ path: f, fp: fingerprintRecipe(read(f)) }));
  assert.ok(corpus.length >= 34, `library corpus loaded (${corpus.length})`);
  const drafts = manifest.prompts.map((p) => ({ id: p.id, fp: fingerprintRecipe(draft(p.id)) }));
  for (const d of drafts) {
    const nearestLibrary = Math.max(...corpus.filter((c) => c.path !== pathOf(d.id)).map((c) => compareFingerprints(d.fp, c.fp).composition));
    assert.ok(nearestLibrary < DIVERSITY.similar, `${d.id} vs library ${nearestLibrary.toFixed(3)}`);
  }
  for (let i = 0; i < drafts.length; i += 1) {
    for (let j = i + 1; j < drafts.length; j += 1) {
      const s = compareFingerprints(drafts[i].fp, drafts[j].fp).composition;
      assert.ok(s < DIVERSITY.similar, `${drafts[i].id} vs ${drafts[j].id} ${s.toFixed(3)}`);
    }
  }
  const set = collectionReport(drafts.map((d) => ({ id: d.id, fingerprint: d.fp })));
  assert.deepEqual(set.duplicates, []);
  assert.deepEqual(set.habits, [], JSON.stringify(set.habits));
});

test('contrasts: the same emoji or category with different intentions yields clearly different recipes', () => {
  for (const contrast of manifest.contrasts) {
    const fps = contrast.ids.map((id) => [id, fingerprintRecipe(draft(id))]);
    for (let i = 0; i < fps.length; i += 1) {
      for (let j = i + 1; j < fps.length; j += 1) {
        const s = compareFingerprints(fps[i][1], fps[j][1]).composition;
        assert.ok(s < 0.6, `${contrast.note}: ${fps[i][0]} vs ${fps[j][0]} ${s.toFixed(3)}`);
      }
    }
  }
  // The 🎆 pair must differ in what the intention demands, not only in fingerprint: scale, tempo and force.
  const quiet = draft('ai.quiet_wish');
  const loud = draft('ai.loud_finale');
  const count = (r) => (r.visual.layers ?? []).reduce((a, l) => a + (Array.isArray(l.count) ? l.count[1] : l.count ?? 1), 0);
  const cues = (r) => r.audio.tracks.flatMap((t) => t.events).length;
  const peakHaptic = (r) => Math.max(...r.haptics.tracks.flatMap((t) => t.events).map((e) => e.intensity ?? 0));
  assert.ok(count(loud) > 2 * count(quiet), 'the finale fills the sky; the wish is one willow');
  assert.ok(cues(loud) > cues(quiet), 'the finale is denser in sound');
  assert.ok(peakHaptic(loud) > peakHaptic(quiet), 'the finale hits harder');
  assert.ok(!(quiet.visual.washes?.shakes?.length), 'the quiet wish never shakes the screen');
});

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
