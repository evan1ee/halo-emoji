import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import {
  compileRecipeV5,
  evaluateCharacterPose,
  evaluateEase,
  evaluateParticlePosition,
  EXPRESSION_PRESETS,
  extractPostProcessUniforms,
  synthesizeAudio,
  validateRecipeV5,
  validateRecipeV5Text,
  WEB_SUPPORTED_CAPABILITIES,
} from '../src/index.ts';

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, '../../../..');

function readRecipe(relPath: string): Record<string, unknown> {
  return JSON.parse(readFileSync(join(repoRoot, relPath), 'utf8')) as Record<string, unknown>;
}

describe('Schema 5 parsing, validation, and capability gate', () => {
  it('validates and compiles all 34 official catalogue recipes', () => {
    const dir = join(repoRoot, 'recipes/library');
    const files = readdirSync(dir).filter((f) => f.endsWith('.v5.json')).sort();
    assert.equal(files.length, 34);
    for (const file of files) {
      const raw = JSON.parse(readFileSync(join(dir, file), 'utf8')) as Record<string, unknown>;
      const v = validateRecipeV5(raw);
      assert.equal(v.ok, true, `${file} failed validation: ${JSON.stringify(v.problems)}`);
      const compiled = compileRecipeV5(raw, { seed: 12345n, width: 420, height: 560 });
      assert.ok(compiled.duration > 0.5, `${file} duration should be > 0.5s`);
      assert.ok(compiled.characters.length >= 1, `${file} should have >= 1 character`);
    }
  });

  it('validates and compiles all example and draft Schema 5 recipes (67 total)', () => {
    let total = 0;
    for (const rel of ['recipes/library', 'recipes/examples', 'recipes/drafts']) {
      const dir = join(repoRoot, rel);
      for (const file of readdirSync(dir).filter((f) => f.endsWith('.v5.json'))) {
        total++;
        const raw = JSON.parse(readFileSync(join(dir, file), 'utf8')) as Record<string, unknown>;
        const v = validateRecipeV5(raw);
        assert.equal(v.ok, true, `${rel}/${file} failed: ${JSON.stringify(v.problems)}`);
        const script = compileRecipeV5(raw, { seed: 99n });
        assert.ok(script.duration > 0);
      }
    }
    assert.equal(total, 67);
  });

  it('refuses oversized, malformed, non-v5, or asset-carrying recipes', () => {
    assert.equal(validateRecipeV5Text('{bad json').ok, false);
    assert.equal(validateRecipeV5Text(' '.repeat(300 * 1024)).ok, false);

    const wrongSchema = { format: 'halo-emoji.recipe', schema: 4, id: 'x', meta: { name: 'X' } };
    assert.equal(validateRecipeV5(wrongSchema).ok, false);

    const withAssets = {
      format: 'halo-emoji.recipe',
      schema: 5,
      id: 'bad_assets',
      meta: { name: 'Bad' },
      assets: ['https://example.com/a.png'],
    };
    const res = validateRecipeV5(withAssets);
    assert.equal(res.ok, false);
    assert.ok(res.problems.some((p) => p.rule === 'P2'));
  });

  it('enforces Principle #3: refuses unsupported required capabilities with explicit diagnostics and fallback', () => {
    const recipe = readRecipe('recipes/library/bomb_explosion.v5.json');
    const cloned = JSON.parse(JSON.stringify(recipe)) as Record<string, unknown>;
    (cloned.requires as Record<string, unknown>).capabilities = [
      ...((cloned.requires as Record<string, unknown>).capabilities as string[]),
      'pass.future_raytrace_v99',
    ];
    (cloned.requires as Record<string, unknown>).fallback = 'sparkle_simple';

    const v = validateRecipeV5(cloned);
    assert.equal(v.ok, false);
    assert.deepEqual(v.capabilities.unsupportedRequired, ['pass.future_raytrace_v99']);
    assert.equal(v.capabilities.fallback, 'sparkle_simple');
    assert.throws(() => compileRecipeV5(cloned), /pass\.future_raytrace_v99/);
  });

  it('never silently ignores unsupported shape, material, motion, or shader pass values', () => {
    const base = {
      format: 'halo-emoji.recipe',
      schema: 5,
      id: 'unsupported_val',
      meta: { name: 'Unsupported Values' },
      characters: [{ id: 'a', emoji: '😀', at: [0.5, 0.5] }],
      visual: {
        layers: [{ shape: 'unknown_poly', material: 'unobtanium', motion: { type: 'teleport' } }],
        passes: [{ kind: 'raymarch_clouds' }],
      },
    };
    const v = validateRecipeV5(base);
    assert.equal(v.ok, false);
    const valRules = v.problems.filter((p) => p.rule === 'VAL');
    assert.equal(valRules.length, 4);
  });
});

describe('Deterministic seeded playback', () => {
  it('produces bit-identical compiled scripts, poses, particles, and audio for the same recipe and seed', () => {
    const raw = readRecipe('recipes/library/bomb_explosion.v5.json');
    const a = compileRecipeV5(raw, { seed: 0xdeadbeefn, width: 420, height: 560 });
    const b = compileRecipeV5(raw, { seed: 0xdeadbeefn, width: 420, height: 560 });
    const c = compileRecipeV5(raw, { seed: 0xcafebaben, width: 420, height: 560 });

    assert.equal(a.front.length, b.front.length);
    assert.equal(a.light.length, b.light.length);
    for (let i = 0; i < a.light.length; i++) {
      assert.equal(a.light[i]!.vx, b.light[i]!.vx);
      assert.equal(a.light[i]!.vy, b.light[i]!.vy);
      assert.equal(a.light[i]!.delay, b.light[i]!.delay);
    }
    // Different seed must produce different particle velocities
    assert.notEqual(a.light[0]!.vx, c.light[0]!.vx);

    // Deterministic frame evaluation
    const poseA = evaluateCharacterPose(a.characters[0]!, 1.42);
    const poseB = evaluateCharacterPose(b.characters[0]!, 1.42);
    assert.deepEqual(poseA, poseB);
    assert.equal(poseA?.emoji, '💥');

    // Deterministic particle position
    const pA = evaluateParticlePosition(a.light[0]!, 0.12);
    const pB = evaluateParticlePosition(b.light[0]!, 0.12);
    assert.deepEqual(pA, pB);

    // Deterministic stereo PCM synthesis
    const audioA = synthesizeAudio(a.audioCues, a.duration, a.space);
    const audioB = synthesizeAudio(b.audioCues, b.duration, b.space);
    assert.equal(audioA.left.length, audioB.left.length);
    for (let i = 0; i < audioA.left.length; i += 128) {
      assert.equal(audioA.left[i], audioB.left[i]);
      assert.equal(audioA.right[i], audioB.right[i]);
    }
  });
});

describe('Animation, expressions, interactions, and GPU pass uniforms', () => {
  it('evaluates all 11 easing curves with exact endpoints', () => {
    const eases = ['linear', 'easeIn', 'easeOut', 'easeInOut', 'outBack', 'hold', 'elastic', 'bounce', 'anticipate', 'outExpo', 'inOutBack'] as const;
    for (const ease of eases) {
      assert.ok(Math.abs(evaluateEase(ease, 0)) < 1e-6, `${ease}(0)`);
      assert.ok(Math.abs(evaluateEase(ease, 1) - 1) < 1e-6, `${ease}(1)`);
    }
  });

  it('supports all 26 ExpressionLibrary presets', () => {
    assert.equal(Object.keys(EXPRESSION_PRESETS).length, 26);
    for (const id of Object.keys(EXPRESSION_PRESETS)) {
      assert.ok(WEB_SUPPORTED_CAPABILITIES.has(id), `Missing ${id} in WEB_SUPPORTED_CAPABILITIES`);
    }
  });

  it('plays multi-emoji interaction recipes (emoji_fight, fire_and_ice_fight, angry-reaction)', () => {
    const fight = compileRecipeV5(readRecipe('recipes/library/emoji_fight.v5.json'), { seed: 7n });
    assert.ok(fight.characters.length >= 2);
    const redStart = evaluateCharacterPose(fight.characters[0]!, 0.1);
    const redEnd = evaluateCharacterPose(fight.characters[0]!, 2.4);
    assert.equal(redStart?.emoji, '😡');
    assert.equal(redEnd?.emoji, '😵');

    const angry = compileRecipeV5(readRecipe('recipes/examples/angry-reaction.v5.json'), { seed: 7n });
    const pose = evaluateCharacterPose(angry.characters[0]!, 0.9);
    assert.ok(pose !== null);
    assert.equal(pose.emoji, '😡');
    assert.ok(pose.overlays.length >= 1, 'Expression should produce anchored overlay cue');
    assert.equal(pose.overlays[0]!.emoji, '💢');
  });

  it('extracts active GPU shader pass uniforms (bloom, shockwave, camera chroma)', () => {
    const bomb = compileRecipeV5(readRecipe('recipes/library/bomb_explosion.v5.json'), { seed: 42n, width: 420, height: 560 });
    const u = extractPostProcessUniforms(bomb, 1.5, 420, 560);
    assert.ok(u.bloomStrength > 0.5);
    assert.equal(u.distortKind, 2); // shockwave
    assert.ok(u.distortStrength > 0);
  });
});

describe('Procedural audio synthesis distinctiveness', () => {
  it('synthesizes distinct non-silent waveforms across sound categories without generic reuse', () => {
    const sounds = ['boom', 'corkPop', 'thunder', 'harp', 'honk', 'bell', 'discoBeat', 'fizz'];
    const signatures: number[] = [];
    for (const sound of sounds) {
      const pcm = synthesizeAudio(
        [{ time: 0.05, sound, intensity: 0.9, pitch: 1, pan: 0, variation: 42n, loopUntil: null, crossfade: 0.02, attack: 0, release: 0 }],
        1.2,
        'studio',
      );
      let energy = 0;
      let peak = 0;
      for (let i = 0; i < pcm.left.length; i++) {
        const v = Math.abs(pcm.left[i]!);
        energy += v * v;
        if (v > peak) peak = v;
      }
      const rms = Math.sqrt(energy / pcm.left.length);
      assert.ok(rms > 0.002, `${sound} should not be silent (rms=${rms})`);
      assert.ok(peak <= 0.85, `${sound} should stay soft-clipped <= 0.85 (peak=${peak})`);
      signatures.push(Math.round(rms * 10000));
    }
    assert.ok(new Set(signatures).size >= 6, 'Distinct sounds should have distinct RMS/envelope signatures');
  });
});
