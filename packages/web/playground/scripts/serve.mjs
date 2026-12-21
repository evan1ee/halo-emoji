#!/usr/bin/env node
import { createServer } from 'node:http';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const __dirname = dirname(fileURLToPath(import.meta.url));
const pkgRoot = resolve(__dirname, '..');
const repoRoot = resolve(pkgRoot, '../../..');
const port = Number(process.env.PORT || 4173);

// Build before serving
const res = spawnSync(process.execPath, [join(__dirname, 'build.mjs')], { stdio: 'inherit' });
if (res.status !== 0) process.exit(res.status ?? 1);

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
};

const server = createServer((req, res) => {
  const urlPath = decodeURIComponent((req.url || '/').split('?')[0]);
  let filePath = null;

  if (urlPath === '/' || urlPath === '/index.html') {
    filePath = join(pkgRoot, 'public/index.html');
  } else if (urlPath.startsWith('/dist/')) {
    filePath = join(pkgRoot, urlPath.slice(1));
  } else if (urlPath.startsWith('/recipes/') || urlPath.startsWith('/spec/')) {
    filePath = join(repoRoot, urlPath.slice(1));
  } else {
    filePath = join(pkgRoot, 'public', urlPath.slice(1));
  }

  // Prevent directory traversal outside repoRoot
  const resolved = resolve(filePath);
  if (!resolved.startsWith(repoRoot) || !existsSync(resolved) || statSync(resolved).isDirectory()) {
    res.writeHead(404, { 'Content-Type': 'text/plain' });
    res.end('Not found');
    return;
  }

  const ext = extname(resolved);
  res.writeHead(200, {
    'Content-Type': MIME[ext] || 'application/octet-stream',
    'Cache-Control': 'no-cache',
  });
  res.end(readFileSync(resolved));
});

server.listen(port, '127.0.0.1', () => {
  console.log(`Halo Emoji Web Playground running at http://127.0.0.1:${port}`);
});
