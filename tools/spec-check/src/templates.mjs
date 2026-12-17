// Compile-time expansion of a schema 5 recipe's `templates` and `instances`, so the semantic rules see the show that will
// actually play. It mirrors `EffectRecipeV5.expandTemplates` (packages/ios/Sources/HaloFXCore/EffectRecipeV5+Templates.swift):
// change them together. Pure: no I/O, and the input is never modified.

/** What the schema allows in each list. Templates add to the recipe's own lists, so the total is checked after expansion. */
export const EXPANDED_LIMITS = {
  fx: 32, 'visual.layers': 48, 'visual.lights': 8, 'visual.washes.vignettes': 16, 'visual.washes.flashes': 16,
  'visual.washes.shakes': 8, 'audio.tracks': 8, 'haptics.tracks': 4, 'audio.events': 64, 'haptics.events': 64,
};

const isEvent = (ref) => !!ref && typeof ref === 'object' && 'on' in ref;

/** Every time written inside a template item, including curve keys. */
function timesIn(value) {
  if (Array.isArray(value)) return value.flatMap(timesIn);
  if (!value || typeof value !== 'object') return [];
  return Object.entries(value).flatMap(([key, v]) => {
    if (key === 'curve') return v.map((row) => row[0]);
    return ['start', 'end', 't', 'until'].includes(key) ? [v] : timesIn(v);
  });
}

/**
 * @returns {{ recipe: object, origin: Map<object, string>, problems: {rule: string, path: string, message: string}[] }}
 * `origin` gives the template path each expanded item came from, for diagnostics the author can act on.
 */
export function expandTemplates(source) {
  const problems = [];
  const origin = new Map();
  const instances = source.instances ?? [];
  const templates = source.templates ?? {};
  if (!instances.length) return { recipe: source, origin, problems };
  const recipe = structuredClone(source);

  const acts = new Map((source.timeline?.acts ?? []).map((a) => [a.id, a]));
  const beats = new Map((source.timeline?.beats ?? []).map((b) => [b.id, b.t]));
  // Beats and acts become seconds; a sum keeps its one event. Names that do not exist pass through for S3 to report.
  const term = (ref) => {
    if (ref === undefined) return { s: 0 };
    if (typeof ref === 'number') return { s: ref };
    if ('on' in ref) return { on: ref.on, s: ref.offset ?? 0 };
    if ('at' in ref) {
      const t = beats.get(ref.at) ?? acts.get(ref.at)?.start;
      return t === undefined ? undefined : { s: t + (ref.offset ?? 0) };
    }
    const a = acts.get(ref.act);
    return a && { s: a.start + (Math.max(a.start, a.end) - a.start) * (ref.u ?? 0) };
  };
  const sum = (item, start) => {
    const a = term(item);
    const b = term(start);
    if (!a) return item;
    if (!b || (a.on && b.on)) return start;
    const on = a.on ?? b.on;
    return on ? { on, offset: a.s + b.s } : Math.max(0, a.s + b.s);
  };

  const lists = { fx: [], layers: [], lights: [], vignettes: [], flashes: [], shakes: [], audio: [], haptics: [] };
  instances.forEach((instance, i) => {
    const template = Object.hasOwn(templates, instance.template) ? templates[instance.template] : undefined;
    if (!template) {
      problems.push({ rule: 'S21', path: `/instances/${i}/template`, message: `unknown template \`${instance.template}\`` });
      return;
    }
    if (isEvent(instance.start) && timesIn(template).some(isEvent)) {
      problems.push({ rule: 'S21', path: `/instances/${i}/start`, message: `starts on an event, but \`${instance.template}\` also times an item by an event` });
    }
    const { start, at, scale = 1, intensity = 1, colors } = instance;
    const scaled = (v) => (Array.isArray(v) ? v.map((x) => x * scale) : v * scale);
    const each = (items, place, list, apply) => (items ?? []).forEach((raw, k) => {
      const item = structuredClone(raw);
      apply(item);
      origin.set(item, `/templates/${instance.template}/${place}/${k}`);
      lists[list].push(item);
    });
    each(template.fx, 'fx', 'fx', (fx) => {
      fx.start = sum(fx.start, start);
      if (at) fx.at = at;
      if (scale !== 1) fx.scale = (fx.scale ?? 1) * scale;
      if (intensity !== 1) fx.intensity = Math.min(1, (fx.intensity ?? 1) * intensity);
      if (colors?.length) fx.colors = colors;
    });
    each(template.layers, 'layers', 'layers', (layer) => {
      if (at && layer.emitter.type === 'point') layer.emitter.at = at;
      layer.timing.start = sum(layer.timing.start, start);
      if (scale !== 1) layer.size = scaled(layer.size);
      if (colors?.length) layer.colors = colors;
    });
    each(template.lights, 'lights', 'lights', (light) => {
      light.start = sum(light.start, start);
      if (light.end !== undefined) light.end = sum(light.end, start);
      for (const key of ['intensity', 'radius']) {
        if (light[key]?.curve) light[key].curve = light[key].curve.map(([t, ...rest]) => [sum(t, start), ...rest]);
      }
      if (at) light.at = at;
      if (colors?.length) light.color = colors[0];
    });
    for (const key of ['vignettes', 'flashes', 'shakes']) {
      each(template.washes?.[key], `washes/${key}`, key, (wash) => { wash.t = sum(wash.t, start); });
    }
    each(template.audio, 'audio', 'audio', (ev) => {
      ev.t = sum(ev.t, start);
      if (ev.loop) ev.loop.until = sum(ev.loop.until, start);
    });
    each(template.haptics, 'haptics', 'haptics', (ev) => { ev.t = sum(ev.t, start); });
  });

  const add = (holder, key, items) => { if (items.length) holder[key] = [...(holder[key] ?? []), ...items]; };
  const visual = recipe.visual ?? {};
  const washes = visual.washes ?? {};
  add(recipe, 'fx', lists.fx);
  add(visual, 'layers', lists.layers);
  add(visual, 'lights', lists.lights);
  for (const key of ['vignettes', 'flashes', 'shakes']) add(washes, key, lists[key]);
  if (Object.keys(washes).length) visual.washes = washes;
  if (Object.keys(visual).length) recipe.visual = visual;
  for (const key of ['audio', 'haptics']) {
    if (lists[key].length) (recipe[key] ??= {}).tracks = [...(recipe[key].tracks ?? []), { events: lists[key] }];
  }

  const tooMany = (what, count) => {
    const limit = EXPANDED_LIMITS[what];
    if (count > limit) problems.push({ rule: 'S21', path: '/instances', message: `expand \`${what}\` to ${count} entries, above the limit of ${limit}` });
  };
  tooMany('fx', (recipe.fx ?? []).length);
  for (const key of ['layers', 'lights']) tooMany(`visual.${key}`, (visual[key] ?? []).length);
  for (const key of ['vignettes', 'flashes', 'shakes']) tooMany(`visual.washes.${key}`, (washes[key] ?? []).length);
  for (const key of ['audio', 'haptics']) {
    tooMany(`${key}.tracks`, (recipe[key]?.tracks ?? []).length);
    tooMany(`${key}.events`, lists[key].length);
  }
  return { recipe, origin, problems };
}
