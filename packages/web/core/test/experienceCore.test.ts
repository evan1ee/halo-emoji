import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, it } from 'node:test';
import {
  SplitMix, VARIATION_VERSION, VariationProfiles, decodeVariation, derive, encodeVariation, eventEnergy, fbm, makeVariation,
  temporal, valueNoise,
} from '../src/index.ts';

// The committed vectors iOS checks in EffectVariationTests.conformance: one specification, two native cores.
const vectors = JSON.parse(readFileSync(new URL('../../../../spec/conformance/experience_core_v1.json', import.meta.url), 'utf8'));
const hex = (s: string) => BigInt(`0x${s}`);
const close = (a: number, b: number) => Math.abs(a - b) <= 1e-12 * Math.max(1, Math.abs(b));

describe('Experience Core conformance (shared with iOS)', () => {
  it('reads the version 1 vector file (version 2 adds performance: send_seed_v1.json)', () => {
    assert.equal(vectors.version, 1);
    assert.ok(VARIATION_VERSION >= vectors.version);
  });

  it('reproduces SplitMix64', () => {
    for (const v of vectors.splitmix) {
      const rng = new SplitMix(hex(v.seed));
      assert.deepEqual(v.next.map(() => rng.next().toString(16)), v.next);
    }
  });

  it('reproduces stream derivation', () => {
    for (const v of vectors.derive) assert.equal(derive(hex(v.seed), hex(v.salt)).toString(16), v.value);
  });

  it('reproduces value noise and fbm', () => {
    for (const v of vectors.noise) {
      assert.ok(close(valueNoise(v.x, v.y, v.z, hex(v.seed)), v.value));
      assert.ok(close(fbm(v.x, v.y, v.z, hex(v.seed), 4), v.fbm));
    }
  });

  it('reproduces instance variations, event energies and temporal noise', () => {
    for (const v of vectors.variation) {
      const family = VariationProfiles[v.profile as keyof typeof VariationProfiles];
      const made = makeVariation(hex(v.seed), family, 1);
      assert.equal(made.performance, null, 'version 1 has no performance');
      for (const key of ['energy', 'hue', 'warmth', 'windX', 'windY', 'flicker'] as const) {
        assert.ok(close(made[key], v[key]), `${v.profile} ${v.seed} ${key}`);
      }
      assert.equal(made.temporalSeed.toString(16), v.temporalSeed);
      [0, 0.4, 1.2, 3.33].forEach((t, i) => assert.ok(close(eventEnergy(made, t), v.eventEnergy[i])));
      [0, 0.5, 2.25].forEach((t, i) => assert.ok(close(temporal(made, t, 4), v.temporal[i])));
    }
  });
});

describe('Experience Core behaviour', () => {
  it('keeps every variation inside its profile bounds', () => {
    for (const family of Object.values(VariationProfiles)) {
      for (let s = 1n; s <= 300n; s++) {
        const v = makeVariation(s * 2654435761n, family);
        assert.ok(v.energy >= family.energy[0] - 1e-12 && v.energy <= family.energy[1] + 1e-12);
        assert.ok(Math.abs(v.hue) <= family.hue + 1e-12);
        assert.ok(Math.hypot(v.windX, v.windY) <= family.wind + 1e-9);
      }
    }
  });

  it('round-trips through JSON and refuses another version', () => {
    const v = makeVariation(0xdeadbeefn, VariationProfiles.weather);
    assert.deepEqual(decodeVariation(encodeVariation(v)), v);
    const v1 = makeVariation(0xdeadbeefn, VariationProfiles.weather, 1);
    assert.deepEqual(decodeVariation(encodeVariation(v1)), v1);
    assert.equal(decodeVariation(encodeVariation({ ...v, version: 99 })), null);
  });

  it('declares no id-based family guess (audit D6)', async () => {
    const core = await import('../src/index.ts');
    assert.equal('profileFamily' in core, false);
  });

  it('exports Halo Emoji stream salts matching iOS EffectStage.Stream', async () => {
    const { EffectStreams } = await import('../src/index.ts');
    assert.equal(EffectStreams.depth, 0xde97n);
    assert.equal(EffectStreams.character, 0xc4a2n);
    assert.equal(EffectStreams.expression, 0xe895n);
    assert.equal(EffectStreams.fx, 0xf800n);
    assert.equal(EffectStreams.interactionSim, 0x1a75n);
  });
});
