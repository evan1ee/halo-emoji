import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkWebCoreSource } from '../src/web-core.mjs';

test('relative .ts imports and plain computation pass', () => {
  assert.deepEqual(checkWebCoreSource("import { SplitMix } from './splitMix.ts';\nexport * from './a.ts';\nconst x = Math.floor(2);"), []);
});

test('platform globals and package imports are refused', () => {
  assert.deepEqual(checkWebCoreSource("const c = new AudioContext();"), ['uses AudioContext']);
  assert.deepEqual(checkWebCoreSource("window.alert('x');"), ['uses window']);
  assert.deepEqual(checkWebCoreSource("import fs from 'node:fs';"), ["imports 'node:fs' (only relative modules)"]);
  assert.deepEqual(checkWebCoreSource("import { a } from './a';"), ["imports './a' without the .ts extension"]);
});

test('names in comments, strings and as properties do not count', () => {
  assert.deepEqual(checkWebCoreSource("// window\nconst s = 'document';\nconst o = { process: 1 }; o.process;"), []);
});
