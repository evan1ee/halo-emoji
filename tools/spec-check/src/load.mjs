// Loads the spec artifacts and builds the structural validator. Shared by the CLI and check-all.
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';
import { indexRegistry, validateSemantics } from './semantic.mjs';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
export const readJSON = (path) => JSON.parse(readFileSync(resolve(ROOT, path), 'utf8'));

export function loadSpec() {
  const ajv = new Ajv2020({ allErrors: true, strict: true, strictTuples: false, allowUnionTypes: true });
  const recipeSchema = readJSON('spec/recipe/v4/recipe.schema.json');
  const capabilitySchema = readJSON('spec/capabilities/capabilities.schema.json');
  const registry = readJSON('spec/capabilities/registry.json');
  return {
    registry,
    validateRecipeStructure: ajv.compile(recipeSchema),
    validateRegistryStructure: ajv.compile(capabilitySchema),
    index: indexRegistry(registry),
  };
}

/** Structural then semantic validation; semantic runs only on structurally valid input. */
export function validateRecipe(recipe, spec) {
  if (!spec.validateRecipeStructure(recipe)) {
    return {
      ok: false,
      problems: spec.validateRecipeStructure.errors.map((e) => ({ rule: 'schema', path: e.instancePath || '/', message: e.message })),
    };
  }
  const result = validateSemantics(recipe, spec.index);
  return { ok: result.problems.length === 0, ...result };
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

/** Canonical JSON (RFC 8785 for the values recipes use): sorted keys, no whitespace, ECMAScript number form. */
export function canonicalJSON(value) {
  if (Array.isArray(value)) return `[${value.map(canonicalJSON).join(',')}]`;
  if (value && typeof value === 'object') {
    return `{${Object.keys(value).sort().map((k) => `${JSON.stringify(k)}:${canonicalJSON(value[k])}`).join(',')}}`;
  }
  return JSON.stringify(value);
}

/** Wire rules for sharing (ADR-0013, ADR-0018): W1 size, W2 attribution and permission. Run after validateRecipe. */
export function checkShareable(recipe) {
  const problems = [];
  const bytes = Buffer.byteLength(canonicalJSON(recipe), 'utf8');
  if (bytes > MAX_SHARED_RECIPE_BYTES) problems.push({ rule: 'W1', path: '/', message: `canonical JSON is ${bytes} bytes; shared recipes are limited to ${MAX_SHARED_RECIPE_BYTES}` });
  if (!recipe.meta?.author) problems.push({ rule: 'W2', path: '/meta/author', message: 'shared recipes must carry their author' });
  if (!recipe.meta?.sharing) problems.push({ rule: 'W2', path: '/meta/sharing', message: 'shared recipes must declare a sharing permission' });
  return problems;
}
