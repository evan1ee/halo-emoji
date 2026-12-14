// Pure tool handlers for the Halo Emoji local MCP server (ADR-0029, ADR-0030).
// Calls tools/spec-check in-process so AI authoring always validates against the live schema and Capability Registry.
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  ROOT,
  checkShareable,
  contentHash,
  loadSpec,
  readJSON,
  signedManifest,
  validateRecipe,
} from '../../spec-check/src/load.mjs';

let cachedSpec;
const getSpec = () => (cachedSpec ??= loadSpec());

export const TOOL_DEFINITIONS = [
  {
    name: 'list_capabilities',
    description: 'List registered Halo Emoji capabilities from spec/capabilities/registry.json. Filter by kind (emoji, expression, fx, interaction-action, sound, haptic, etc.) or platform (ios, web). Excludes deprecated clip-art emblems by default.',
    inputSchema: {
      type: 'object',
      properties: {
        kind: { type: 'string', description: 'Optional capability kind filter (e.g. emoji, expression, fx, interaction-action, sound, haptic).' },
        platform: { type: 'string', enum: ['ios', 'web'], description: 'Optional platform playable filter.' },
        includeDeprecated: { type: 'boolean', description: 'Include deprecated capabilities (default false).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_recipe_schema',
    description: 'Return the JSON Schema for Halo Emoji recipes (schema 5 by default) or legacy Halo FX (schema 4).',
    inputSchema: {
      type: 'object',
      properties: {
        version: { type: 'integer', enum: [4, 5], default: 5 },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'validate_recipe',
    description: 'Validate a Halo Emoji recipe JSON object against Schema 5, the Capability Registry, semantic rules S1-S20 (including emoji grapheme checks, emblem ban Q4a, and event DAG acyclicity), and optional wire sharing rules.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object', description: 'The full recipe JSON object.' },
        share: { type: 'boolean', description: 'Also enforce 32 KB wire size and attribution rules (W1/W2).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'list_showcase_examples',
    description: 'List the validated Halo Emoji Schema 5 showcase recipes in recipes/examples/ with their ids, names, categories, and used capabilities.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
  },
  {
    name: 'hash_recipe',
    description: 'Compute the RFC 8785 canonical content hash and signed manifest for a valid recipe.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object' },
      },
      additionalProperties: false,
    },
  },
];

export function listCapabilities({ kind, platform, includeDeprecated = false } = {}) {
  const { registry } = getSpec();
  let items = registry.capabilities;
  if (!includeDeprecated) {
    items = items.filter((c) => !c.deprecated && !c.id.startsWith('shape.emblem'));
  }
  if (kind) items = items.filter((c) => c.kind === kind);
  if (platform) items = items.filter((c) => ['recipe', 'degraded'].includes(c.platforms?.[platform]));
  return {
    registryRevision: registry.registry,
    recipeSchema: registry.recipeSchema,
    count: items.length,
    capabilities: items.map((c) => ({
      id: c.id,
      kind: c.kind,
      summary: c.summary,
      platforms: c.platforms,
    })),
  };
}

export function getRecipeSchema({ version = 5 } = {}) {
  const path = version === 4 ? 'spec/recipe/v4/recipe.schema.json' : 'spec/recipe/v5/recipe.schema.json';
  return readJSON(path);
}

export function validateRecipeTool({ recipe, share = false }) {
  const spec = getSpec();
  const res = validateRecipe(recipe, spec);
  const problems = [...(res.problems ?? [])];
  if (res.ok && share) {
    problems.push(...checkShareable(recipe));
  }
  return {
    ok: problems.length === 0,
    problems,
    capabilities: res.capabilities ?? [],
    playable: res.playable ?? { ios: false, web: false },
    estimatedEnd: res.estimatedEnd ?? 0,
  };
}

export function listShowcaseExamples() {
  const dir = resolve(ROOT, 'recipes/examples');
  const files = readdirSync(dir).filter((f) => f.endsWith('.v5.json')).sort();
  return files.map((file) => {
    const r = readJSON(`recipes/examples/${file}`);
    return {
      file: `recipes/examples/${file}`,
      id: r.id,
      name: r.meta?.name,
      category: r.meta?.category,
      characters: (r.characters ?? []).map((c) => ({ id: c.id, emoji: c.emoji, role: c.role })),
      capabilities: r.requires?.capabilities ?? [],
    };
  });
}

export function hashRecipeTool({ recipe }) {
  return {
    contentHash: contentHash(recipe),
    signedManifest: signedManifest(recipe),
  };
}

export function callTool(name, args = {}) {
  switch (name) {
    case 'list_capabilities': return listCapabilities(args);
    case 'get_recipe_schema': return getRecipeSchema(args);
    case 'validate_recipe': return validateRecipeTool(args);
    case 'list_showcase_examples': return listShowcaseExamples();
    case 'hash_recipe': return hashRecipeTool(args);
    default: throw new Error(`unknown tool: ${name}`);
  }
}
