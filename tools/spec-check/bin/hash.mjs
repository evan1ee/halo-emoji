#!/usr/bin/env node
// Usage: halo-fx-hash <recipe.json>...  Prints each recipe's content hash and the manifest a signature would cover.
import { readFileSync } from 'node:fs';
import { canonicalJSON, contentHash, signedManifest } from '../src/integrity.mjs';

const files = process.argv.slice(2);
if (!files.length) {
  console.error('usage: halo-fx-hash <recipe.json>...');
  process.exit(2);
}
for (const file of files) {
  const recipe = JSON.parse(readFileSync(file, 'utf8'));
  console.log(`${contentHash(recipe)}  ${file}`);
  console.log(`  manifest ${canonicalJSON(signedManifest(recipe))}`);
}
