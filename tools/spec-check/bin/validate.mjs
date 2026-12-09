#!/usr/bin/env node
// Usage: halo-fx-validate [--share] <recipe.json>...  Exit 1 if any recipe has problems.
// --share also applies the wire rules for sharing over Matrix (W1 size, W2 attribution).
import { readFileSync } from 'node:fs';
import { checkShareable, loadSpec, validateRecipeText } from '../src/load.mjs';

const share = process.argv.includes('--share');
const files = process.argv.slice(2).filter((a) => a !== '--share');
if (!files.length) {
  console.error('usage: halo-fx-validate <recipe.json>...');
  process.exit(2);
}
const spec = loadSpec();
let failed = 0;
for (const file of files) {
  const text = readFileSync(file, 'utf8');
  const result = validateRecipeText(text, spec);
  if (result.ok && share) {
    const wire = checkShareable(JSON.parse(text));
    if (wire.length) Object.assign(result, { ok: false, problems: wire });
  }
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
