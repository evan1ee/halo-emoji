import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import {
  MAX_WIRE_SEED, VARIATION_VERSION, VariationProfiles, applyPerformance, characterPerformance, decodeMessageEffect, encodeMessageEffect,
  keepsParticle, makeVariation, newSend, seedFromBytes, seedFromEventId, writeMessageEffect,
} from '../src/index.ts';
import type { MessageEffect } from '../src/index.ts';

// ADR-0031: the vectors iOS checks in PerSendSeedTests.conformance.
const vectors = JSON.parse(readFileSync(new URL('../../../../spec/conformance/send_seed_v1.json', import.meta.url), 'utf8'));
const hex = (s: string) => BigInt(`0x${s}`);
const close = (a: number, b: number) => Math.abs(a - b) <= 1e-12 * Math.max(1, Math.abs(b));

const plain = (m: MessageEffect | null) =>
  m && { effect: m.effect, seed: m.seed.toString(16), variation: m.variation, intensity: m.intensity, ...(m.text !== undefined ? { text: m.text } : {}) };

describe('Per-send seed conformance (shared with iOS)', () => {
  it('implements the variation version the vectors were made with', () => {
    assert.equal(vectors.variationVersion, VARIATION_VERSION);
  });

  it('derives the same fallback seed from a Matrix event id', () => {
    for (const v of vectors.eventIds) assert.equal(seedFromEventId(v.eventId).toString(16), v.seed);
  });

  it('decodes effect data exactly as iOS does', () => {
    for (const v of vectors.messages) assert.deepEqual(plain(decodeMessageEffect(v.json, v.eventId)), v.decoded, v.json);
  });

  it('encodes effect data byte for byte as iOS does', () => {
    for (const v of vectors.encoded) {
      const message: MessageEffect = { ...v.message, seed: hex(v.message.seed) };
      assert.equal(encodeMessageEffect(message), v.json);
    }
  });

  it('draws the same version 2 performance', () => {
    for (const v of vectors.performance) {
      const family = VariationProfiles[v.profile as keyof typeof VariationProfiles];
      const p = makeVariation(hex(v.seed), family).performance!;
      for (const key of ['turn', 'spinSign', 'spinScale', 'tempo', 'thin', 'rock', 'characterScale'] as const) {
        assert.ok(close(p[key], v[key]), `${v.profile} ${v.seed} ${key}`);
      }
      assert.equal(p.mirror, v.mirror);
      assert.equal(p.seed.toString(16), v.performanceSeed);
      v.characters.forEach((c: [number, number], i: number) => {
        const got = characterPerformance(p, i);
        assert.ok(close(got.rock, c[0]) && close(got.scale, c[1]), `${v.profile} ${v.seed} character ${i}`);
      });
      v.keeps.forEach((keep: boolean, i: number) => assert.equal(keepsParticle(p, 3, i), keep));
    }
  });
});

describe('Per-send performance on a plan (shared with iOS)', () => {
  it('transforms every plan exactly as iOS EffectScript.applyPerformance does', () => {
    for (const v of vectors.plans) {
      const family = VariationProfiles[v.profile as keyof typeof VariationProfiles];
      const plan = applyPerformance(structuredClone(v.input), makeVariation(hex(v.seed), family).performance);
      for (const layer of ['back', 'light', 'front'] as const) {
        assert.equal(plan[layer].length, v.output[layer].length, `${v.seed} ${layer} count`);
        plan[layer].forEach((p: Record<string, unknown>, i: number) => {
          const want = v.output[layer][i];
          assert.equal(p.kind, want.kind);
          for (const key of ['vx', 'vy', 'spin', 'swayRate', 'flip']) {
            assert.ok(close(p[key] as number, want[key]), `${v.seed} ${layer}[${i}].${key}: ${p[key]} vs ${want[key]}`);
          }
        });
      }
      plan.characters.forEach((track: { keyframes: Record<string, number>[] }, c: number) => track.keyframes.forEach((k, i) => {
        const want = v.output.characters[c].keyframes[i];
        for (const key of ['rotation', 'scaleX', 'scaleY']) assert.ok(close(k[key]!, want[key]), `${v.seed} character ${c}[${i}].${key}`);
      }));
    }
  });

  it('leaves a plan untouched without a performance (version 1)', () => {
    const v = vectors.plans[0];
    assert.deepEqual(applyPerformance(structuredClone(v.input), null), v.input);
  });
});

describe('Per-send seed behaviour', () => {
  it('gives each send its own 32-bit seed from the app\'s entropy', () => {
    const a = newSend('heart_explosion', Uint8Array.from([1, 2, 3, 4]));
    const b = newSend('heart_explosion', Uint8Array.from([1, 2, 3, 5]));
    assert.notEqual(a.seed, b.seed);
    assert.equal(a.seed, 0x01020304n);
    assert.equal(a.variation, VARIATION_VERSION);
    assert.equal(newSend('x', Uint8Array.from([255, 255, 255, 255])).seed, BigInt(MAX_WIRE_SEED));
    assert.throws(() => seedFromBytes(new Uint8Array(3)));
  });

  it('round-trips through the wire and keeps the app\'s own keys', () => {
    const m = newSend('warm_hug', Uint8Array.from([255, 255, 255, 241]), { intensity: 3, text: 'hi' });
    assert.deepEqual(decodeMessageEffect(encodeMessageEffect(m)), m);
    const content = writeMessageEffect({ ...m, text: undefined, intensity: 2 }, { recipe: '{}', text: 'old', intensity: 3 });
    assert.equal(content.recipe, '{}');
    assert.equal('text' in content, false);
    assert.equal('intensity' in content, false, 'normal is left out, as Halo writes it');
    assert.throws(() => writeMessageEffect({ ...m, seed: 1n << 32n }));
  });

  it('plays legacy v1 roots as version 1 and refuses data with no seed and no event id', () => {
    assert.equal(decodeMessageEffect('{"effect":"x","seed":12345}')!.variation, 1);
    assert.equal(decodeMessageEffect('{"effect":"x"}'), null);
    assert.equal(decodeMessageEffect('[1]'), null);
    assert.equal(decodeMessageEffect('{nope'), null);
  });
});
