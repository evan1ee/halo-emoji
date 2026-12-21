// Combinations of capabilities that are valid but that no recipe has tried (ADR-0033). Each side is a capability's own
// example from the executed probes; the two are put into one recipe and the repository's validator decides, so nothing is
// suggested that would be refused.
import { isDeepStrictEqual } from 'node:util';
import { probeRecipe } from './probes.mjs';

const LAYER = '/visual/layers/0/';
const isObject = (v) => v && typeof v === 'object' && !Array.isArray(v);

/** `b` added to `a`: lists are joined (entries with the same id become one), and where both say something, `a` stays. */
export function mergeRecipes(a, b) {
  if (Array.isArray(a) && Array.isArray(b)) {
    const out = structuredClone(a);
    for (const item of b) {
      const same = out.findIndex((x) => isDeepStrictEqual(x, item) || (isObject(x) && x.id !== undefined && x.id === item?.id));
      if (same < 0) out.push(structuredClone(item)); else out[same] = mergeRecipes(out[same], item);
    }
    return out;
  }
  if (!isObject(a) || !isObject(b)) return structuredClone(a);
  const out = structuredClone(a);
  for (const [key, value] of Object.entries(b)) out[key] = key in out ? mergeRecipes(out[key], value) : structuredClone(value);
  return out;
}

/**
 * One valid recipe that uses both capabilities, or the reason there is none.
 * `sync(recipe)` writes `requires`; `validate(recipe)` is the repository's validator.
 */
export function combine(probes, ids, { sync, validate }) {
  const [first, second] = ids.map((id) => probes.capabilities.find((p) => p.id === id));
  const missing = ids.filter((id, i) => ![first, second][i]);
  if (missing.length) return { ok: false, reason: `no example of ${missing.join(', ')}` };
  const attempts = [];
  // Two properties of one layer belong on the same layer; everything else shares the scene.
  if (first.context === second.context && first.path !== second.path && [first, second].every((p) => p.path.startsWith(LAYER))) {
    attempts.push(['the same layer', () => {
      const host = probeRecipe(probes, first, 'b').recipe;
      return probeRecipe({ contexts: { [second.context]: host } }, second, 'b').recipe;
    }]);
  }
  attempts.push(['the same scene', () => mergeRecipes(probeRecipe(probes, first, 'b').recipe, probeRecipe(probes, second, 'b').recipe)]);
  let reason = '';
  for (const [together, build] of attempts) {
    const recipe = sync({ ...build(), id: 'probe.combination' });
    const result = validate(recipe);
    const lost = ids.filter((id) => !result.capabilities?.includes(id));
    if (result.ok && result.playable?.ios && !lost.length) return { ok: true, together, recipe };
    reason = result.ok ? `their examples cannot share a scene (${lost.join(', ') || 'not playable'})` : result.problems.slice(0, 3).map((p) => `${p.path}: ${p.message}`).join('; ');
  }
  return { ok: false, reason };
}

// What changes a scene most comes first. One suggestion per kind, so they differ from each other.
const KINDS = ['cinematic', 'interaction-action', 'fx', 'pass', 'module', 'emoji', 'motion', 'material', 'expression', 'modifier'];
const NOT_AN_IDEA = new Set(['emoji.extended-ease', 'emoji.character', 'emoji.keyframes']); // how things move at all, not what happens

/**
 * Up to `limit` verified capabilities that no recipe in `corpus` (lists of capability ids) uses together with `id`.
 * Prefers those the corpus uses least; `id` breaks ties, so different capabilities get different ideas.
 */
export function untried({ id, catalog, corpus, probes, tools, limit = 5 }) {
  const self = catalog.capabilities.find((c) => c.id === id);
  if (self?.status !== 'verified' || !probes.capabilities.some((p) => p.id === id)) return [];
  const tried = new Set(corpus.filter((list) => list.includes(id)).flat());
  const uses = new Map();
  for (const list of corpus) for (const other of list) uses.set(other, (uses.get(other) ?? 0) + 1);
  const salt = (other) => [...`${id}|${other}`].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261);
  const out = [];
  for (const kind of KINDS) {
    if (out.length >= limit) break;
    if (kind === self.category) continue;
    const candidates = catalog.capabilities.filter((c) => c.category === kind && c.status === 'verified' && !tried.has(c.id) && !NOT_AN_IDEA.has(c.id))
      .sort((a, b) => (uses.get(a.id) ?? 0) - (uses.get(b.id) ?? 0) || salt(a.id) - salt(b.id));
    for (const c of candidates) {
      const made = combine(probes, [id, c.id], tools);
      if (made.ok) { out.push({ id: c.id, description: c.description, together: made.together }); break; }
    }
  }
  return out;
}
