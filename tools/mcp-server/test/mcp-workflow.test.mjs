// The authoring workflow as a client sees it: discovery, JSON Patch authoring, diversity, evaluation, refinement and
// delivery, first in-process and then over the real stdio JSON-RPC transport.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { createInterface } from 'node:readline';
import { join } from 'node:path';
import test from 'node:test';
import { ROOT, readJSON } from '../../spec-check/src/load.mjs';
import { ToolInputError, applyJsonPatch, callTool, diffPaths, getRecipeSchema, getReferenceRecipe, listCapabilities, patchRecipeTool } from '../src/tools.mjs';

const darwin = process.platform === 'darwin';

test('discovery: schema definitions, capability detail with worked references, and reference recipes', () => {
  const defs = getRecipeSchema({ listDefs: true });
  assert.ok(defs.defs.includes('layer') && defs.defs.includes('characterKeyframe'));
  const layer = getRecipeSchema({ def: 'layer' });
  assert.ok(layer.schema.properties.emitter && layer.references.includes('span'));
  assert.throws(() => getRecipeSchema({ def: 'nope' }), ToolInputError);

  const caps = listCapabilities({ ids: ['material.volumetricFire'], detail: true });
  assert.equal(caps.count, 1);
  assert.ok(caps.capabilities[0].usedBy.includes('meteor_impact'));
  assert.throws(() => listCapabilities({ ids: ['shape.unicorn'] }), /unknown capability/);
  assert.throws(() => listCapabilities({ kind: 'nope' }), /known kinds/);

  const ref = getReferenceRecipe({ id: 'tornado_chaos' });
  assert.equal(ref.recipe.id, 'tornado_chaos');
  assert.ok(ref.fingerprint.facets.motion.length > 0);
  assert.throws(() => getReferenceRecipe({ file: '../package.json' }), /under recipes/);
});

test('authoring: JSON Patch builds a valid recipe from the skeleton and keeps requires in sync', () => {
  const created = patchRecipeTool({
    operations: [
      { op: 'replace', path: '/id', value: 'ai.patch_test' },
      { op: 'add', path: '/characters/-', value: { id: 'lead', role: 'lead', emoji: '🐝', at: [0.3, 0.6], duration: 2 } },
      { op: 'add', path: '/audio', value: { tracks: [{ events: [{ t: 0.2, sound: 'flutter' }] }] } },
    ],
  });
  assert.equal(created.ok, true, JSON.stringify(created.validation.problems));
  assert.deepEqual(created.requires.added.sort(), ['audio.sound.flutter', 'audio.tracks', 'emoji.character']);

  const moved = patchRecipeTool({ recipe: created.recipe, operations: [{ op: 'remove', path: '/audio' }] });
  assert.deepEqual(moved.requires.removed.sort(), ['audio.sound.flutter', 'audio.tracks']);
  assert.ok(!moved.recipe.requires.capabilities.includes('audio.tracks'));

  assert.throws(() => applyJsonPatch({}, [{ op: 'replace', path: '/missing', value: 1 }]), /nothing to replace/);
  assert.throws(() => applyJsonPatch({ a: [1] }, [{ op: 'add', path: '/a/9', value: 1 }]), /out of range/);
  assert.throws(() => applyJsonPatch({ a: 1 }, [{ op: 'test', path: '/a', value: 2 }]), /test failed/);
  assert.deepEqual(applyJsonPatch({ a: { b: 1 } }, [{ op: 'move', from: '/a/b', path: '/c' }]).document, { a: {}, c: 1 });
  assert.deepEqual(diffPaths({ a: 1, b: [1, 2] }, { a: 2, b: [1], c: 0 }), { added: ['/c'], removed: ['/b/1'], changed: ['/a'] });
});

test('input validation rejects bad arguments with actionable messages', () => {
  assert.throws(() => callTool('evaluate_recipe', { recipe: {}, themes: ['sepia'] }), /themes\/0 must be equal to one of the allowed values: dark, light/);
  assert.throws(() => callTool('validate_recipe', { recipe: {}, colour: 1 }), /must NOT have additional properties \(`colour`\)/);
  assert.throws(() => callTool('patch_recipe', {}), /must have required property 'operations'/);
  assert.throws(() => callTool('render_everything', {}), /unknown tool/);
});

test('explore_capabilities leads from the domains to a usable contract', () => {
  const overview = callTool('explore_capabilities', {});
  assert.deepEqual(overview.domains.map((d) => d.id), ['actions', 'fx', 'motion', 'composition', 'sensory', 'character', 'advanced']);
  assert.ok(JSON.stringify(overview).length < 8000, 'the overview must stay cheap to read');

  const family = callTool('explore_capabilities', { domain: 'motion', family: 'forces' });
  assert.ok(family.families[0].capabilities.some((c) => c.id === 'visual.forceFields'));
  const found = callTool('explore_capabilities', { query: 'recoil' });
  assert.ok(found.capabilities.some((c) => c.id === 'interaction.action.recoil'));

  const [field] = callTool('explore_capabilities', { ids: ['visual.forceFields'] }).capabilities;
  assert.ok(field.caveats.some((c) => /design points/.test(c)));
  assert.ok(field.contract.compatibility.length && field.contract.determinism);
  assert.ok(Object.keys(field.parameters).length > 5);

  for (const id of ['fx.fire.smoke', 'interaction.relation.attract', 'pass.lens']) {
    const [c] = callTool('explore_capabilities', { ids: [id] }).capabilities;
    assert.deepEqual(callTool('validate_recipe', { recipe: callTool('patch_recipe', { recipe: c.example.recipe, operations: [] }).recipe }).problems, [], `${id} example must be valid`);
  }
  const { gaps } = callTool('explore_capabilities', { gaps: true });
  assert.ok(gaps.some((g) => g.id === 'gap.live'));
  assert.ok(gaps.some((g) => g.id === 'gap.motion-blur' && g.type === 'quality'));
  assert.throws(() => callTool('explore_capabilities', { ids: ['shape.unicorn'] }), /unknown capability/);
  assert.throws(() => callTool('explore_capabilities', { domain: 'motion', family: 'nope' }), /Families:/);
  assert.throws(() => callTool('explore_capabilities', { family: 'forces' }), /needs its `domain`/);
});

test('explore_capabilities suggests partners that are valid and that no recipe has tried', () => {
  const corpus = ['library', 'examples', 'drafts'].flatMap((dir) => readdirSync(join(ROOT, 'recipes', dir)).filter((f) => f.endsWith('.v5.json')).map((f) => readJSON(`recipes/${dir}/${f}`).requires.capabilities));
  const seen = new Set();
  for (const id of ['visual.chains', 'pass.lens', 'fx.fire.smoke', 'motion.orbit', 'interaction.action.merge', 'material.ember']) {
    const [c] = callTool('explore_capabilities', { ids: [id] }).capabilities;
    assert.ok(c.untried.length >= 3, `${id} has too few ideas`);
    for (const { id: partner } of c.untried) {
      seen.add(partner);
      assert.ok(!corpus.some((list) => list.includes(id) && list.includes(partner)), `${id} and ${partner} were tried`);
      const made = callTool('explore_capabilities', { combine: [id, partner] });
      const checked = callTool('validate_recipe', { recipe: made.recipe });
      assert.deepEqual(checked.problems, []);
      assert.ok([id, partner].every((x) => checked.capabilities.includes(x)));
    }
  }
  assert.ok(seen.size >= 10, 'different capabilities get different ideas');
  assert.equal(callTool('explore_capabilities', { combine: ['motion.orbit', 'modifier.trail'] }).together, 'the same layer');
  assert.equal(callTool('explore_capabilities', { combine: ['visual.masks', 'render.3d'] }).ok, false);
  assert.throws(() => callTool('explore_capabilities', { combine: ['shape.unicorn', 'pass.lens'] }), /unknown capability/);
});

test('suggested combinations compile in the real engine', { skip: !darwin }, () => {
  for (const [id, partner] of [['visual.chains', 0], ['visual.liquid', 1], ['interaction.action.merge', 0], ['pass.lens', 3]]) {
    const [c] = callTool('explore_capabilities', { ids: [id] }).capabilities;
    const { recipe } = callTool('explore_capabilities', { combine: [id, c.untried[partner].id] });
    const { ok, runtimePlan } = callTool('inspect_plan', { recipe });
    assert.ok(ok, `${id} + ${c.untried[partner].id}: ${runtimePlan?.problems}`);
  }
});

test('validate_recipe warns about what the runtime will not play', () => {
  const recipe = readJSON('recipes/library/tornado_chaos.v5.json');
  assert.ok(!callTool('validate_recipe', { recipe }).warnings.some((w) => /Will not play/.test(w)), 'a shipped recipe plays all it asks for');
  recipe.visual.fields[0].vortices[0].radius = 0.32;
  const { ok, warnings } = callTool('validate_recipe', { recipe });
  assert.equal(ok, true);
  assert.ok(warnings.some((w) => /design points/.test(w) && w.includes('/visual/fields/0/vortices/0/radius')));
});

test('fingerprint_recipe flags a glyph swap as a duplicate and reports batch habits', () => {
  const base = readJSON('recipes/library/warm_hug.v5.json');
  const swap = structuredClone(base);
  swap.id = 'ai.swap';
  swap.characters.forEach((c) => { c.emoji = '🐻'; (c.keyframes ?? []).forEach((k) => { if (k.emoji) k.emoji = '🐼'; }); });
  const res = callTool('fingerprint_recipe', { recipe: swap, against: [base] });
  assert.equal(res.diversity.verdict, 'duplicate');
  assert.equal(res.diversity.nearest[0].id, 'warm_hug');
  assert.equal(res.batch.duplicates.length, 1);
  assert.ok(res.diversity.advice.some((a) => /behaviour/.test(a)));
});

/** A tiny MCP client over the real stdio transport. */
function client() {
  const proc = spawn(process.execPath, [join(ROOT, 'tools/mcp-server/bin/halo-emoji-mcp.mjs')], { cwd: ROOT, stdio: ['pipe', 'pipe', 'inherit'] });
  const pending = new Map();
  let next = 1;
  createInterface({ input: proc.stdout }).on('line', (line) => {
    const msg = JSON.parse(line);
    pending.get(msg.id)?.(msg);
    pending.delete(msg.id);
  });
  const request = (method, params) => new Promise((resolve) => {
    const id = next++;
    pending.set(id, resolve);
    proc.stdin.write(JSON.stringify({ jsonrpc: '2.0', id, method, params }) + '\n');
  });
  return { request, raw: (text) => new Promise((resolve) => { pending.set(null, resolve); proc.stdin.write(text + '\n'); }), close: () => proc.kill() };
}

test('stdio transport: negotiation, structured results, tool errors and protocol errors', async () => {
  const c = client();
  try {
    const init = await c.request('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'test', version: '0' } });
    assert.equal(init.result.protocolVersion, '2025-06-18');
    const old = await c.request('initialize', { protocolVersion: '1999-01-01' });
    assert.equal(old.result.protocolVersion, '2025-11-25');

    const list = await c.request('tools/list', {});
    assert.equal(list.result.tools.length, 14);

    const caps = await c.request('tools/call', { name: 'list_capabilities', arguments: { kind: 'material' } });
    assert.equal(caps.result.isError, false);
    assert.ok(caps.result.structuredContent.count > 0);
    assert.deepEqual(JSON.parse(caps.result.content[0].text), caps.result.structuredContent);

    const listed = await c.request('tools/call', { name: 'list_showcase_examples', arguments: { source: 'library' } });
    assert.equal(listed.result.structuredContent.items.length, 34);

    const bad = await c.request('tools/call', { name: 'validate_recipe', arguments: {} });
    assert.equal(bad.result.isError, true);
    assert.match(bad.result.content[0].text, /required property 'recipe'/);

    const unknown = await c.request('tools/call', { name: 'make_magic', arguments: {} });
    assert.equal(unknown.error.code, -32602);

    const parse = await c.raw('{not json');
    assert.equal(parse.error.code, -32700);

    const method = await c.request('resources/list', {});
    assert.equal(method.error.code, -32601);
  } finally {
    c.close();
  }
});

test('stdio transport: create → fingerprint → evaluate → refine → compare → refused publish', { skip: !darwin }, async () => {
  const c = client();
  const call = async (name, args) => {
    const res = await c.request('tools/call', { name, arguments: args });
    assert.equal(res.result.isError, false, res.result.content[0].text);
    return res.result.structuredContent;
  };
  try {
    await c.request('initialize', { protocolVersion: '2025-11-25' });
    const draft = await call('patch_recipe', {
      operations: [
        { op: 'replace', path: '/id', value: 'ai.workflow_probe' },
        { op: 'replace', path: '/meta/name', value: 'Workflow probe' },
        { op: 'add', path: '/characters/-', value: { id: 'lead', role: 'lead', emoji: '🙂', at: [0.5, 0.5], scale: 1.2, duration: 2 } },
        { op: 'add', path: '/fx', value: [{ fx: 'fx.magic.sparkles', at: { character: 'lead' }, start: 0.2, duration: 1.4 }] },
      ],
    });
    assert.equal(draft.ok, true);
    const fp = await call('fingerprint_recipe', { recipe: draft.recipe });
    assert.ok(fp.fingerprint.archetypes.some((a) => a.id === 'static-centred-hero'));

    const first = await call('evaluate_recipe', { recipe: draft.recipe, themes: ['dark'], keyframes: 2, includeImages: false });
    assert.equal(first.accepted, false);
    assert.ok(first.weakest.length > 0 && first.weakest[0].findings[0].paths.length > 0);

    const refined = await call('patch_recipe', {
      recipe: draft.recipe,
      operations: [
        { op: 'add', path: '/characters/0/keyframes', value: [{ t: 0.4, scale: 1.5, rotation: 0.3 }, { t: 0.9, at: [0.5, 0.35], emoji: '😄' }, { t: 1.6, scale: 1.1, rotation: 0 }] },
        { op: 'add', path: '/audio', value: { tracks: [{ events: [{ t: 0.4, sound: 'boing' }, { t: 0.9, sound: 'laughChime' }, { t: 1.6, sound: 'pop' }] }] } },
      ],
    });
    const second = await call('evaluate_recipe', { recipe: refined.recipe, themes: ['dark'], keyframes: 2, includeImages: false });
    const delta = await call('compare_recipes', { before: draft.recipe, after: refined.recipe });
    assert.ok(delta.added.includes('/characters/0/keyframes') && delta.added.includes('/audio'));
    assert.ok(delta.evaluation.dimensions.emoji_identity.after >= delta.evaluation.dimensions.emoji_identity.before);
    assert.ok(second.creative.mean > first.creative.mean, `${first.creative.mean} → ${second.creative.mean}`);

    const refused = await c.request('tools/call', { name: 'publish_recipe', arguments: { recipe: draft.recipe } });
    assert.equal(refused.result.isError, false);
    assert.equal(refused.result.structuredContent.ok, false);
  } finally {
    c.close();
  }
});
