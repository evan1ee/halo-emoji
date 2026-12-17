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

test('MCP server exposes 8 Halo Emoji authoring, inspection, rendering, and publish tools', () => {
  assert.equal(TOOL_DEFINITIONS.length, 8);
  assert.deepEqual(
    TOOL_DEFINITIONS.map((t) => t.name),
    [
      'list_capabilities',
      'get_recipe_schema',
      'validate_recipe',
      'list_showcase_examples',
      'hash_recipe',
      'inspect_plan',
      'render_recipe',
      'publish_recipe',
    ],
  );
});

test('list_capabilities dynamically queries registry rev 14 and excludes deprecated emblems by default', () => {
  const all = listCapabilities();
  assert.ok(all.registryRevision >= 14);
  assert.equal(all.capabilities.some((c) => c.id.startsWith('shape.emblem')), false);

  const exprs = listCapabilities({ kind: 'expression', platform: 'ios' });
  assert.equal(exprs.count, 26);

  const fx = listCapabilities({ kind: 'fx', platform: 'ios' });
  assert.equal(fx.count, 12);

  const actions = listCapabilities({ kind: 'interaction-action', platform: 'ios' });
  assert.equal(actions.count, 26);
});

test('get_recipe_schema returns Schema 5 by default', () => {
  const s5 = getRecipeSchema();
  assert.equal(s5.properties.format.const, 'halo-emoji.recipe');
  assert.equal(s5.properties.schema.const, 5);
});

test('list_showcase_examples returns all Halo Emoji v5 examples', () => {
  const examples = listShowcaseExamples();
  assert.ok(examples.length >= 11);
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

test('publish_recipe enforces humanApproved, shareable attribution, and exact-hash render receipt (ADR-0029 §7)', { skip: process.platform !== 'darwin' }, () => {
  clearRenderReceiptsForTest();
  const base = readJSON('recipes/examples/celebration.v5.json');
  const shareable = {
    ...base,
    id: 'test.publish_gate_check',
    meta: {
      ...base.meta,
      author: { kind: 'creator', id: 'cr_0123456789abcdefghjkmnpqrs' },
      sharing: { permission: 'public' },
    },
  };

  // 1. Refused without humanApproved or render receipt.
  const refusedNoApproval = publishRecipeTool({ recipe: shareable, humanApproved: false });
  assert.equal(refusedNoApproval.ok, false);
  assert.ok(refusedNoApproval.problems.some((p) => p.path === 'humanApproved'));
  assert.ok(refusedNoApproval.problems.some((p) => p.path === 'render'));

  // 2. Render first, then verify path traversal is refused and valid publish succeeds (if gates pass).
  const outDir = mkdtempSync(join(tmpdir(), 'halo-mcp-publish-test-'));
  const publishedPath = resolve(ROOT, 'recipes/library/test.publish_gate_check.v5.json');
  try {
    const rendered = renderRecipeTool({ recipe: shareable, seed: 42, keyframes: 2, outDir });
    assert.equal(rendered.ok, true);

    // Path traversal filename is always refused.
    const badName = publishRecipeTool({ recipe: shareable, humanApproved: true, filename: '../escape.v5.json' });
    assert.equal(badName.ok, false);
    assert.ok(badName.problems.some((p) => p.path === 'filename'));

    // Mutated recipe (different content hash) is refused even after rendering the original.
    const mutated = { ...shareable, meta: { ...shareable.meta, name: 'Mutated After Render' } };
    const staleHash = publishRecipeTool({ recipe: mutated, humanApproved: true });
    assert.equal(staleHash.ok, false);
    assert.ok(staleHash.problems.some((p) => p.path === 'render'));

    // If automated gates pass, publish writes cleanly; otherwise it refuses on gates.
    const pub = publishRecipeTool({ recipe: shareable, humanApproved: true });
    if (rendered.gates.pass) {
      assert.equal(pub.ok, true, JSON.stringify(pub));
      assert.equal(pub.path, 'recipes/library/test.publish_gate_check.v5.json');
      assert.equal(existsSync(publishedPath), true);
    } else {
      assert.equal(pub.ok, false);
      assert.ok(pub.problems.some((p) => p.path === 'gates'));
    }
  } finally {
    rmSync(outDir, { recursive: true, force: true });
    rmSync(publishedPath, { force: true });
  }
});
