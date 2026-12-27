#!/usr/bin/env node
// Records spec/conformance/integrity_v1.json, which Node and Swift are both tested against. Run it after a catalogue recipe
// or a case in src/integrity-vectors.mjs changes:
//   node tools/spec-check/bin/record-integrity-vectors.mjs
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { VECTORS_PATH, integrityVectors } from '../src/integrity-vectors.mjs';
import { ROOT } from '../src/load.mjs';

writeFileSync(join(ROOT, VECTORS_PATH), `${JSON.stringify(integrityVectors(), null, 2)}\n`);
console.log(`wrote ${VECTORS_PATH}`);
