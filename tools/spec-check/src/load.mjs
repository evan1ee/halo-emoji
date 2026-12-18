// Loads the spec artifacts and builds the structural validator. Shared by the CLI and check-all.
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';
import { canonicalJSON } from './integrity.mjs';
import { indexRegistry, validateSemantics } from './semantic.mjs';

export { canonicalJSON, contentHash, signedManifest, ancestorManifest, blockedBy } from './integrity.mjs';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
export const readJSON = (path) => JSON.parse(readFileSync(resolve(ROOT, path), 'utf8'));

export function loadSpec() {
  const ajv = new Ajv2020({ allErrors: true, strict: true, strictTuples: false, allowUnionTypes: true });
  const recipeSchema = readJSON('spec/recipe/v4/recipe.schema.json');
  const recipeV5Schema = readJSON('spec/recipe/v5/recipe.schema.json');
  const capabilitySchema = readJSON('spec/capabilities/capabilities.schema.json');
  const registry = readJSON('spec/capabilities/registry.json');
  const blocklistSchema = readJSON('spec/moderation/blocklist.schema.json');
  return {
    registry,
    validateRecipeStructure: ajv.compile(recipeSchema),
    validateRecipeV5Structure: ajv.compile(recipeV5Schema),
    validateRegistryStructure: ajv.compile(capabilitySchema),
    validateBlocklistStructure: ajv.compile(blocklistSchema),
    index: indexRegistry(registry),
  };
}

/** Structural then semantic validation; semantic runs only on structurally valid input. */
export function validateRecipe(recipe, spec) {
  const isV5 = recipe && typeof recipe === 'object' && (recipe.schema === 5 || recipe.format === 'halo-emoji.recipe');
  const validate = isV5 ? spec.validateRecipeV5Structure : spec.validateRecipeStructure;
  if (!validate(recipe)) {
    return {
      ok: false,
      problems: summarizeSchemaErrors(validate.errors).map((e) => ({ rule: 'schema', path: e.instancePath || '/', message: e.message })),
    };
  }
  const result = validateSemantics(recipe, spec.index);
  return { ok: result.problems.length === 0, ...result };
}

/**
 * Turn raw Ajv errors into the few an author can act on. A failed `oneOf` whose branches are told apart by a
 * `type` constant (layer motion, emitters, ...) reports only the branch the recipe chose, or, when the type
 * itself is unknown, one message listing the allowed types. Messages name the offending property or the
 * allowed values, and duplicates are removed. Order follows Ajv's.
 */
export function summarizeSchemaErrors(errors) {
  const list = errors ?? [];
  const drop = new Set();
  const added = [];
  for (const o of list.filter((e) => e.keyword === 'oneOf')) {
    const base = `${o.schemaPath}/`;
    const typePath = `${o.instancePath}/type`;
    const branches = new Map();
    for (const e of list) {
      if (e === o || !e.schemaPath.startsWith(base)) continue;
      if (e.instancePath !== o.instancePath && !e.instancePath.startsWith(`${o.instancePath}/`)) continue;
      const branch = Number(e.schemaPath.slice(base.length).split('/')[0]);
      if (!Number.isInteger(branch)) continue;
      if (!branches.has(branch)) branches.set(branch, []);
      branches.get(branch).push(e);
    }
    const mismatched = (errs) => errs.some((e) => e.keyword === 'const' && e.instancePath === typePath);
    if (![...branches.values()].some(mismatched)) continue; // not a type-discriminated oneOf: keep Ajv's report
    const chosen = [...branches.values()].filter((errs) => !mismatched(errs));
    drop.add(o);
    for (const errs of branches.values()) for (const e of errs) drop.add(e);
    if (chosen.length === 1) for (const e of chosen[0]) drop.delete(e);
    else {
      const allowed = [...new Set([...branches.values()].flat().filter((e) => e.keyword === 'const' && e.instancePath === typePath).map((e) => e.params.allowedValue))];
      added.push({ instancePath: typePath, message: `must be one of: ${allowed.join(', ')}` });
    }
  }
  const describe = (e) => {
    if (e.keyword === 'additionalProperties') return `must NOT have additional property \`${e.params.additionalProperty}\``;
    if (e.keyword === 'enum') return `must be one of: ${e.params.allowedValues.join(', ')}`;
    if (e.keyword === 'const') return `must be \`${e.params.allowedValue}\``;
    return e.message;
  };
  const seen = new Set();
  return [...list.filter((e) => !drop.has(e)).map((e) => ({ instancePath: e.instancePath, message: describe(e) })), ...added].filter((e) => {
    const key = `${e.instancePath}\u0000${e.message}`;
    return seen.has(key) ? false : (seen.add(key), true);
  });
}

export const MAX_RECIPE_BYTES = 256 * 1024;
export const MAX_DEPTH = 32;

/** V0 envelope: size, UTF-8 JSON and nesting depth. Returns { recipe } or { problems }. */
export function parseRecipeText(text) {
  const bytes = Buffer.byteLength(text, 'utf8');
  if (bytes > MAX_RECIPE_BYTES) return { problems: [{ rule: 'V0', path: '/', message: `recipe is ${bytes} bytes (limit ${MAX_RECIPE_BYTES})` }] };
  let recipe;
  try { recipe = JSON.parse(text); } catch (e) { return { problems: [{ rule: 'V0', path: '/', message: `not JSON: ${e.message}` }] }; }
  const depth = (v) => (v && typeof v === 'object' ? 1 + Math.max(0, ...Object.values(v).map(depth)) : 0);
  if (depth(recipe) > MAX_DEPTH) return { problems: [{ rule: 'V0', path: '/', message: `nesting deeper than ${MAX_DEPTH}` }] };
  return { recipe };
}

/** V0 then structure then semantics, from text. */
export function validateRecipeText(text, spec) {
  const parsed = parseRecipeText(text);
  return parsed.problems ? { ok: false, problems: parsed.problems } : validateRecipe(parsed.recipe, spec);
}

export const MAX_SHARED_RECIPE_BYTES = 32 * 1024;

/** Wire rules for sharing (ADR-0013, ADR-0018): W1 size, W2 attribution and permission. Run after validateRecipe. */
export function checkShareable(recipe) {
  const problems = [];
  const bytes = Buffer.byteLength(canonicalJSON(recipe), 'utf8');
  if (bytes > MAX_SHARED_RECIPE_BYTES) problems.push({ rule: 'W1', path: '/', message: `canonical JSON is ${bytes} bytes; shared recipes are limited to ${MAX_SHARED_RECIPE_BYTES}` });
  if (!recipe.meta?.author) problems.push({ rule: 'W2', path: '/meta/author', message: 'shared recipes must carry their author' });
  if (!recipe.meta?.sharing) problems.push({ rule: 'W2', path: '/meta/sharing', message: 'shared recipes must declare a sharing permission' });
  return problems;
}

/** Compile a standalone JSON Schema (draft 2020-12), e.g. an MCP tool's inputSchema, with the same Ajv settings. */
export function compileSchema(schema) {
  const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true });
  return ajv.compile(schema);
}
