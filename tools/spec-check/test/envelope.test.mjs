import { test } from 'node:test';
import assert from 'node:assert/strict';
import { MAX_RECIPE_BYTES, parseRecipeText } from '../src/load.mjs';

test('V0 rejects recipes over the size limit', () => {
  const text = JSON.stringify({ pad: 'x'.repeat(MAX_RECIPE_BYTES) });
  assert.equal(parseRecipeText(text).problems[0].rule, 'V0');
});

test('V0 rejects text that is not JSON', () => {
  assert.match(parseRecipeText('{ nope').problems[0].message, /not JSON/);
});

test('V0 rejects nesting deeper than 32', () => {
  const text = '['.repeat(40) + ']'.repeat(40);
  assert.match(parseRecipeText(text).problems[0].message, /nesting/);
});

test('V0 accepts a small JSON document', () => {
  assert.deepEqual(parseRecipeText('{"a":[1,2]}').recipe, { a: [1, 2] });
});
