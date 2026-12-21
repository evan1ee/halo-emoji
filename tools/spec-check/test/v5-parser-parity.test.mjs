import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');

// Non-runtime / metadata-only keys in Schema 5 that the runtime compiler intentionally does not execute.
const NON_RUNTIME_TOP_KEYS = new Set([
  '$schema',
  'format',
  'schema',
  'meta',
  'requires',
  'assets',
  'signature',
  'extensions',
]);

// Visual keys handled by legacy glyphs/emblems or deprecated in Schema 5.
const OPTIONAL_VISUAL_KEYS = new Set(['glyphs']);

test('EffectRecipeV5+JSON.swift parses every runtime top-level and visual.* key declared in Schema 5', () => {
  const schemaPath = path.join(root, 'spec/recipe/v5/recipe.schema.json');
  const parserPath = path.join(root, 'packages/ios/Sources/HaloFXCore/EffectRecipeV5+JSON.swift');
  const templatesPath = path.join(root, 'packages/ios/Sources/HaloFXCore/EffectRecipeV5+Templates.swift');
  const scenePath = path.join(root, 'packages/ios/Sources/HaloFXCore/EffectRecipeV5+Scene.swift');
  const chainsPath = path.join(root, 'packages/ios/Sources/HaloFXCore/EffectRecipeV5+Chains.swift');
  const schema = JSON.parse(fs.readFileSync(schemaPath, 'utf8'));
  const parserSrc = fs.readFileSync(parserPath, 'utf8') + '\n' + fs.readFileSync(templatesPath, 'utf8') + '\n' + fs.readFileSync(scenePath, 'utf8') + '\n' + fs.readFileSync(chainsPath, 'utf8');

  for (const key of Object.keys(schema.properties)) {
    if (NON_RUNTIME_TOP_KEYS.has(key)) continue;
    assert.ok(
      parserSrc.includes(`"${key}"`),
      `Schema 5 top-level key "${key}" is not referenced in EffectRecipeV5+JSON.swift (silent drop risk)`
    );
  }

  const visualProps = schema.$defs?.visual?.properties ?? {};
  for (const key of Object.keys(visualProps)) {
    if (OPTIONAL_VISUAL_KEYS.has(key)) continue;
    assert.ok(
      parserSrc.includes(`"${key}"`),
      `Schema 5 visual.${key} is not referenced in EffectRecipeV5+JSON.swift (silent drop risk)`
    );
  }

  // Also ensure fxCue.layer and fxCue.params are parsed.
  assert.ok(parserSrc.includes('"layer"'), 'fxCue.layer must be parsed in EffectRecipeV5+JSON.swift');
  assert.ok(parserSrc.includes('"params"'), 'fxCue.params must be parsed in EffectRecipeV5+JSON.swift');
});
