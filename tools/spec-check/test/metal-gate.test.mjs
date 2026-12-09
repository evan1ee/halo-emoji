import { test } from 'node:test';
import assert from 'node:assert/strict';
import { evaluateMetalGate, swiftGatePairs } from '../src/metal-gate.mjs';

const effects = (pass) => Array.from({ length: 20 }, (_, i) => ({ id: `e${i}`, passes: pass || i > 0 }));

test('a platform-family pair passes only when every effect of every device run passes', () => {
  const r = evaluateMetalGate({ runs: [
    { platform: 'ios', gpuFamily: 9, simulator: false, effects: effects(true) },
    { platform: 'ios', gpuFamily: 8, simulator: false, effects: effects(false) },
    { platform: 'macos', gpuFamily: 8, simulator: false, effects: effects(true) },
    { platform: 'macos', gpuFamily: 8, simulator: false, effects: effects(false) },
  ] });
  assert.deepEqual(r.passed, ['ios-9']);
  assert.deepEqual(r.failed, ['ios-8', 'macos-8']);
});

test('simulator and incomplete runs never count', () => {
  const r = evaluateMetalGate({ runs: [
    { platform: 'ios', gpuFamily: 9, simulator: true, effects: effects(true) },
    { platform: 'ios', gpuFamily: 9, simulator: false, effects: effects(true).slice(0, 5) },
  ] });
  assert.deepEqual(r.passed, []);
  assert.equal(r.ignored, 2);
});

test('the Swift gate set is read from source', () => {
  assert.deepEqual(swiftGatePairs('package static let passed: Set<String> = ["macos-8", "ios-9"]'), ['ios-9', 'macos-8']);
  assert.deepEqual(swiftGatePairs('package static let passed: Set<String> = []'), []);
});
