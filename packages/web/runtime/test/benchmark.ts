import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  compileRecipeV5,
  evaluateCharacterPose,
  evaluateParticlePosition,
  extractPostProcessUniforms,
  synthesizeAudio,
} from '../src/index.ts';

const __dirname = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(__dirname, '../../../..');

const BENCH_RECIPES = [
  'recipes/library/bomb_explosion.v5.json',
  'recipes/library/celebration_burst.v5.json',
  'recipes/library/emoji_fight.v5.json',
  'recipes/library/lightning_strike.v5.json',
  'recipes/library/fire_and_ice_fight.v5.json',
  'recipes/library/tornado_chaos.v5.json',
];

console.log('Halo Emoji Web Runtime — Performance Benchmark\n');
console.log('Recipe                    | Compile | Sim 240f (avg/f) | Audio Synth | Particles');
console.log('--------------------------|---------|------------------|-------------|----------');

for (const rel of BENCH_RECIPES) {
  const raw = JSON.parse(readFileSync(join(repoRoot, rel), 'utf8')) as Record<string, unknown>;

  const c0 = performance.now();
  const script = compileRecipeV5(raw, { seed: 42n, width: 420, height: 560 });
  const compileMs = performance.now() - c0;

  const s0 = performance.now();
  const frames = 240;
  for (let f = 0; f < frames; f++) {
    const t = (f / frames) * script.duration;
    for (const ch of script.characters) evaluateCharacterPose(ch, t);
    for (const p of script.back) {
      const age = t - p.delay;
      if (age >= 0 && age <= p.life) evaluateParticlePosition(p, age);
    }
    for (const p of script.light) {
      const age = t - p.delay;
      if (age >= 0 && age <= p.life) evaluateParticlePosition(p, age);
    }
    for (const p of script.front) {
      const age = t - p.delay;
      if (age >= 0 && age <= p.life) evaluateParticlePosition(p, age);
    }
    extractPostProcessUniforms(script, t, 420, 560);
  }
  const simMs = performance.now() - s0;
  const avgFrameMs = simMs / frames;

  const a0 = performance.now();
  synthesizeAudio(script.audioCues, script.duration, script.space);
  const audioMs = performance.now() - a0;

  const totalParticles = script.back.length + script.light.length + script.front.length;
  console.log(
    `${script.id.padEnd(25)} | ${compileMs.toFixed(2).padStart(5)}ms | ${avgFrameMs.toFixed(3).padStart(14)}ms | ${audioMs.toFixed(1).padStart(9)}ms | ${String(totalParticles).padStart(9)}`,
  );
}
