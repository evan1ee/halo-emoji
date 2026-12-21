import assert from 'node:assert/strict';
import test from 'node:test';
import {
  checkDeterministicSwift,
  checkMcpServerSource,
  checkPortableSource,
  checkSwiftTargetBoundaries,
} from '../src/portability.mjs';
import { checkWebCoreSource } from '../src/web-core.mjs';
import { checkRegistrySwiftSync } from '../src/registry-sync.mjs';
import { ROOT, loadSpec, validateRecipe } from '../src/load.mjs';
import { blankHaloEmojiSheet, decide, parseSheet } from '../src/review.mjs';

const spec = loadSpec();

test('Swift determinism guard passes clean seeded code and rejects wall-clock / unseeded RNG', () => {
  assert.deepEqual(checkDeterministicSwift('import Foundation\nlet rng = SplitMix64(seed: 42)\n// Date() in comment is ignored'), []);
  assert.ok(checkDeterministicSwift('let now = Date()').length > 0);
  assert.ok(checkDeterministicSwift('let t = CACurrentMediaTime()').length > 0);
  assert.ok(checkDeterministicSwift('let x = Double.random(in: 0...1)').length > 0);
  assert.ok(checkDeterministicSwift('let id = UUID()').length > 0);
  assert.ok(checkDeterministicSwift('let s = URLSession.shared').length > 0);
});

test('Swift portability guard handles CRLF line endings cleanly', () => {
  const crlf = 'import Foundation\r\n#if canImport(CoreGraphics)\r\nimport CoreGraphics\r\n#endif\r\n';
  assert.deepEqual(checkPortableSource('HaloFXCore', crlf), []);
  assert.ok(checkPortableSource('HaloFXCore', 'import Foundation\r\nimport Metal\r\n').length > 0);
});

test('Swift target boundary guard enforces engine isolation and bans AR/RealityKit', () => {
  assert.deepEqual(checkSwiftTargetBoundaries('HaloFXVisual', 'import Foundation\nimport Metal\nimport HaloFXCore\n'), []);
  assert.ok(checkSwiftTargetBoundaries('HaloFXVisual', 'import HaloFXAudio\n').length > 0);
  assert.ok(checkSwiftTargetBoundaries('HaloFXAudio', 'import HaloFXHaptics\n').length > 0);
  assert.ok(checkSwiftTargetBoundaries('HaloFXRuntime', 'import HaloFXUI\n').length > 0);
  assert.ok(checkSwiftTargetBoundaries('HaloFXVisual', 'import RealityKit\n').length > 0);
  assert.ok(checkSwiftTargetBoundaries('HaloFXUI', 'import ARKit\n').length > 0);
});

test('Web core guard forbids wall-clock, Math.random, and network APIs', () => {
  assert.deepEqual(checkWebCoreSource("import { x } from './a.ts';\nexport const y = x + 1;\n"), []);
  assert.ok(checkWebCoreSource('export const t = Date.now();\n').length > 0);
  assert.ok(checkWebCoreSource('export const r = Math.random();\n').length > 0);
  assert.ok(checkWebCoreSource('export const u = crypto.randomUUID();\n').length > 0);
  assert.ok(checkWebCoreSource('export const f = fetch("/x");\n').length > 0);
});

test('MCP server isolation guard forbids network imports and fetch', () => {
  assert.deepEqual(checkMcpServerSource("import { readFileSync } from 'node:fs';\n"), []);
  assert.ok(checkMcpServerSource("import http from 'node:http';\n").length > 0);
  assert.ok(checkMcpServerSource("const r = await fetch('https://example.com');\n").length > 0);
});

test('Registry <-> Swift sync passes on current repository and catches missing web.json / FX entries', () => {
  assert.deepEqual(checkRegistrySwiftSync(ROOT, spec.registry), []);
  // Negative regression case (from ablation recurring failure): new FX in registry without web.json or Swift enum fails.
  const fakeReg = {
    ...spec.registry,
    capabilities: [
      ...spec.registry.capabilities,
      { id: 'fx.weather.hypothetical', kind: 'fx', summary: 'test', platforms: { ios: 'recipe', web: 'planned' }, evidence: ['does/not/exist.ts'] },
    ],
  };
  const problems = checkRegistrySwiftSync(ROOT, fakeReg);
  assert.ok(problems.some((p) => p.includes('FXKind')), `expected FXKind mismatch, got ${problems}`);
  assert.ok(problems.some((p) => p.includes('platforms/web.json')), `expected web.json mismatch, got ${problems}`);
  assert.ok(problems.some((p) => p.includes('missing evidence path')), `expected missing evidence path error, got ${problems}`);
});

test('S12 catches event-chained v5 actions exceeding 5.0s cap', () => {
  const recipe = {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'example.too_long_chain',
    meta: { name: 'Too Long Chain', category: 'fun', revision: 1 },
    requires: {
      registry: 14,
      capabilities: ['emoji.character', 'emoji.multi', 'interaction.move.approach'],
      fallback: 'none',
    },
    assets: [],
    characters: [
      { id: 'a', emoji: '🥊', role: 'fighter', at: [0.3, 0.5] },
      { id: 'b', emoji: '🥊', role: 'fighter', at: [0.7, 0.5] },
    ],
    actions: [
      { id: 'step1', kind: 'interaction.move.approach', actor: 'a', target: 'b', start: 0.5, duration: 3.0 },
      { id: 'step2', kind: 'interaction.move.approach', actor: 'b', target: 'a', start: { on: 'step1.end', offset: 0.5 }, duration: 2.0 },
    ],
  };
  const res = validateRecipe(recipe, spec);
  assert.equal(res.ok, false);
  assert.ok(res.problems.some((p) => p.rule === 'S12'), `expected S12, got ${JSON.stringify(res.problems)}`);
});

test('S13/S18/S2/S16 reject unknown declared caps, deprecated emblems, URLs, and emails', () => {
  const bad = {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'example.bad_meta',
    meta: { name: 'Visit https://evil.example', summary: 'Contact alice@example.com', category: 'fun', revision: 1 },
    requires: {
      registry: 14,
      capabilities: ['emoji.character', 'shape.emblem.rose', 'bogus.cap'],
      fallback: 'none',
    },
    assets: [],
    characters: [{ id: 'a', emoji: '😀', role: 'hero', at: [0.5, 0.5] }],
  };
  const res = validateRecipe(bad, spec);
  assert.equal(res.ok, false);
  const rules = new Set(res.problems.map((p) => p.rule));
  assert.ok(rules.has('S1'), 'expected S1 for bogus.cap');
  assert.ok(rules.has('S18'), 'expected S18 for shape.emblem.heart in requires');
  assert.ok(rules.has('S2'), 'expected S2 for URL in meta.name');
  assert.ok(rules.has('S16'), 'expected S16 for email in meta.summary');
});

test('review.mjs parses and decides Halo Emoji 6-criterion blind review sheets', () => {
  const blank = blankHaloEmojiSheet(['A1']);
  assert.ok(blank.includes('emoji_quality'));
  const filled = blank.replace('A1,,,,,,,', 'A1,5,4,5,4,5,5,"Two emojis fighting"');
  const parsed = parseSheet(filled);
  assert.equal(parsed.A1.emoji_quality, 5);
  assert.equal(parsed.A1.blind_recognizability, 5);
  const verdict = decide({ codes: { A1: 'emoji_fight' } }, { r1: parsed, r2: parsed });
  assert.equal(verdict[0].pass, true);
});
