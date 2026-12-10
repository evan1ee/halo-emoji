import assert from 'node:assert/strict';
import { test } from 'node:test';
import { CRITERIA, blankSheet, decide, parseSheet } from '../src/review.mjs';

const row = (code, scores, description = '') => [code, ...scores, description].join(',');
const sheet = (...rows) => [['code', ...CRITERIA, 'description'].join(','), ...rows].join('\n');
const key = { salt: 't', codes: { 'AAA-01': 'fireworks', 'BBB-02': 'heartbreak' } };

test('a blank sheet lists every code with empty scores', () => {
  const text = blankSheet(['BBB-02', 'AAA-01']);
  assert.match(text, /^code,readability,/);
  assert.equal(text.trim().split('\n').length, 3);
});

test('two reviewers, every criterion at least 3 and a mean at least 4, pass', () => {
  const a = parseSheet(sheet(row('AAA-01', [5, 4, 4, 5, 4, 4, 3, 4], '"Gold shells burst, then drift"'), row('BBB-02', [2, 3, 3, 3, 3, 3, 3, 3])));
  const b = parseSheet(sheet(row('AAA-01', [4, 4, 4, 4, 4, 4, 4, 4]), row('BBB-02', [4, 4, 4, 4, 4, 4, 4, 4])));
  assert.equal(a['AAA-01'].description, 'Gold shells burst, then drift');
  const results = Object.fromEntries(decide(key, { a, b }).map((r) => [r.id, r]));
  assert.equal(results.fireworks.pass, true);
  assert.equal(results.heartbreak.pass, false);
  assert.deepEqual(results.heartbreak.reviewers[0].low, ['readability']);
});

test('one reviewer is not enough, and a score outside 1–5 is refused', () => {
  const a = parseSheet(sheet(row('AAA-01', [5, 5, 5, 5, 5, 5, 5, 5])));
  assert.equal(decide(key, { a }).find((r) => r.id === 'fireworks').complete, false);
  assert.deepEqual(parseSheet(sheet(row('AAA-01', ['', '', '', '', '', '', '', '']))), {});
  assert.throws(() => parseSheet(sheet(row('AAA-01', [5, '', 5, 5, 5, 5, 5, 5]))), /must be 1–5/);
  assert.throws(() => parseSheet(sheet(row('AAA-01', [6, 5, 5, 5, 5, 5, 5, 5]))), /must be 1–5/);
});
