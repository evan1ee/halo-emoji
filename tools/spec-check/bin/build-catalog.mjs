#!/usr/bin/env node
// Writes the generated files of the expressive capability catalog (ADR-0033): the probes, the catalog and its matrix.
// After changing a probe, record the evidence (docs/decisions/0033-expressive-capability-catalog.md), then run this again.
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { ROOT } from '../src/load.mjs';
import { generated, taxonomyProblemsNow } from '../src/catalog-files.mjs';

const problems = taxonomyProblemsNow();
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
for (const [path, text] of Object.entries(generated())) { writeFileSync(resolve(ROOT, path), text); console.log(`wrote ${path}`); }
