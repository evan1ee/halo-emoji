#!/usr/bin/env node
// Records docs/quality/evidence/halo_emoji_v1_frame_metrics.json: every recipe in recipes/library rendered by HaloFXRender
// with the backend the player uses, Dark and Light. Run it after any visual change to a recipe or a renderer:
//   swift build -c release --product HaloFXRender && node tools/spec-check/bin/record-frame-metrics.mjs [path/to/HaloFXRender]
import { execFile } from 'node:child_process';
import { mkdtempSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { promisify } from 'node:util';
import { ROOT, contentHash, readJSON } from '../src/load.mjs';

const run = promisify(execFile);
const cli = process.argv[2] ?? join((await run('swift', ['build', '-c', 'release', '--show-bin-path'], { cwd: ROOT })).stdout.trim(), 'HaloFXRender');
const scratch = mkdtempSync(join(tmpdir(), 'halo-frame-metrics-'));
const ids = readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).map((f) => f.slice(0, -8)).sort();

const effects = {};
const recipes = {};
for (const id of ids) {
  const source = `recipes/library/${id}.v5.json`;
  recipes[id] = contentHash(readJSON(source));
  effects[id] = {};
  for (const theme of ['dark', 'light']) {
    const { stdout } = await run(cli, ['render', join(ROOT, source), '--out', join(scratch, `${id}-${theme}`), '--theme', theme, '--step', '0.1', '--keyframes', '1'],
      { maxBuffer: 1 << 26 });
    const { renderer, budget, metrics } = JSON.parse(stdout);
    effects[id][theme] = {
      renderer, duration: metrics.duration, budget,
      frames: metrics.frames.map(({ t, lit, energy, emojiHeightPx, emojiClipped, burned }) => ({ t, lit, energy, emojiHeightPx, emojiClipped, burned })),
      // Image quality looks at the emoji alone, which no page changes.
      ...(theme === 'dark' ? { image: metrics.image } : {}),
    };
  }
}
rmSync(scratch, { recursive: true, force: true });

const out = join(ROOT, 'docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
writeFileSync(out, `${JSON.stringify({
  format: 'halo-emoji.frame-metrics',
  version: 1,
  $comment: 'Written by tools/spec-check/bin/record-frame-metrics.mjs: recipes/library (EffectLibrary.haloEmoji path) through HaloFXRender with the backend the player uses (`renderer`), seed 42, 390x844 pt read at 98x211, every 0.1 s, Dark and Light. Q4b emoji height and clipping come from character poses seen through the camera. `burned` (dark only) and `image` are measured by EffectImageQuality.swift and judged, as advice, by tools/spec-check/src/image-quality.mjs. `recipes` holds the content hash of what was rendered; npm run check refuses a stale one. Gates: tools/spec-check/src/visual-gates.mjs (HALO_EMOJI_GATES).',
  recipes,
  effects,
})}\n`);
console.log(`${out}: ${ids.length} recipes`);
