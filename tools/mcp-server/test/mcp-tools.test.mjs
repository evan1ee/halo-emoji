import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { ROOT, readJSON } from '../../spec-check/src/load.mjs';
import {
  TOOL_DEFINITIONS,
  callTool,
  clearRenderReceiptsForTest,
  formatMcpContent,
  getRecipeSchema,
  hashRecipeTool,
  inspectPlanTool,
  listCapabilities,
  listShowcaseExamples,
  publishRecipeTool,
  renderRecipeTool,
} from '../src/tools.mjs';

test('MCP server exposes one coherent tool per workflow capability: discover, author, evaluate, refine, deliver', () => {
  assert.deepEqual(
    TOOL_DEFINITIONS.map((t) => t.name),
    [
      'list_capabilities',
      'explore_capabilities',
      'get_recipe_schema',
      'list_showcase_examples',
      'get_reference_recipe',
      'patch_recipe',
      'validate_recipe',
      'hash_recipe',
      'inspect_plan',
      'render_recipe',
      'fingerprint_recipe',
      'evaluate_recipe',
      'compare_recipes',
      'publish_recipe',
    ],
  );
  for (const t of TOOL_DEFINITIONS) {
    assert.equal(t.inputSchema.type, 'object', t.name);
    assert.equal(t.inputSchema.additionalProperties, false, `${t.name} must reject unknown arguments`);
    assert.ok(t.description.length > 60, `${t.name} needs a description the model can act on`);
  }
});

test('list_capabilities dynamically queries the registry and excludes deprecated emblems by default', () => {
  const all = listCapabilities();
  assert.ok(all.registryRevision >= 14);
  assert.equal(all.capabilities.some((c) => c.id.startsWith('shape.emblem')), false);
  assert.ok(all.kinds.shape > 0 && all.kinds.material > 0 && all.kinds.pass > 0, 'the layer vocabulary the catalogue uses is discoverable');

  const exprs = listCapabilities({ kind: 'expression', platform: 'ios' });
  assert.equal(exprs.count, 26);

  const fx = listCapabilities({ kind: 'fx', platform: 'ios' });
  assert.equal(fx.count, 12);

  const actions = listCapabilities({ kind: 'interaction-action', platform: 'ios' });
  assert.equal(actions.count, 33);
});

test('get_recipe_schema returns Schema 5 by default', () => {
  const s5 = getRecipeSchema();
  assert.equal(s5.properties.format.const, 'halo-emoji.recipe');
  assert.equal(s5.properties.schema.const, 5);
});

test('list_showcase_examples returns the catalogue and the showcase examples with their concepts', () => {
  const examples = listShowcaseExamples({ source: 'examples' });
  assert.ok(examples.length >= 11);
  const library = listShowcaseExamples({ source: 'library' });
  assert.equal(library.length, 34);
  assert.ok(library.every((r) => r.concept && Array.isArray(r.archetypes)));
  assert.ok(examples.some((e) => e.id === 'showcase.emoji_fight'));
  assert.ok(examples.some((e) => e.id === 'showcase.bomb_explosion'));
});

test('validate_recipe and hash_recipe validate an AI-authored Schema 5 recipe end-to-end', () => {
  const aiRecipe = {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'ai.happy_sparkle',
    meta: { name: 'Happy Sparkle', category: 'reaction', origin: 'ai' },
    requires: {
      registry: 14,
      capabilities: ['emoji.character', 'expression.happy.joy', 'fx.magic.sparkles', 'audio.sound.chime'],
      audio: 'optional',
      haptics: 'optional',
      fallback: 'none',
    },
    characters: [{ id: 'lead', emoji: '😄', at: [0.5, 0.52], scale: 1.2, duration: 2.0 }],
    expressions: [{ character: 'lead', expression: 'expression.happy.joy', start: 0.1, duration: 1.6 }],
    fx: [{ fx: 'fx.magic.sparkles', at: { character: 'lead' }, start: 0.2, duration: 1.5 }],
    audio: { cues: [{ t: 0.2, sound: 'chime', intensity: 0.7 }] },
  };
  const res = callTool('validate_recipe', { recipe: aiRecipe });
  assert.equal(res.ok, true, JSON.stringify(res.problems));
  assert.equal(res.playable.ios, true);

  const hashed = hashRecipeTool({ recipe: aiRecipe });
  assert.match(hashed.contentHash, /^sha256:[0-9a-f]{64}$/);
});

test('inspect_plan compiles a Schema 5 recipe through HaloFXRender and reports tracks and budget', { skip: process.platform !== 'darwin' }, () => {
  const recipe = readJSON('recipes/examples/emoji-fight.v5.json');
  const res = inspectPlanTool({ recipe, seed: 42 });
  assert.equal(res.ok, true, JSON.stringify(res));
  assert.equal(res.runtimePlan.id, 'showcase.emoji_fight');
  assert.equal(res.runtimePlan.counts.characters, 2);
  assert.equal(res.runtimePlan.budget.pass, true);
  assert.ok(res.runtimePlan.duration > 0.5 && res.runtimePlan.duration <= 5.0);
});

test('render_recipe renders keyframes, evaluates Halo Emoji gates, and formats MCP image blocks', { skip: process.platform !== 'darwin' }, () => {
  clearRenderReceiptsForTest();
  const recipe = readJSON('recipes/examples/celebration.v5.json');
  const outDir = mkdtempSync(join(tmpdir(), 'halo-mcp-render-test-'));
  try {
    const res = renderRecipeTool({ recipe, seed: 42, keyframes: 3, outDir });
    assert.equal(res.ok, true, JSON.stringify(res));
    assert.match(res.contentHash, /^sha256:[0-9a-f]{64}$/);
    assert.equal(res.budget.pass, true);
    assert.equal(res.keyframes.length, 3);
    assert.equal(existsSync(res.receiptPath), true);
    for (const kf of res.keyframes) {
      assert.equal(existsSync(kf.path), true, `missing keyframe ${kf.path}`);
    }
    assert.ok(res.gates.maxEmojiPx >= 48, `expected legible emoji >= 48px, got ${res.gates.maxEmojiPx}`);
    assert.equal(res.gates.clipped, false);

    const blocks = formatMcpContent('render_recipe', res);
    assert.equal(blocks[0].type, 'text');
    assert.equal(blocks.filter((b) => b.type === 'image' && b.mimeType === 'image/png').length, 3);
  } finally {
    rmSync(outDir, { recursive: true, force: true });
  }
});

test('evaluate_recipe attaches a strip per theme and one of a polished catalogue recipe', { skip: process.platform !== 'darwin' }, () => {
  const recipe = { ...readJSON('recipes/library/kiss_burst.v5.json'), id: 'test.strips' };
  const res = callTool('evaluate_recipe', { recipe, determinism: 'plan', strip: 6 });
  try {
    assert.deepEqual(res.strips.map((s) => s.theme), ['dark', 'light', 'dark']);
    assert.ok(readJSON(`recipes/library/${res.strips[2].reference}.v5.json`), 'the reference is a catalogue recipe');
    for (const s of res.strips) assert.equal(s.times.length, 6);
    assert.equal(formatMcpContent('evaluate_recipe', res).filter((b) => b.type === 'image').length, 3, 'strips replace the single frames');
    assert.equal(callTool('evaluate_recipe', { recipe, determinism: 'plan', strip: 6, reference: 'none' }).strips.length, 2);
  } finally {
    rmSync(res.outDir, { recursive: true, force: true });
  }
});

test('publish_recipe needs an accepted evaluation of the exact bytes; library and examples also need human approval', { skip: process.platform !== 'darwin' }, () => {
  clearRenderReceiptsForTest();
  const base = readJSON('recipes/library/kiss_burst.v5.json');
  const shareable = { ...base, id: 'test.publish_gate_check' };

  // 1. Refused before any evaluation, wherever it goes.
  const refused = publishRecipeTool({ recipe: shareable });
  assert.equal(refused.ok, false);
  assert.ok(refused.problems.some((p) => p.path === 'evaluation'));

  const draftPath = resolve(ROOT, 'recipes/drafts/test.publish_gate_check.v5.json');
  const reportPath = resolve(ROOT, 'recipes/drafts/test.publish_gate_check.report.json');
  const outDir = mkdtempSync(join(tmpdir(), 'halo-mcp-publish-test-'));
  try {
    // A catalogue recipe under a new id is a duplicate of itself in the library: evaluated, but not accepted.
    const evaluated = callTool('evaluate_recipe', { recipe: shareable, outDir, includeImages: false, themes: ['dark'], determinism: 'plan' });
    assert.equal(evaluated.ok, true);
    assert.equal(evaluated.accepted, false);
    assert.equal(evaluated.diversity.verdict, 'duplicate');
    const dup = publishRecipeTool({ recipe: shareable });
    assert.equal(dup.ok, false);
    assert.ok(dup.problems.some((p) => p.path === 'evaluation' && /duplicate/.test(p.message)));

    // Path traversal is always refused.
    const badName = publishRecipeTool({ recipe: shareable, filename: '../escape.v5.json' });
    assert.ok(badName.problems.some((p) => p.path === 'filename'));

    // Library publishing needs humanApproved.
    const lib = publishRecipeTool({ recipe: shareable, destination: 'library' });
    assert.ok(lib.problems.some((p) => p.path === 'humanApproved'));
  } finally {
    rmSync(outDir, { recursive: true, force: true });
    rmSync(draftPath, { force: true });
    rmSync(reportPath, { force: true });
  }
});
