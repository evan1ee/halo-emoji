// ADR-0015 for the Web: @halo-fx/core runs in browsers, workers and the AI Authoring Service, so its sources use no DOM,
// Web Audio, WebGPU or Node-only APIs and import only their own relative modules.

const FORBIDDEN = [
  'window', 'document', 'navigator', 'localStorage', 'sessionStorage', 'requestAnimationFrame', 'HTMLElement',
  'HTMLCanvasElement', 'CanvasRenderingContext2D', 'OffscreenCanvas', 'AudioContext', 'OfflineAudioContext', 'GPUDevice',
  'process', 'Buffer', 'require', '__dirname', '__filename',
  'Date', 'performance', 'fetch', 'WebSocket', 'XMLHttpRequest',
];

const FORBIDDEN_PATTERNS = [
  { name: 'Math.random', re: /\bMath\.random\b/ },
  { name: 'crypto.randomUUID', re: /\bcrypto\.randomUUID\b/ },
  { name: 'crypto.getRandomValues', re: /\bcrypto\.getRandomValues\b/ },
];

const stripComments = (text) => text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
const stripStrings = (text) => text.replace(/'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`/g, "''");

/** Problems in one @halo-fx/core source file; empty when it is portable. */
export function checkWebCoreSource(text) {
  const problems = [];
  const code = stripComments(text);
  for (const match of code.matchAll(/\b(?:import|export)\b[^'"]*?from\s*['"]([^'"]+)['"]|\bimport\s*\(\s*['"]([^'"]+)['"]/g)) {
    const spec = match[1] ?? match[2];
    if (!spec.startsWith('./') && !spec.startsWith('../')) problems.push(`imports '${spec}' (only relative modules)`);
    else if (!spec.endsWith('.ts')) problems.push(`imports '${spec}' without the .ts extension`);
  }
  const bare = stripStrings(code);
  for (const name of FORBIDDEN) {
    // Not as a property (`o.process`) or an object key (`{ process: 1 }`).
    if (new RegExp(`(?<![.\\w$])${name}\\b(?!\\s*:)`).test(bare)) problems.push(`uses ${name}`);
  }
  for (const rule of FORBIDDEN_PATTERNS) {
    if (rule.re.test(bare)) problems.push(`uses ${rule.name}`);
  }
  return problems;
}
