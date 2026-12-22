// ADR-0015 / ADR-0006 / ADR-0007 / ADR-0029 / ADR-0030 executable boundary & determinism checks.

/** Portable Swift targets and the non-Foundation modules each may import. */
export const PORTABLE = {
  HaloFXCore: [],
  HaloFXLibrary: ['HaloFXCore'],
  HaloFXDraw: ['HaloFXCore'],
};

/** Modules a portable target may import only inside `#if os(WASI)` (ADR-0040). */
const WASI_ONLY = ['FoundationEssentials', 'WASILibc'];

/** Frameworks forbidden everywhere in Halo Emoji (no AR/RealityKit/WebKit). */
export const FORBIDDEN_FRAMEWORKS = ['ARKit', 'RealityKit', 'SceneKit', 'WebKit'];

/** Forbidden cross-module imports enforcing ADR-0007 (modality engines never import each other or UI/Runtime). */
export const FORBIDDEN_TARGET_IMPORTS = {
  HaloFXVisual: ['HaloFXAudio', 'HaloFXHaptics', 'HaloFXRuntime', 'HaloFXUI', 'HaloFXArchive'],
  HaloFXAudio: ['HaloFXVisual', 'HaloFXHaptics', 'HaloFXRuntime', 'HaloFXUI', 'HaloFXArchive'],
  HaloFXHaptics: ['HaloFXVisual', 'HaloFXAudio', 'HaloFXRuntime', 'HaloFXUI', 'HaloFXArchive'],
  HaloFXRuntime: ['HaloFXUI', 'HaloFXArchive'],
};

/** Wall-clock, unseeded randomness, and I/O calls forbidden in deterministic core/synthesis sources (AGENTS.md #3). */
const NONDETERMINISTIC_SWIFT = [
  { name: 'Date()', re: /\bDate\s*\(\s*\)/ },
  { name: 'Date.now', re: /\bDate\.now\b/ },
  { name: 'CFAbsoluteTimeGetCurrent', re: /\bCFAbsoluteTimeGetCurrent\b/ },
  { name: 'CACurrentMediaTime', re: /\bCACurrentMediaTime\b/ },
  { name: 'ContinuousClock', re: /\bContinuousClock\b/ },
  { name: 'SuspendingClock', re: /\bSuspendingClock\b/ },
  { name: 'UUID()', re: /\bUUID\s*\(\s*\)/ },
  { name: 'SystemRandomNumberGenerator', re: /\bSystemRandomNumberGenerator\b/ },
  { name: '.random(in:)', re: /\.random\s*\(\s*in:/ },
  { name: '.randomElement()', re: /\.randomElement\s*\(\s*\)/ },
  { name: '.shuffled()', re: /\.shuffled\s*\(\s*\)/ },
  { name: 'arc4random', re: /\barc4random\w*\b/ },
  { name: 'URLSession', re: /\bURLSession\b/ },
  { name: 'FileManager', re: /\bFileManager\b/ },
];

const stripSwiftComments = (text) => text
  .replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, ' '))
  .replace(/\/\/.*$/gm, '');

/** Problems in one Swift source of portable module `module` (empty when it is portable). */
export function checkPortableSource(module, text) {
  const allowed = new Set(['Foundation', ...(PORTABLE[module] ?? [])]);
  const problems = [];
  const guards = [];
  text.replace(/\r\n/g, '\n').split('\n').forEach((line, index) => {
    const directive = line.match(/^\s*#(if|elseif|else|endif)\b(.*)$/);
    if (directive) {
      if (directive[1] === 'if') guards.push(directive[2].trim());
      else if (directive[1] === 'endif') guards.pop();
      else guards[guards.length - 1] = `!${directive[1]}`;
      return;
    }
    const m = line.match(/^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([\w]+)/);
    if (!m) return;
    const name = m[1];
    if (allowed.has(name)) return;
    // ADR-0040: a WebAssembly build uses the smaller Foundation and the WASI C library.
    if (WASI_ONLY.includes(name) && guards.length && guards[guards.length - 1] === 'os(WASI)') return;
    if (name === 'CoreGraphics' && guards.length && guards[guards.length - 1] === 'canImport(CoreGraphics)') return;
    problems.push(`line ${index + 1}: imports ${name}${name === 'CoreGraphics' ? ' outside `#if canImport(CoreGraphics)`' : ''}`);
  });
  return problems;
}

/** Deterministic-composition guard for portable Swift sources (AGENTS.md #3). */
export function checkDeterministicSwift(text) {
  const problems = [];
  const cleaned = stripSwiftComments(text.replace(/\r\n/g, '\n'));
  cleaned.split('\n').forEach((line, index) => {
    for (const rule of NONDETERMINISTIC_SWIFT) {
      if (rule.re.test(line)) problems.push(`line ${index + 1}: uses non-deterministic/I/O API ${rule.name}`);
    }
  });
  return problems;
}

/** Module-boundary and forbidden-framework guard for any Swift target (ADR-0007, ADR-0030). */
export function checkSwiftTargetBoundaries(target, text) {
  const forbidden = new Set([...FORBIDDEN_FRAMEWORKS, ...(FORBIDDEN_TARGET_IMPORTS[target] ?? [])]);
  const problems = [];
  text.replace(/\r\n/g, '\n').split('\n').forEach((line, index) => {
    const m = line.match(/^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([\w]+)/);
    if (!m) return;
    if (forbidden.has(m[1])) problems.push(`line ${index + 1}: target ${target} must not import ${m[1]}`);
  });
  return problems;
}

/** Network-isolation guard for the local MCP server (ADR-0029). */
export function checkMcpServerSource(text) {
  const problems = [];
  const code = text.replace(/\r\n/g, '\n').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
  for (const m of code.matchAll(/\b(?:import|export)\b[^'"]*?from\s*['"]([^'"]+)['"]|\bimport\s*\(\s*['"]([^'"]+)['"]/g)) {
    const spec = m[1] ?? m[2];
    if (/^(?:node:)?(?:http|https|http2|net|tls|dgram|dns)$/.test(spec)) {
      problems.push(`imports network module '${spec}' (MCP server must be offline-only)`);
    }
  }
  if (/(?<![.\w$])(?:fetch|WebSocket|XMLHttpRequest)\s*\(/.test(code)) {
    problems.push('calls network API (MCP server must be offline-only)');
  }
  return problems;
}
