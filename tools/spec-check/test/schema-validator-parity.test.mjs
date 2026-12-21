import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { loadSpec, readJSON } from '../src/load.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');

// Annotation / structural meta-keywords that do not impose validation rules.
const META_KEYWORDS = new Set(['$schema', '$id', 'title', 'description', '$defs', '$comment']);

// Validation keywords implemented in packages/ios/Sources/HaloFXCore/RecipeSchemaValidator.swift.
const SWIFT_VALIDATION_KEYWORDS = [
  '$ref', 'not', 'type', 'const', 'enum', 'oneOf',
  'minimum', 'maximum', 'exclusiveMinimum', 'exclusiveMaximum',
  'minLength', 'maxLength', 'pattern',
  'minItems', 'maxItems', 'uniqueItems', 'prefixItems', 'items',
  'properties', 'required', 'propertyNames', 'additionalProperties',
  'minProperties', 'maxProperties',
];

function collectSchemaKeywords(schema) {
  const used = new Set();
  let usesArrayType = false;
  function walk(node, inMap = false) {
    if (!node || typeof node !== 'object' || Array.isArray(node)) return;
    if (inMap) {
      for (const value of Object.values(node)) walk(value, false);
      return;
    }
    for (const [key, value] of Object.entries(node)) {
      used.add(key);
      if (key === 'type' && Array.isArray(value)) usesArrayType = true;
      if (key === 'properties' || key === '$defs') walk(value, true);
      else if (key === 'oneOf' || key === 'anyOf' || key === 'allOf' || key === 'prefixItems') {
        if (Array.isArray(value)) value.forEach((entry) => walk(entry, false));
      } else if (typeof value === 'object') {
        walk(value, false);
      }
    }
  }
  walk(schema, false);
  return { used, usesArrayType };
}

test('RecipeSchemaValidator.swift implements every JSON Schema keyword used by v4 and v5 schemas', () => {
  const swiftSource = fs.readFileSync(
    path.join(ROOT, 'packages/ios/Sources/HaloFXCore/RecipeSchemaValidator.swift'),
    'utf8',
  );

  // Confirm Swift source actually references every keyword we declare supported.
  for (const kw of SWIFT_VALIDATION_KEYWORDS) {
    assert.ok(
      swiftSource.includes(`"${kw}"`),
      `RecipeSchemaValidator.swift does not reference "${kw}"`,
    );
  }
  assert.ok(
    swiftSource.includes('schema["type"] as? [String]'),
    'RecipeSchemaValidator.swift must handle array `type` declarations',
  );

  const supported = new Set([...META_KEYWORDS, ...SWIFT_VALIDATION_KEYWORDS]);
  for (const rel of ['spec/recipe/v4/recipe.schema.json', 'spec/recipe/v5/recipe.schema.json']) {
    const schema = readJSON(rel);
    const { used, usesArrayType } = collectSchemaKeywords(schema);
    const unsupported = [...used].filter((k) => !supported.has(k));
    assert.deepEqual(
      unsupported,
      [],
      `${rel} uses JSON Schema keywords not implemented in RecipeSchemaValidator.swift: ${unsupported.join(', ')}`,
    );
    if (usesArrayType) {
      assert.ok(swiftSource.includes('schema["type"] as? [String]'));
    }
  }
});

test('Ajv matches every shared Schema 5 structural validation fixture (schema_v5_validation_v1.json)', () => {
  const spec = loadSpec();
  const suite = readJSON('spec/conformance/schema_v5_validation_v1.json');
  assert.ok(Array.isArray(suite.cases) && suite.cases.length >= 6);

  for (const tc of suite.cases) {
    const ok = spec.validateRecipeV5Structure(tc.recipe);
    assert.equal(
      Boolean(ok),
      tc.valid,
      `${tc.id}: expected valid=${tc.valid}, got ${Boolean(ok)} (${JSON.stringify(spec.validateRecipeV5Structure.errors)})`,
    );
  }
});
