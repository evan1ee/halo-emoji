#!/usr/bin/env node
// Usage: halo-fx-validate <recipe.json>...  Exit 1 if any recipe has problems.
import { readFileSync } from 'node:fs';
import { loadSpec, validateRecipeText } from '../src/load.mjs';

const files = process.argv.slice(2);
if (!files.length) {
  console.error('usage: halo-fx-validate <recipe.json>...');
  process.exit(2);
}
const spec = loadSpec();
let failed = 0;
for (const file of files) {
  const result = validateRecipeText(readFileSync(file, 'utf8'), spec);
  if (result.ok) {
    const where = Object.entries(result.playable).map(([p, ok]) => `${p}:${ok ? 'yes' : 'no'}`).join(' ');
    console.log(`ok   ${file}  (${result.capabilities.length} capabilities, ends ~${result.estimatedEnd.toFixed(2)}s, playable ${where})`);
  } else {
    failed++;
    console.log(`FAIL ${file}`);
    for (const p of result.problems) console.log(`     [${p.rule}] ${p.path}: ${p.message}`);
  }
}
process.exit(failed ? 1 : 0);
