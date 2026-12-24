// Finds where a recipe asks for something the runtime is recorded as not playing (ADR-0033). The facts come from the
// executed evidence (`spec/conformance/expressive/evidence.json`), never from a hand-kept list.
import { LABEL_ONLY } from './probes.mjs';
import { expandTemplates } from './templates.mjs';

/** Values at a schema path such as `visual.layers[].curves`, with their JSON pointers. `*` matches every key. */
export function usesOf(recipe, path) {
  let found = [{ value: recipe, at: '' }];
  for (const part of path.split('.')) {
    const key = part.replace(/\[\]$/, '');
    found = found.flatMap(({ value, at }) => {
      if (!value || typeof value !== 'object') return [];
      if (key === '*') return Object.entries(value).map(([k, v]) => ({ value: v, at: `${at}/${k}` }));
      return value[key] === undefined ? [] : [{ value: value[key], at: `${at}/${key}` }];
    });
    if (part.endsWith('[]')) found = found.flatMap(({ value, at }) => (Array.isArray(value) ? value.map((v, i) => ({ value: v, at: `${at}/${i}` })) : []));
  }
  return found;
}

/** Fields that change nothing in the plan although the schema offers them, labels aside. */
export const inertFields = (evidence) => Object.entries(evidence.changes.fields).filter(([id, parts]) => !parts.length && !LABEL_ONLY.has(id)).map(([id]) => id).sort();

/** Touches one show plays, and how many of them may follow curves: `limit` and `curvedLimit` in `EffectHapticsEngine.swift`. */
export const TOUCH_LIMITS = { all: 28, curved: 8 };

export const STRETCHED = new Set(['spark', 'comet', 'shard', 'drop']);
const isReference = (v) => v && typeof v === 'object' && !Array.isArray(v);
const formOf = (ref) => ('at' in ref ? 'beat' : 'act' in ref ? 'act' : 'event');

/** `[{ path, message }]`: every use the recorded evidence says will not play as written. */
export function silentDrops(recipe, evidence, taxonomy) {
  const out = [];
  for (const id of inertFields(evidence)) for (const use of usesOf(recipe, id)) {
    if (use.value !== null) out.push({ path: use.at, message: `\`${id}\` changes nothing on this runtime` });
  }
  for (const [id, parts] of Object.entries(evidence.changes.times)) {
    const [, path, form] = id.match(/^(\S+)(?: \(curve time\))? \{(\w+)\}$/) ?? [];
    if (!parts.length || !path || id.includes('(curve time)')) continue;
    const what = parts[0] === 'refused' ? 'is refused by the runtime' : 'is ignored by the runtime (the time falls back to its default)';
    for (const use of usesOf(recipe, path)) if (isReference(use.value) && formOf(use.value) === form) out.push({ path: use.at, message: `a ${form} reference here ${what}; write seconds` });
  }
  const hosts = { 'stage.camera': ['zoom', 'panX', 'panY', 'roll', 'chromaticAberration', 'focus', 'aperture'], 'visual.lights[]': ['intensity', 'radius'], 'visual.passes[]': ['strength', 'radius'], 'visual.forceFields[]': ['strength'] };
  for (const [host, params] of Object.entries(hosts)) for (const param of params) for (const { value, at } of usesOf(recipe, `${host}.${param}`)) {
    for (const [i, key] of (value?.curve ?? []).entries()) {
      const [verdict] = evidence.changes.eases[`${host} (curve ease) ${key[2]}`] ?? [];
      if (verdict === 'dropped' || verdict === 'refused') out.push({ path: `${at}/curve/${i}/2`, message: `curves here do not take the ease \`${key[2]}\`: ${verdict === 'dropped' ? 'the whole curve is dropped' : 'the runtime refuses the recipe'}` });
      if (evidence.changes.times[`${host}.${param} (curve time) {event}`]?.length && key[0]?.on) out.push({ path: `${at}/curve/${i}/0`, message: 'curves here do not follow events; write seconds' });
    }
  }
  for (const [i, action] of (recipe.actions ?? []).entries()) for (const field of ['actors', 'target', 'from', 'to', 'distance']) {
    if (action[field] !== undefined && evidence.changes.casting[`${action.kind} ${field}`]?.length === 0) out.push({ path: `/actions/${i}/${field}`, message: `\`${action.kind}\` does not use \`${field}\`` });
  }
  const params = [...(recipe.fx ?? []).map((c, i) => [c.fx, c.params, `/fx/${i}`]), ...(recipe.actions ?? []).map((c, i) => [c.kind, c.params, `/actions/${i}`]),
    ...Object.entries(recipe.templates ?? {}).flatMap(([name, t]) => (t.fx ?? []).map((c, i) => [c.fx, c.params, `/templates/${name}/fx/${i}`]))];
  for (const [owner, given, at] of params) for (const key of Object.keys(given ?? {})) {
    const known = Object.keys(taxonomy.params[owner] ?? {});
    if (!known.includes(key)) out.push({ path: `${at}/params/${key}`, message: `\`${owner}\` has no parameter \`${key}\`${known.length ? ` (it has ${known.join(', ')})` : ''}` });
  }
  // Only fast, small shapes are drawn as streaks (`EffectRenderer.stretched`).
  for (const host of ['visual.layers[]', 'visual.fields[].layer', 'visual.environment[].layer', 'interaction[].layer', 'templates.*.layers[]', 'visual.layers[].subEmitters[]']) for (const { value, at } of usesOf(recipe, host)) {
    if (value.stretch > 0 && !STRETCHED.has(value.shape?.split('.')[0])) out.push({ path: `${at}/stretch`, message: `\`${value.shape}\` is not drawn stretched; only ${[...STRETCHED].join(', ')} are` });
  }
  // Force radii are design points (the stage is 390 wide); a fraction leaves a field one point across.
  for (const base of ['visual.fields[]', 'visual.forceFields[]', 'visual.environment[].then', 'visual.shapes[].then']) for (const kind of ['vortices', 'attractors']) {
    for (const use of usesOf(recipe, `${base}.${kind}[].radius`)) if (use.value < 4) out.push({ path: use.at, message: `${use.value} is in design points (the stage is 390 wide), so this ${kind === 'vortices' ? 'vortex' : 'attractor'} has almost no reach` });
  }
  const { haptics } = expandTemplates(recipe).recipe ?? recipe;
  const touches = [...(haptics?.beats ?? []), ...(haptics?.tracks ?? []).flatMap((track) => track.events ?? [])];
  const count = (list) => list.reduce((n, touch) => n + (touch.count ?? 1), 0);
  const all = count(touches.filter((touch) => !touch.curves)), curved = count(touches.filter((touch) => touch.curves));
  if (all > TOUCH_LIMITS.all) out.push({ path: '/haptics', message: `a show plays at most ${TOUCH_LIMITS.all} touches and this one asks for ${all}; the rest are not felt` });
  if (curved > TOUCH_LIMITS.curved) out.push({ path: '/haptics', message: `a show plays at most ${TOUCH_LIMITS.curved} touches with \`curves\` and this one asks for ${curved}; the rest are not felt` });
  return out;
}
