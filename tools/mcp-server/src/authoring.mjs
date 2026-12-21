// Recipe validation, JSON Patch authoring, requires sync, content hashing, and structural diffing.
import { checkShareable, contentHash, readJSON, signedManifest, validateRecipe } from "../../spec-check/src/load.mjs";
import { compareFingerprints, fingerprintRecipe } from "../../spec-check/src/fingerprint.mjs";
import { compareEvaluations } from "../../spec-check/src/creative-quality.mjs";
import { silentDrops } from "../../spec-check/src/silent-drops.mjs";
import { ToolInputError, getSpec } from "./definitions.mjs";
import { evaluations } from "./render-host.mjs";

let cachedEvidence;
const evidenceFile = () => (cachedEvidence ??= readJSON("spec/conformance/expressive/evidence.json"));
let cachedTaxonomy;
const taxonomyFile = () => (cachedTaxonomy ??= readJSON("spec/capabilities/taxonomy.json"));

export function lostValues(recipe) {
  if (recipe?.schema !== 5) return [];
  const losses = new Map();
  for (const { path, message } of silentDrops(recipe, evidenceFile(), taxonomyFile())) losses.set(message, [...(losses.get(message) ?? []), path]);
  return [...losses].map(([message, paths]) => ({ message, paths }));
}

export function validateRecipeTool({ recipe, share = false }) {
  const spec = getSpec();
  const res = validateRecipe(recipe, spec);
  const problems = [...(res.problems ?? [])];
  if (res.ok && share) problems.push(...checkShareable(recipe));
  const warnings = [];
  if (recipe?.schema === 5 || recipe?.format === 'halo-emoji.recipe') {
    const text = recipe?.visual?.text;
    if (!text) {
      warnings.push('Missing `visual.text`: add topic-matched message support (`position`/`anchorY`, `delay`, `shape`, `spawn`, `hold`, `disperse`, `colors`, `additive`, `minBackdrop`) and declare `text.formation` in `requires.capabilities`.');
    } else if (text.position === undefined && text.anchorY === undefined) {
      warnings.push('Specify `visual.text.position` ("top" | "center" | "bottom") or `anchorY` (0.18–0.82) so optional messages appear in clean negative space without colliding with hero characters or peak FX.');
    }
  }
  // What the recipe asks for and the runtime is known not to play (ADR-0033), one line per kind of loss.
  for (const { message, paths } of lostValues(recipe)) {
    warnings.push(`Will not play as written: ${message} (${paths.slice(0, 3).join(', ')}${paths.length > 3 ? ` and ${paths.length - 3} more` : ''}).`);
  }
  return {
    ok: problems.length === 0,
    problems,
    warnings,
    capabilities: res.capabilities ?? [],
    playable: res.playable ?? { ios: false, web: false },
    estimatedEnd: res.estimatedEnd ?? 0,
  };
}

/** RFC 6901 pointer → tokens. */
function pointer(path) {
  if (path === '') return [];
  if (!path.startsWith('/')) throw new ToolInputError(`JSON Pointer must start with "/": \`${path}\``);
  return path.slice(1).split('/').map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~'));
}

function locate(doc, tokens, path) {
  let parent = null; let key = null; let node = doc;
  for (const t of tokens) {
    parent = node; key = t;
    if (Array.isArray(node)) {
      if (t === '-') { node = undefined; continue; }
      if (!/^\d+$/.test(t)) throw new ToolInputError(`\`${path}\`: \`${t}\` is not an array index`);
      node = node[Number(t)];
    } else if (node && typeof node === 'object') {
      node = Object.prototype.hasOwnProperty.call(node, t) ? node[t] : undefined;
    } else {
      throw new ToolInputError(`\`${path}\`: cannot descend into a ${node === null ? 'null' : typeof node} at \`${t}\``);
    }
  }
  return { parent, key, node };
}

/** Apply RFC 6902 operations to a deep copy. */
export function applyJsonPatch(document, operations) {
  let doc = structuredClone(document);
  const changed = [];
  operations.forEach((op, i) => {
    const where = `operations[${i}] (${op.op} ${op.path})`;
    const tokens = pointer(op.path);
    const get = (p) => locate(doc, pointer(p), p).node;
    const put = (toks, value, { replace = false } = {}) => {
      if (!toks.length) { doc = value; return; }
      const parentPath = toks.slice(0, -1);
      const { node: parent } = locate(doc, parentPath, op.path);
      const key = toks[toks.length - 1];
      if (Array.isArray(parent)) {
        if (key === '-') { if (replace) throw new ToolInputError(`${where}: cannot replace \`-\``); parent.push(value); return; }
        const idx = Number(key);
        if (!Number.isInteger(idx) || idx < 0 || idx > parent.length - (replace ? 1 : 0)) throw new ToolInputError(`${where}: index ${key} out of range (length ${parent.length})`);
        if (replace) parent[idx] = value; else parent.splice(idx, 0, value);
      } else if (parent && typeof parent === 'object') {
        if (replace && !Object.prototype.hasOwnProperty.call(parent, key)) throw new ToolInputError(`${where}: nothing to replace at \`${op.path}\``);
        parent[key] = value;
      } else {
        throw new ToolInputError(`${where}: parent of \`${op.path}\` does not exist; add it first`);
      }
    };
    const del = (toks, p) => {
      const { parent, key, node } = locate(doc, toks, p);
      if (node === undefined) throw new ToolInputError(`${where}: nothing to remove at \`${p}\``);
      if (Array.isArray(parent)) parent.splice(Number(key), 1); else delete parent[key];
      return node;
    };
    switch (op.op) {
      case 'add': put(tokens, structuredClone(op.value)); break;
      case 'replace': put(tokens, structuredClone(op.value), { replace: true }); break;
      case 'remove': del(tokens, op.path); break;
      case 'move': { if (op.from === undefined) throw new ToolInputError(`${where}: move needs \`from\``); const v = del(pointer(op.from), op.from); put(tokens, v); break; }
      case 'copy': { if (op.from === undefined) throw new ToolInputError(`${where}: copy needs \`from\``); const v = get(op.from); if (v === undefined) throw new ToolInputError(`${where}: nothing at \`${op.from}\``); put(tokens, structuredClone(v)); break; }
      case 'test': if (JSON.stringify(get(op.path)) !== JSON.stringify(op.value)) throw new ToolInputError(`${where}: test failed`); break;
      default: throw new ToolInputError(`${where}: unknown op`);
    }
    if (op.op !== 'test') changed.push(op.path);
  });
  return { document: doc, changed };
}

export function recipeSkeleton() {
  const { registry } = getSpec();
  return {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'ai.draft',
    meta: { name: 'Draft', origin: 'ai', revision: 1 },
    requires: { registry: registry.registry, capabilities: [], audio: 'preferred', haptics: 'preferred', fallback: 'none' },
    characters: [],
  };
}

/** Recompute requires.capabilities from what the recipe uses (S13) and pin requires.registry to the current registry. */
export function syncRequires(recipe) {
  const { registry } = getSpec();
  const out = structuredClone(recipe);
  out.requires = { audio: 'preferred', haptics: 'preferred', fallback: 'none', ...(out.requires ?? {}), registry: registry.registry, capabilities: [] };
  const res = validateRecipe(out, getSpec());
  if (!res.capabilities) return { recipe: recipe, synced: false };
  out.requires.capabilities = res.capabilities;
  return { recipe: out, synced: true };
}

export function patchRecipeTool({ recipe, operations, syncRequires: sync = true }) {
  const base = recipe ?? recipeSkeleton();
  const before = new Set(base.requires?.capabilities ?? []);
  let { document, changed } = applyJsonPatch(base, operations);
  let synced = false;
  if (sync && document && typeof document === 'object') ({ recipe: document, synced } = syncRequires(document));
  const after = new Set(document.requires?.capabilities ?? []);
  const validation = validateRecipeTool({ recipe: document });
  return {
    ok: validation.ok,
    recipe: document,
    contentHash: validation.ok ? contentHash(document) : null,
    changedPaths: changed,
    requires: synced ? { added: [...after].filter((c) => !before.has(c)), removed: [...before].filter((c) => !after.has(c)) } : null,
    validation,
  };
}

export function hashRecipeTool({ recipe }) {
  return { contentHash: contentHash(recipe), signedManifest: signedManifest(recipe) };
}

// ---------------------------------------------------------------------------------------------------------------
// Execution and evaluation

export function diffPaths(a, b, path = '', out = { added: [], removed: [], changed: [] }) {
  const isObj = (v) => v && typeof v === 'object';
  if (isObj(a) && isObj(b) && Array.isArray(a) === Array.isArray(b)) {
    const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
    for (const k of keys) {
      const p = `${path}/${String(k).replace(/~/g, '~0').replace(/\//g, '~1')}`;
      if (!(k in a)) out.added.push(p);
      else if (!(k in b)) out.removed.push(p);
      else diffPaths(a[k], b[k], p, out);
    }
  } else if (JSON.stringify(a) !== JSON.stringify(b)) {
    out.changed.push(path || '/');
  }
  return out;
}

export function compareRecipesTool({ before, after, maxPaths = 80 }) {
  const diff = diffPaths(before, after);
  const cap = (list) => (list.length > maxPaths ? [...list.slice(0, maxPaths), `… ${list.length - maxPaths} more`] : list);
  const hb = validateRecipeTool({ recipe: before }).ok ? contentHash(before) : null;
  const ha = validateRecipeTool({ recipe: after }).ok ? contentHash(after) : null;
  const ea = hb ? evaluations.get(hb) : null; const eb = ha ? evaluations.get(ha) : null;
  const similarity = compareFingerprints(fingerprintRecipe(before), fingerprintRecipe(after));
  return {
    contentHash: { before: hb, after: ha },
    counts: { added: diff.added.length, removed: diff.removed.length, changed: diff.changed.length },
    added: cap(diff.added),
    removed: cap(diff.removed),
    changed: cap(diff.changed),
    similarity,
    evaluation: ea && eb ? compareEvaluations(ea, eb) : { note: 'evaluate both versions with evaluate_recipe in this session to get score deltas' },
  };
}

