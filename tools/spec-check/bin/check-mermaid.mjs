#!/usr/bin/env node
// Parses every ```mermaid block in the repository's Markdown with the real Mermaid parser, in headless Chromium.
// Needs Playwright with a Chromium build (preinstalled in CI images, or `npx playwright install chromium`).
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, relative } from 'node:path';
import { ROOT } from '../src/load.mjs';

const require = createRequire(import.meta.url);
let chromium;
try { ({ chromium } = require('playwright')); } catch {
  console.error('playwright is not installed; skipping is not allowed in CI. Install it with `npm i -D playwright`.');
  process.exit(2);
}

const walk = (dir) => readdirSync(dir).flatMap((n) => {
  const p = join(dir, n);
  return statSync(p).isDirectory() ? (n === 'node_modules' || n.startsWith('.') ? [] : walk(p)) : [p];
});
const blocks = [];
for (const file of walk(ROOT).filter((f) => f.endsWith('.md'))) {
  const text = readFileSync(file, 'utf8');
  for (const m of text.matchAll(/^```mermaid\n([\s\S]*?)^```/gm)) {
    blocks.push({ where: `${relative(ROOT, file)}:${text.slice(0, m.index).split('\n').length}`, code: m[1] });
  }
}

const mermaidBundle = readFileSync(require.resolve('mermaid/dist/mermaid.min.js'), 'utf8');
const browser = await chromium.launch();
const page = await browser.newPage();
await page.setContent('<!doctype html><html><body></body></html>');
await page.addScriptTag({ content: mermaidBundle });
const results = await page.evaluate(async (items) => {
  window.mermaid.initialize({ startOnLoad: false });
  const out = [];
  for (const { where, code } of items) {
    try { await window.mermaid.parse(code); out.push({ where, ok: true }); }
    catch (e) { out.push({ where, ok: false, error: String(e.message || e).split('\n').slice(0, 4).join(' | ') }); }
  }
  return out;
}, blocks);
await browser.close();

const failed = results.filter((r) => !r.ok);
for (const r of failed) console.log(`FAIL ${r.where}: ${r.error}`);
console.log(`${results.length - failed.length}/${results.length} Mermaid diagrams parse`);
process.exit(failed.length ? 1 : 0);
