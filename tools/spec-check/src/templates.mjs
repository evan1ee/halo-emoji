// Compile-time expansion of a schema 5 recipe's `templates` and `instances`, so the semantic rules see the show that will
// actually play. It mirrors `EffectRecipeV5.expandTemplates` (packages/ios/Sources/HaloFXCore/EffectRecipeV5+Templates.swift):
// change them together. Pure: no I/O, and the input is never modified.

/** What the schema allows in each list. Templates add to the recipe's own lists, so the total is checked after expansion. */
export const EXPANDED_LIMITS = {
  characters: 12, expressions: 48, actions: 64, fx: 32, 'visual.layers': 48, 'visual.lights': 8, 'visual.shapes': 16, 'visual.passes': 6,
  'visual.washes.vignettes': 16, 'visual.washes.flashes': 16, 'visual.washes.shakes': 8, 'audio.tracks': 8, 'haptics.tracks': 4, 'audio.events': 64, 'haptics.events': 64,
};

const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
const isEvent = (ref) => isObject(ref) && 'on' in ref;

/** Every time written inside a template item, including curve keys. */
function timesIn(value) {
  if (Array.isArray(value)) return value.flatMap(timesIn);
  if (!isObject(value)) return [];
  return Object.entries(value).flatMap(([key, v]) => {
    if (key === 'curve') return v.map((row) => row[0]);
    return ['start', 'end', 't', 'until', 'delay', 'release'].includes(key) && !Array.isArray(v) ? [v] : timesIn(v);
  });
}

/** `{ beat: n }` anywhere in the recipe becomes seconds, and `{ beats: n }` a length. In a template, beats count from its copy's start. */
function countBeats(source, problems) {
  const tempo = source.timeline?.tempo;
  const beat = tempo ? 60 / tempo.bpm : undefined;
  const missing = (path) => problems.push({ rule: 'S3', path, message: 'counts in beats, but `timeline.tempo` is not set' });
  const walk = (value, path, offset) => {
    if (Array.isArray(value)) return value.map((v, i) => walk(v, `${path}/${i}`, offset));
    if (!isObject(value)) return value;
    if (typeof value.beat === 'number') {
      if (beat === undefined) { missing(path); return 0; }
      return Math.max(0, offset + value.beat * beat + (value.offset ?? 0));
    }
    if (typeof value.beats === 'number') {
      if (beat === undefined) { missing(path); return 1; }
      return value.beats * beat;
    }
    return Object.fromEntries(Object.entries(value).map(([key, v]) => [key, walk(v, `${path}/${key}`, path === '' && key === 'templates' ? 0 : offset)]));
  };
  return walk(source, '', tempo?.offset ?? 0);
}

/** What a template calls its own: characters, events and curves. Each later copy gets names of its own (`hero`, `hero_2`, …). */
function ownNames(template) {
  const characters = new Set((template.characters ?? []).map((c) => c.id)), events = new Set(), heads = new Set(), curves = new Set();
  for (const act of template.actions ?? []) if (act.id) heads.add(act.id);
  for (const block of [...(template.passes ?? []), ...(template.shapes ?? [])]) if (block.name) curves.add(block.name);
  const walk = (value) => {
    if (Array.isArray(value)) value.forEach(walk);
    else if (isObject(value)) for (const [key, v] of Object.entries(value)) { if (key === 'emits' && typeof v === 'string') { events.add(v); heads.add(v); } else walk(v); }
  };
  walk(template);
  const owns = (event) => events.has(event) || heads.has(event.slice(0, Math.max(0, event.lastIndexOf('.'))));
  /** A place on one of the template's own characters or events moves with it. */
  const holds = (place) => isObject(place) && (characters.has(place.character) || (typeof place.event === 'string' && owns(place.event)));
  const rename = (value, suffix, key) => {
    const other = (v) => (characters.has(v) ? v + suffix : v);
    if (Array.isArray(value)) return value.map((v) => (key === 'actors' && typeof v === 'string' ? other(v) : rename(v, suffix)));
    if (isObject(value)) {
      const named = Object.fromEntries(Object.entries(value).map(([k, v]) => [k, k === 'params' ? structuredClone(v) : rename(v, suffix, k)]));
      if (typeof value.on === 'string' && owns(value.on)) named.own = true; // Taken off again when its time is worked out.
      return named;
    }
    if (typeof value !== 'string') return value;
    if (['character', 'actor', 'target', 'from'].includes(key)) return other(value);
    if (key === 'emits') return value + suffix;
    if (key === 'on' || key === 'event') {
      if (events.has(value)) return value + suffix;
      const dot = value.lastIndexOf('.');
      return dot > 0 && heads.has(value.slice(0, dot)) ? `${value.slice(0, dot)}${suffix}.${other(value.slice(dot + 1))}` : value;
    }
    if ((key === 'ref' || key === 'name') && curves.has(value)) return value + suffix;
    return value;
  };
  return { holds, owns, rename };
}

/**
 * @returns {{ recipe: object, origin: Map<object, string>, problems: {rule: string, path: string, message: string}[] }}
 * `origin` gives the template path each expanded item came from, for diagnostics the author can act on.
 */
export function expandTemplates(raw) {
  const problems = [];
  const origin = new Map();
  const source = countBeats(raw, problems);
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
  const plus = (item, start) => {
    const a = term(item);
    const b = term(start);
    if (!a) return item;
    if (!b || (a.on && b.on)) return start;
    const on = a.on ?? b.on;
    return on ? { on, offset: a.s + b.s } : Math.max(0, a.s + b.s);
  };

  const lists = Object.fromEntries(['characters', 'expressions', 'actions', 'fx', 'layers', 'lights', 'shapes', 'passes', 'vignettes', 'flashes', 'shakes', 'audio', 'haptics'].map((k) => [k, []]));
  const camera = {};
  const copies = new Map();
  instances.forEach((instance, i) => {
    const template = Object.hasOwn(templates, instance.template) ? templates[instance.template] : undefined;
    if (!template) {
      problems.push({ rule: 'S21', path: `/instances/${i}/template`, message: `unknown template \`${instance.template}\`` });
      return;
    }
    const own = ownNames(template);
    if (isEvent(instance.start) && timesIn(template).some((t) => isEvent(t) && !own.owns(t.on))) {
      problems.push({ rule: 'S21', path: `/instances/${i}/start`, message: `starts on an event, but \`${instance.template}\` also times an item by an event` });
    }
    const { scale = 1, intensity = 1, colors, repeat } = instance;
    let after = 0, gap = repeat?.every ?? 0;
    for (let copy = 0; copy < (repeat?.count ?? 1); copy++) {
      const number = (copies.get(instance.template) ?? 0) + 1;
      copies.set(instance.template, number);
      const start = copy ? plus(after, instance.start) : instance.start;
      after += gap;
      gap *= repeat?.gapScale ?? 1;
      const [dx, dy] = (repeat?.stagger ?? [0, 0]).map((v) => v * copy), moves = dx !== 0 || dy !== 0;
      const at = instance.at && (moves ? [instance.at[0] + dx, instance.at[1] + dy] : instance.at);
      // Single items are put at `at`, or moved by the stagger where they are.
      const put = (place, written) => {
        if (own.holds(written)) return place;
        if (at) return at;
        if (!moves || !place) return place;
        return Array.isArray(place) ? [place[0] + dx, place[1] + dy] : { ...place, offset: [(place.offset?.[0] ?? 0) + dx, (place.offset?.[1] ?? 0) + dy] };
      };
      // Scenes are drawn around the middle of the stage, which goes to `at`.
      const middle = at ?? [0.5 + dx, 0.5 + dy];
      const stays = !instance.at && !moves && scale === 1;
      const move = (p) => (stays || !Array.isArray(p) ? p : [middle[0] + (p[0] - 0.5) * scale, middle[1] + (p[1] - 0.5) * scale]);
      const suffix = number > 1 ? `_${number}` : '';
      // An event of the template's own already moves with the copy that fires it.
      const sum = (item) => {
        if (!isEvent(item) || !item.own) return plus(item, start);
        const { own: _own, ...ref } = item;
        return ref;
      };
      const when = (item, key) => { if (item[key] !== undefined) item[key] = sum(item[key]); };
      const times = (item, key, k) => {
        if (item[key] === undefined || k === 1) return;
        if (typeof item[key] === 'number') item[key] *= k;
        else if (item[key].curve) item[key].curve = item[key].curve.map(([t, v, ...rest]) => [t, v * k, ...rest]);
      };
      const shift = (item, key) => { if (item[key]?.curve) item[key].curve = item[key].curve.map(([t, ...rest]) => [sum(t), ...rest]); };
      const dim = (value) => Math.min(1, value * intensity);
      const each = (items, place, list, apply) => (items ?? []).forEach((rawItem, k) => {
        const item = own.rename(rawItem, suffix);
        apply(item, rawItem);
        origin.set(item, `/templates/${instance.template}/${place}/${k}`);
        lists[list].push(item);
      });
      each(template.characters, 'characters', 'characters', (c) => {
        c.id += suffix;
        c.start = sum(c.start);
        c.at = move(c.at);
        if (scale !== 1) c.scale = (c.scale ?? 1) * scale;
        for (const key of c.keyframes ?? []) {
          key.t = sum(key.t);
          if (key.at) key.at = move(key.at);
          for (const k of ['scale', 'scaleX', 'scaleY']) times(key, k, scale);
        }
      });
      each(template.expressions, 'expressions', 'expressions', (e) => {
        e.start = sum(e.start);
        if (intensity !== 1) e.intensity = dim(e.intensity ?? 1);
      });
      each(template.actions, 'actions', 'actions', (a) => {
        if (a.id) a.id += suffix;
        a.start = sum(a.start);
        if (a.to) a.to = move(a.to);
        times(a, 'distance', scale);
        if (intensity !== 1) a.intensity = dim(a.intensity ?? 1);
      });
      each(template.shapes, 'shapes', 'shapes', (s) => {
        s.delay = sum(s.delay);
        when(s, 'release');
        for (const key of ['at', 'from', 'to']) if (s[key]) s[key] = move(s[key]);
        if (!s.at && !stays && ['fragments', 'ring', 'bloom', 'unfold'].includes(s.shape)) s.at = middle;
        for (const key of ['points', 'target']) if (s[key]) s[key] = s[key].map(move);
        for (const key of ['size', 'strength', 'open']) shift(s, key);
        for (const key of ['radius', 'width', 'jitter', 'amplitude', 'size']) times(s, key, scale);
        times(s, 'strength', intensity);
        if (colors?.length) s.colors = colors;
      });
      each(template.passes, 'passes', 'passes', (p) => {
        p.start = sum(p.start);
        when(p, 'end');
        if (p.at) p.at = move(p.at); else if (!stays) p.at = middle;
        for (const key of ['radius', 'strength']) shift(p, key);
        for (const key of ['radius', 'width']) times(p, key, scale);
        times(p, 'strength', intensity);
        if (colors?.length) p.colors = colors;
      });
      for (const [key, param] of Object.entries(own.rename(template.camera ?? {}, suffix))) {
        if (!param.curve) {
          problems.push({ rule: 'S21', path: `/templates/${instance.template}/camera/${key}`, message: 'a template moves the camera with a `curve`; a fixed value belongs in `stage.camera`' });
        } else (camera[key] ??= []).push(...param.curve.map(([t, ...rest]) => [sum(t), ...rest]));
      }
      each(template.fx, 'fx', 'fx', (fx, written) => {
        fx.start = sum(fx.start);
        fx.at = put(fx.at, written.at);
        if (scale !== 1) fx.scale = (fx.scale ?? 1) * scale;
        if (intensity !== 1) fx.intensity = dim(fx.intensity ?? 1);
        if (colors?.length) fx.colors = colors;
      });
      each(template.layers, 'layers', 'layers', (layer, written) => {
        if (layer.emitter.type === 'point') layer.emitter.at = put(layer.emitter.at, written.emitter.at);
        else if (moves && layer.emitter.type === 'area') {
          for (const [key, d] of [['x', dx], ['y', dy]]) if (layer.emitter[key] !== undefined) layer.emitter[key] = [layer.emitter[key]].flat().map((v) => v + d);
        }
        layer.timing.start = sum(layer.timing.start);
        if (scale !== 1) layer.size = Array.isArray(layer.size) ? layer.size.map((x) => x * scale) : layer.size * scale;
        if (colors?.length) layer.colors = colors;
      });
      each(template.lights, 'lights', 'lights', (light, written) => {
        light.start = sum(light.start);
        when(light, 'end');
        for (const key of ['intensity', 'radius']) shift(light, key);
        light.at = put(light.at, written.at);
        if (colors?.length) light.color = colors[0];
      });
      for (const key of ['vignettes', 'flashes', 'shakes']) {
        each(template.washes?.[key], `washes/${key}`, key, (wash) => {
          wash.t = sum(wash.t);
          if (intensity === 1) return;
          if (key === 'flashes') wash.strength = dim(wash.strength);
          if (key === 'shakes') wash.amplitude *= intensity;
        });
      }
      each(template.audio, 'audio', 'audio', (ev, written) => {
        ev.t = sum(ev.t);
        if (ev.loop) ev.loop.until = sum(ev.loop.until);
        for (const key of ['gain', 'pan', 'pitch', 'cutoff']) if (ev.curves) shift(ev.curves, key);
        if (ev.at !== undefined) ev.at = put(ev.at, written.at);
        else if (at && ev.x === undefined && ev.curves?.pan === undefined) ev.x = at[0];
        if (intensity !== 1 && ev.gain !== undefined) ev.gain = dim(ev.gain);
      });
      each(template.haptics, 'haptics', 'haptics', (ev) => {
        ev.t = sum(ev.t);
        for (const key of ['intensity', 'sharpness']) if (ev.curves) shift(ev.curves, key);
        if (intensity !== 1 && ev.intensity !== undefined) ev.intensity = Array.isArray(ev.intensity) ? ev.intensity.map(dim) : dim(ev.intensity);
      });
    }
  });

  const add = (holder, key, items) => { if (items.length) holder[key] = [...(holder[key] ?? []), ...items]; };
  const visual = recipe.visual ?? {};
  const washes = visual.washes ?? {};
  for (const key of ['characters', 'expressions', 'actions', 'fx']) add(recipe, key, lists[key]);
  for (const key of ['layers', 'lights', 'shapes', 'passes']) add(visual, key, lists[key]);
  for (const key of ['vignettes', 'flashes', 'shakes']) add(washes, key, lists[key]);
  if (Object.keys(washes).length) visual.washes = washes;
  if (Object.keys(visual).length) recipe.visual = visual;
  for (const [key, rows] of Object.entries(camera)) {
    const base = ((recipe.stage ??= {}).camera ??= {})[key];
    if (base?.ref) problems.push({ rule: 'S21', path: `/stage/camera/${key}`, message: 'a template cannot add to a camera value that refs another curve' });
    else recipe.stage.camera[key] = { curve: [...(base === undefined ? [] : base.curve ?? [[0, base]]), ...rows] };
    if (recipe.stage.camera[key].curve?.length > 32) problems.push({ rule: 'S21', path: '/instances', message: `expand \`stage.camera.${key}\` to ${recipe.stage.camera[key].curve.length} keys, above the limit of 32` });
  }
  if (lists.audio.length) (recipe.audio ??= {}).tracks = [...(recipe.audio.tracks ?? []), { role: 'impact', events: lists.audio }];
  if (lists.haptics.length) (recipe.haptics ??= {}).tracks = [...(recipe.haptics.tracks ?? []), { events: lists.haptics }];

  const tooMany = (what, count) => {
    const limit = EXPANDED_LIMITS[what];
    if (count > limit) problems.push({ rule: 'S21', path: '/instances', message: `expand \`${what}\` to ${count} entries, above the limit of ${limit}` });
  };
  for (const key of ['characters', 'expressions', 'actions', 'fx']) tooMany(key, (recipe[key] ?? []).length);
  for (const key of ['layers', 'lights', 'shapes', 'passes']) tooMany(`visual.${key}`, (visual[key] ?? []).length);
  for (const key of ['vignettes', 'flashes', 'shakes']) tooMany(`visual.washes.${key}`, (washes[key] ?? []).length);
  for (const key of ['audio', 'haptics']) {
    tooMany(`${key}.tracks`, (recipe[key]?.tracks ?? []).length);
    tooMany(`${key}.events`, lists[key].length);
  }
  return { recipe, origin, problems };
}
