// Native macOS HaloFXRender CLI orchestration and session-scoped render/evaluation receipts.
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative, resolve } from "node:path";
import { ROOT } from "../../spec-check/src/load.mjs";
import { evaluateEffect, evaluateHaloEmojiEffect } from "../../spec-check/src/visual-gates.mjs";

// Session-scoped receipts keyed by RFC 8785 contentHash, so publish_recipe can verify that the exact recipe bytes were
// rendered (ADR-0029 §7) and evaluated (ADR-0032).
export const renderReceipts = new Map();
export const evaluations = new Map();

function newestSourceMtime() {
  let newest = 0;
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const p = join(dir, entry.name);
      if (entry.isDirectory()) walk(p);
      else if (entry.name.endsWith('.swift') || entry.name.endsWith('.metal')) newest = Math.max(newest, statSync(p).mtimeMs);
    }
  };
  const src = resolve(ROOT, 'packages/ios/Sources');
  if (existsSync(src)) walk(src);
  return newest;
}

/**
 * The HaloFXRender binary to use: HALO_RENDER_BIN, else the most recently built of the release and debug builds
 * (release renders about ten times faster). Reports whether it predates the Swift sources, because a stale host would
 * judge recipes against an engine that no longer exists.
 */
export function resolveRenderBinary({ autoBuild = true } = {}) {
  if (process.env.HALO_RENDER_BIN && existsSync(process.env.HALO_RENDER_BIN)) {
    return { ok: true, bin: process.env.HALO_RENDER_BIN, stale: false };
  }
  const builds = [resolve(ROOT, '.build/release/HaloFXRender'), resolve(ROOT, '.build/debug/HaloFXRender')]
    .filter((p) => existsSync(p))
    .map((p) => ({ p, mtime: statSync(p).mtimeMs }))
    .sort((a, b) => b.mtime - a.mtime);
  if (builds.length) {
    const sources = newestSourceMtime();
    // Prefer an up-to-date release build; otherwise the newest build, flagged when it predates the sources.
    const fresh = builds.filter((b) => b.mtime >= sources);
    const pick = fresh.find((b) => b.p.includes('/release/')) ?? fresh[0] ?? builds[0];
    return { ok: true, bin: pick.p, stale: pick.mtime < sources };
  }
  if (!autoBuild) return { ok: false, error: 'HaloFXRender binary not found. Run `swift build -c release --product HaloFXRender` on macOS.' };
  if (process.platform !== 'darwin') return { ok: false, error: 'HaloFXRender requires macOS (SwiftUI + CoreGraphics).' };
  const build = spawnSync('swift', ['build', '-c', 'release', '--product', 'HaloFXRender'], { cwd: ROOT, encoding: 'utf8', timeout: 600_000 });
  if (build.status !== 0) return { ok: false, error: `Failed to build HaloFXRender: ${(build.stderr || build.stdout || '').trim()}` };
  const built = resolve(ROOT, '.build/release/HaloFXRender');
  if (!existsSync(built)) return { ok: false, error: 'swift build succeeded but .build/release/HaloFXRender was not found.' };
  return { ok: true, bin: built, stale: false };
}

export function runHaloFXRender(args) {
  const resolved = resolveRenderBinary();
  if (!resolved.ok) return { ok: false, problems: [resolved.error] };
  const proc = spawnSync(resolved.bin, args, { cwd: ROOT, encoding: 'utf8', timeout: 180_000, maxBuffer: 32 * 1024 * 1024 });
  const stdout = (proc.stdout ?? '').trim();
  const host = { bin: relative(ROOT, resolved.bin), stale: resolved.stale };
  if (stdout) {
    try {
      const parsed = JSON.parse(stdout);
      if (resolved.stale) parsed.warnings = [...(parsed.warnings ?? []), 'HaloFXRender is older than packages/ios/Sources: rebuild it (`swift build -c release --product HaloFXRender`) before trusting these results.'];
      parsed.host = host;
      return parsed;
    } catch {
      return { ok: false, problems: [`HaloFXRender returned non-JSON output: ${stdout.slice(0, 400)}`], host };
    }
  }
  return { ok: false, problems: [`HaloFXRender exited with code ${proc.status}: ${(proc.stderr ?? '').trim() || 'no output'}`], host };
}

export function withTempRecipeFile(recipe, fn) {
  const dir = mkdtempSync(join(tmpdir(), 'halo-emoji-recipe-'));
  const file = join(dir, 'recipe.json');
  try {
    writeFileSync(file, JSON.stringify(recipe, null, 2) + '\n', 'utf8');
    return fn(file);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export const planArgs = ({ seed = 42, variation = 0, width = 390, height = 844, intensity = 'normal' }) => [
  '--seed', String(seed), '--variation', String(variation), '--width', String(width), '--height', String(height), '--intensity', String(intensity),
];

export const inspectRaw = (recipe, opts = {}) => withTempRecipeFile(recipe, (file) => runHaloFXRender(['inspect', file, ...planArgs(opts)]));

export function renderRaw(recipe, { outDir, theme = 'dark', scale = 1, keyframes = 4, times, strip = 0, ...opts }) {
  const args = ['render', '', '--out', outDir, ...planArgs(opts), '--scale', String(scale), '--theme', theme, '--keyframes', String(keyframes)];
  if (Array.isArray(times) && times.length) args.push('--times', times.map(String).join(','));
  if (strip) args.push('--strip', String(strip));
  return withTempRecipeFile(recipe, (file) => { args[1] = file; return runHaloFXRender(args); });
}

// ---------------------------------------------------------------------------------------------------------------
// Corpus

export const gatesFor = (recipe, metrics) => {
  const r = recipe.schema === 5 ? evaluateHaloEmojiEffect(metrics, recipe) : evaluateEffect(metrics);
  return { schema: recipe.schema, pass: r.failed.length === 0, ...r };
};

export function clearRenderReceiptsForTest() {
  renderReceipts.clear();
  evaluations.clear();
}
