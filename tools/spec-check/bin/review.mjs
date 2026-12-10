#!/usr/bin/env node
// Blind review kit helper.
//   node tools/spec-check/bin/review.mjs sheet <kit-dir> <reviewer>   writes <kit-dir>/scores-<reviewer>.csv (blank)
//   node tools/spec-check/bin/review.mjs result <kit-dir>             reads key.json and every scores-*.csv, prints results
// Render the kit first: EffectReviewVideoTests (TEST_RUNNER_HALO_REVIEW_DIR=<kit-dir>).
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { CRITERIA, blankSheet, decide, parseSheet } from '../src/review.mjs';

const [command, dir, reviewer] = process.argv.slice(2);
const key = () => JSON.parse(readFileSync(join(dir, 'key.json'), 'utf8'));
if (command === 'sheet' && dir && reviewer) {
  const out = join(dir, `scores-${reviewer}.csv`);
  if (existsSync(out)) { console.error(`${out} exists; not overwritten`); process.exit(1); }
  writeFileSync(out, blankSheet(Object.keys(key().codes)));
  console.log(`wrote ${out}: score each code 1–5 on ${CRITERIA.join(', ')}, and describe it in one sentence`);
} else if (command === 'result' && dir) {
  const sheets = Object.fromEntries(readdirSync(dir).filter((f) => /^scores-.+\.csv$/.test(f))
    .map((f) => [f.slice(7, -4), parseSheet(readFileSync(join(dir, f), 'utf8'))]));
  const results = decide(key(), sheets);
  for (const r of results) {
    const detail = r.reviewers.map((p) => `${p.reviewer} ${p.mean.toFixed(2)}${p.low.length ? ` low: ${p.low.join(' ')}` : ''}`).join('; ');
    console.log(`${r.pass ? 'PASS' : r.complete ? 'FAIL' : 'OPEN'}  ${r.id.padEnd(20)} ${detail}`);
  }
  console.log(`\n${results.filter((r) => r.pass).length} of ${results.length} pass`);
} else {
  console.error('usage: review.mjs sheet <kit-dir> <reviewer> | review.mjs result <kit-dir>');
  process.exit(2);
}
