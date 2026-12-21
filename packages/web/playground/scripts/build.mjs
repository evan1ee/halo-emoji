#!/usr/bin/env node
import { build } from 'esbuild';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const pkgRoot = resolve(__dirname, '..');
const repoRoot = resolve(pkgRoot, '../../..');
const distDir = join(pkgRoot, 'dist');

mkdirSync(distDir, { recursive: true });

// 1. Generate recipe manifest from spec/catalogue/v1.json + examples + drafts
const catalogue = JSON.parse(readFileSync(join(repoRoot, 'spec/catalogue/v1.json'), 'utf8'));
const entries = [];

for (const e of catalogue.effects) {
  entries.push({
    id: e.id,
    name: e.name,
    emoji: e.emoji,
    category: e.category,
    group: 'library',
    meaning: e.meaning,
    path: `/${e.recipePath}`,
  });
}

const addDir = (relDir, group) => {
  const full = join(repoRoot, relDir);
  if (!existsSync(full)) return;
  for (const f of readdirSync(full).filter((x) => x.endsWith('.v5.json')).sort()) {
    const raw = JSON.parse(readFileSync(join(full, f), 'utf8'));
    entries.push({
      id: raw.id,
      name: raw.meta?.name ?? raw.id,
      emoji: raw.characters?.[0]?.emoji ?? '✨',
      category: raw.meta?.category ?? group,
      group,
      meaning: raw.meta?.summary ?? '',
      path: `/${relDir}/${f}`,
    });
  }
};

addDir('recipes/examples', 'examples');
addDir('recipes/drafts', 'drafts');

writeFileSync(
  join(distDir, 'manifest.json'),
  JSON.stringify({ categories: catalogue.categories, recipes: entries }, null, 2),
);

// 2. Bundle browser TypeScript with esbuild
await build({
  entryPoints: [join(pkgRoot, 'src/main.ts')],
  bundle: true,
  format: 'esm',
  target: ['es2022'],
  sourcemap: true,
  outfile: join(distDir, 'app.js'),
  alias: {
    '@halo-fx/core': join(repoRoot, 'packages/web/core/src/index.ts'),
    '@halo-fx/web': join(repoRoot, 'packages/web/runtime/src/index.ts'),
  },
});

console.log(`Built @halo-fx/playground (${entries.length} recipes indexed -> dist/app.js)`);
