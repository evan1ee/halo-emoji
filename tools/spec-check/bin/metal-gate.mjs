#!/usr/bin/env node
// Prints the M6 gate result for docs/performance/evidence/metal_timing.json.
import { readJSON } from '../src/load.mjs';
import { evaluateMetalGate } from '../src/metal-gate.mjs';

const result = evaluateMetalGate(readJSON('docs/performance/evidence/metal_timing.json'));
console.log(`passed: ${result.passed.join(', ') || 'none'}`);
console.log(`failed: ${result.failed.join(', ') || 'none'}`);
console.log(`ignored runs (simulator or incomplete): ${result.ignored}`);
