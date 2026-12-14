import assert from 'node:assert/strict';
import test from 'node:test';
import {
  TOOL_DEFINITIONS,
  callTool,
  getRecipeSchema,
  hashRecipeTool,
  listCapabilities,
  listShowcaseExamples,
  validateRecipeTool,
} from '../src/tools.mjs';

test('MCP server exposes 5 Halo Emoji authoring tools', () => {
  assert.equal(TOOL_DEFINITIONS.length, 5);
  assert.deepEqual(
    TOOL_DEFINITIONS.map((t) => t.name),
    ['list_capabilities', 'get_recipe_schema', 'validate_recipe', 'list_showcase_examples', 'hash_recipe'],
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
  assert.equal(actions.count, 20);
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
