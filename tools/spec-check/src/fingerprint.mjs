// Recipe fingerprints and composition similarity (Halo Emoji creative diversity, ADR-0032).
//
// A fingerprint abstracts a Schema 5 recipe into what a viewer perceives: how the hero moves, which kinds of particles
// exist and where they come from, how the show is paced, what it sounds and feels like, and its palette. Raw JSON values
// never count as diversity: speeds, counts and exact colours are bucketed or reduced to classes before comparing, and
// the emoji glyphs themselves are kept out of the composition score, so a recipe that only swaps the emoji of another
// one scores as a near-duplicate. Pure: no I/O, no clock, no randomness.

import { expandTemplates } from './templates.mjs';

/** Facet weights of the composition similarity (sum 1). The cast's emoji glyphs are deliberately absent. */
export const FACET_WEIGHTS = {
  motion: 0.2,
  vocabulary: 0.18,
  spatial: 0.14,
  temporal: 0.16,
  audio: 0.14,
  haptic: 0.05,
  palette: 0.08,
  text: 0.05,
};

/**
 * Similarity thresholds, calibrated against the 30 catalogue recipes (whose nearest neighbours sit well below
 * `similar`) and their pre-identity-pass versions (git 002fa58, whose audited clusters sit above it); see
 * tools/spec-check/test/fingerprint.test.mjs.
 */
export const DIVERSITY = {
  duplicate: 0.8, // a variant of an existing recipe, not a new effect: fails the diversity gate
  similar: 0.7, // shares its composition strategy: a warning the author must answer
};

const TAU = Math.PI * 2;
const round = (x, d = 3) => Math.round(x * 10 ** d) / 10 ** d;
const lo = (span) => (Array.isArray(span) ? Math.min(...span) : span ?? 0);
const hi = (span) => (Array.isArray(span) ? Math.max(...span) : span ?? 0);
const mid = (span) => (Array.isArray(span) ? (span[0] + span[span.length - 1]) / 2 : span ?? 0);
const isNum = (v) => typeof v === 'number' && Number.isFinite(v);

/**
 * Built-in `fx[]` cues are whole effects; for composition they count as a block of particles of a known kind
 * and direction (FXLibrary.swift), so recipes built from cues compare fairly with recipes built from layers.
 */
const FX_MODEL = {
  'fx.impact.explosion': { shape: 'flame', dir: 'radial', weight: 1.2 },
  'fx.impact.shockwave': { shape: 'ring', dir: 'radial', weight: 1 },
  'fx.impact.sparks': { shape: 'spark', dir: 'radial', weight: 0.6 },
  'fx.impact.flash': { shape: 'flash', dir: 'still', weight: 1.5, flash: true },
  'fx.impact.debris': { shape: 'shard', dir: 'radial', weight: 0.6 },
  'fx.fire.flames': { shape: 'flame', dir: 'up', weight: 0.6 },
  'fx.fire.smoke': { shape: 'smoke', dir: 'up', weight: 0.3 },
  'fx.celebration.confetti': { shape: 'confetti', dir: 'fan-up', weight: 0.8 },
  'fx.energy.lightning': { shape: 'arc', dir: 'down', weight: 1 },
  'fx.light.glow': { shape: 'glow', dir: 'still', weight: 0.3 },
  'fx.motion.trail': { shape: 'spark', dir: 'side', weight: 0.3 },
  'fx.magic.sparkles': { shape: 'star', dir: 'still', weight: 0.4 },
};
const FX_MASS = 24;

/**
 * Sound families: swapping `boom` for `bang` is a different value, not a different sound identity, so the audio facet
 * compares families as well as sounds. Unlisted sounds form their own family.
 */
const SOUND_FAMILY = {
  boom: 'detonation', bang: 'detonation', cannon: 'detonation', bassDrop: 'detonation', thunder: 'detonation', gong: 'resonant-hit',
  crackle: 'crackle', fizz: 'crackle', fire: 'crackle', steamHiss: 'crackle', glitch: 'crackle',
  chime: 'sparkle', shimmer: 'sparkle', sparklePing: 'sparkle', crystalChoir: 'sparkle', windChime: 'sparkle', bell: 'resonant-hit', harp: 'melodic', notePluck: 'melodic', lullaby: 'melodic', padSwell: 'melodic', laughChime: 'melodic',
  swoosh: 'air', breeze: 'air', whistle: 'air', flutter: 'air', vortex: 'air', launch: 'air',
  pop: 'pop', bubblePop: 'pop', kissPop: 'pop', corkPop: 'pop', boing: 'pop', squeeze: 'pop',
  heartbeat: 'pulse', drumroll: 'pulse', discoBeat: 'pulse', clap: 'pulse', applause: 'crowd', fanfare: 'crowd', roar: 'voice', honk: 'voice',
  rain: 'water', splash: 'water', ice: 'crystal', clink: 'crystal', snip: 'crystal', lockClick: 'mechanism', cameraSnap: 'mechanism', arcade: 'mechanism', siren: 'mechanism',
  zap: 'electric',
}; // particles one cue stands for in the vocabulary and spatial facets
const fxModel = (id) => FX_MODEL[id] ?? { shape: String(id).split('.')[1] ?? 'fx', dir: 'radial', weight: 0.5 };

/** Resolve a timeRef to seconds the way the validator does (beats, acts, numbers; events fall back to 0). */
function timeResolver(recipe) {
  const beats = new Map((recipe.timeline?.beats ?? []).map((b) => [b.id, b.t]));
  const acts = new Map((recipe.timeline?.acts ?? []).map((a) => [a.id, a]));
  return (ref) => {
    if (isNum(ref)) return ref;
    if (ref && typeof ref === 'object') {
      if ('at' in ref) return (beats.get(ref.at) ?? acts.get(ref.at)?.start ?? 0) + (ref.offset ?? 0);
      if ('act' in ref) { const a = acts.get(ref.act); return a ? a.start + (a.end - a.start) * (ref.u ?? 0) : 0; }
    }
    return null;
  };
}

/** Colour → [hue 0..1, saturation, lightness] for "#rrggbb" / "#rrggbbaa"; null otherwise. */
function hsl(hex) {
  if (typeof hex !== 'string' || !/^#[0-9a-f]{6}/i.test(hex)) return null;
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b); const min = Math.min(r, g, b); const l = (max + min) / 2;
  const d = max - min;
  if (d === 0) return [0, 0, l];
  const s = d / (1 - Math.abs(2 * l - 1));
  let h = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  h /= 6; if (h < 0) h += 1;
  return [h, s, l];
}

/** Direction class of a layer's initial velocity: up, down, left/right (sideways), radial (wide spread) or still. */
function directionOf(layer) {
  const v = layer.velocity ?? {};
  if (v.speed !== undefined || v.angle !== undefined) {
    if (hi(v.speed) < 8) return 'still';
    if (v.angle === undefined) return 'radial';
    const spread = Math.abs(hi(v.angle) - lo(v.angle));
    if (spread >= Math.PI * 1.2) return 'radial';
    const a = ((mid(v.angle) % TAU) + TAU) % TAU; // screen space: y grows downward
    const dx = Math.cos(a); const dy = Math.sin(a);
    if (spread >= Math.PI * 0.6) return dy < -0.5 ? 'fan-up' : dy > 0.5 ? 'fan-down' : 'fan-side';
    if (Math.abs(dy) >= Math.abs(dx)) return dy < 0 ? 'up' : 'down';
    return 'side';
  }
  const vx = mid(v.x); const vy = mid(v.y);
  if (Math.abs(vx) < 8 && Math.abs(vy) < 8) {
    const g = layer.forces?.gravity ?? layer.forces?.wind?.y;
    if (isNum(g) && Math.abs(g) > 8) return g > 0 ? 'down' : 'up';
    return 'still';
  }
  if (Math.abs(vy) >= Math.abs(vx)) return vy < 0 ? 'up' : 'down';
  return 'side';
}

/** 3×3 stage cell of a layer's emitter: t/m/b × l/c/r. Area emitters spanning most of the stage are "wide". */
function cellsOf(layer, characters) {
  const e = layer.emitter ?? {};
  const cell = (x, y) => `${y < 0.36 ? 't' : y > 0.64 ? 'b' : 'm'}${x < 0.36 ? 'l' : x > 0.64 ? 'r' : 'c'}`;
  if (e.type === 'point') {
    const at = Array.isArray(e.at) ? e.at : characters.get(e.at?.character)?.at;
    return at ? [cell(at[0], at[1])] : ['mc'];
  }
  if (e.type === 'area') {
    const xs = [lo(e.x), hi(e.x)]; const ys = [lo(e.y), hi(e.y)];
    const wide = xs[1] - xs[0] >= 0.6; const tall = ys[1] - ys[0] >= 0.6;
    if (wide && tall) return ['wide'];
    const cy = (ys[0] + ys[1]) / 2; const cx = (xs[0] + xs[1]) / 2;
    if (wide) return [`${cy < 0.36 ? 't' : cy > 0.64 ? 'b' : 'm'}-band`];
    if (tall) return [`${cx < 0.36 ? 'l' : cx > 0.64 ? 'r' : 'c'}-column`];
    return [cell(cx, cy)];
  }
  return ['touch'];
}

/** What the hero (and the rest of the cast) does: motion tokens independent of the glyphs used. */
function castMotion(characters, resolveTime) {
  const tokens = new Set();
  let swaps = 0; let travel = 0; let heroSeen = false;
  const sorted = [...characters].sort((a, b) => (a.role === 'lead' ? -1 : 0) - (b.role === 'lead' ? -1 : 0));
  sorted.forEach((ch, index) => {
    const who = index === 0 ? 'hero' : 'cast';
    const kfs = ch.keyframes ?? [];
    const points = [ch.at, ...kfs.map((k) => k.at)].filter(Array.isArray);
    let dist = 0;
    for (let i = 1; i < points.length; i++) dist += Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
    if (ch.path) { tokens.add(`${who}:path`); dist = Math.max(dist, 0.4); }
    const first = points[0]; const last = points[points.length - 1];
    if (dist < 0.05) tokens.add(`${who}:anchored`);
    else {
      const dx = last[0] - first[0]; const dy = last[1] - first[1];
      const net = Math.hypot(dx, dy);
      if (net < dist * 0.35) tokens.add(`${who}:roams`);
      else if (Math.abs(dy) > Math.abs(dx) * 1.6) tokens.add(`${who}:${dy < 0 ? 'rises' : 'falls'}`);
      else if (Math.abs(dx) > Math.abs(dy) * 1.6) tokens.add(`${who}:crosses`);
      else tokens.add(`${who}:diagonal`);
    }
    if (index === 0) { travel = dist; heroSeen = true; }
    const scales = [ch.scale ?? 1, ...kfs.map((k) => k.scale).filter(isNum)];
    const range = Math.max(...scales) / Math.max(0.01, Math.min(...scales));
    let reversals = 0;
    for (let i = 2; i < scales.length; i++) if ((scales[i] - scales[i - 1]) * (scales[i - 1] - scales[i - 2]) < 0) reversals++;
    if (reversals >= 2) tokens.add(`${who}:pulses`);
    else if (range >= 1.35) tokens.add(`${who}:${scales[scales.length - 1] >= scales[0] ? 'grows' : 'shrinks'}`);
    if (kfs.some((k) => isNum(k.rotation) && Math.abs(k.rotation - (ch.rotation ?? 0)) > 0.6)) tokens.add(`${who}:turns`);
    if (kfs.some((k) => isNum(k.scaleX) || isNum(k.scaleY) || isNum(k.skewX) || isNum(k.skewY))) tokens.add(`${who}:squash`);
    if (kfs.some((k) => k.wobble || k.wave || k.melt || k.bend || k.bulge || k.squash) || ch.jiggle) tokens.add(`${who}:deforms`);
    if (kfs.some((k) => k.flipX !== undefined)) tokens.add(`${who}:flips`);
    if (kfs.some((k) => isNum(k.opacity) && k.opacity < 0.5)) tokens.add(`${who}:vanishes`);
    if (kfs.some((k) => k.tint || isNum(k.glow))) tokens.add(`${who}:lights-up`);
    const glyphSwaps = kfs.filter((k) => k.emoji && k.emoji !== ch.emoji).length;
    if (glyphSwaps) { tokens.add(`${who}:changes-face`); swaps += glyphSwaps; }
    if (ch.ghost) tokens.add(`${who}:afterimage`);
    const start = resolveTime(ch.start) ?? 0;
    if (index > 0 && start > 0.5) tokens.add('cast:arrives-late');
  });
  if (characters.length >= 2) tokens.add(characters.length >= 4 ? 'cast:ensemble' : 'cast:duo');
  return { tokens, swaps, heroTravel: heroSeen ? travel : 0 };
}

/**
 * Build the fingerprint of one recipe (templates expanded). Optional `metrics` are HaloFXRender frame metrics
 * (`{ duration, frames: [{ t, energy, lit, ... }] }`) and add a rendered energy-curve signature.
 */
export function fingerprintRecipe(source, { metrics = null } = {}) {
  const { recipe } = expandTemplates(source);
  const resolveTime = timeResolver(recipe);
  const characters = recipe.characters ?? [];
  const charById = new Map(characters.map((c) => [c.id, c]));
  // Field layers (`visual.fields[].layer`) are particles too; their field forces become motion.
  const fieldLayers = (recipe.visual?.fields ?? []).filter((f) => f.layer).map((f) => ({
    ...f.layer,
    forces: { ...(f.layer.forces ?? {}), ...(f.vortices?.length ? { vortex: 1 } : {}), ...(f.wind ? { wind: 1 } : {}), ...(f.attractors?.length ? { attractor: 1 } : {}), ...(f.curl ? { curl: 1 } : {}) },
  }));
  const layers = [...(recipe.visual?.layers ?? []), ...fieldLayers];
  const layerPaths = [
    ...(recipe.visual?.layers ?? []).map((_, i) => `/visual/layers/${i}`),
    ...(recipe.visual?.fields ?? []).map((f, i) => (f.layer ? `/visual/fields/${i}/layer` : null)).filter(Boolean),
  ];
  const lead = characters.find((c) => c.role === 'lead') ?? characters[0] ?? null;

  // Cast (reported, not part of the composition score).
  const emoji = new Set();
  for (const c of characters) {
    emoji.add(c.emoji);
    for (const k of c.keyframes ?? []) if (k.emoji) emoji.add(k.emoji);
  }
  for (const ex of recipe.expressions ?? []) { if (ex.glyphSwap) emoji.add(ex.glyphSwap); if (ex.overlayEmoji) emoji.add(ex.overlayEmoji); }

  // Motion language.
  const cast = castMotion(characters, resolveTime);
  const motion = new Set(cast.tokens);
  for (const l of layers) {
    if (l.motion?.type && l.motion.type !== 'ballistic') motion.add(`particles:${l.motion.type}`);
    for (const key of Object.keys(l.forces ?? {})) motion.add(`force:${key}`);
    if (l.forceField) motion.add('force:field');
    if (l.subEmitters?.length) motion.add('particles:sub-emit');
    if (l.stretch) motion.add('particles:stretch');
  }
  if (recipe.visual?.forceFields?.length) motion.add('force:scene-field');
  for (const a of recipe.actions ?? []) motion.add(`action:${String(a.kind).split('.').slice(1, 3).join('.')}`);
  for (const ex of recipe.expressions ?? []) motion.add(`expression:${String(ex.expression).split('.')[1]}`);
  const cam = recipe.stage?.camera;
  if (cam) for (const k of Object.keys(cam)) motion.add(`camera:${k}`);

  // Visual vocabulary: particle kinds weighted by count, plus the look tokens.
  const shapeMass = {};
  let totalCount = 0;
  const look = new Set();
  for (const l of layers) {
    const base = String(l.shape).split('.')[0];
    const n = Math.max(1, hi(l.count ?? l.fixedCount ?? 1));
    shapeMass[base] = (shapeMass[base] ?? 0) + n;
    totalCount += n;
    if (l.material) look.add(`material:${l.material}`);
    for (const m of Object.keys(l.modifiers ?? {})) look.add(`modifier:${m}`);
    look.add(`depth:${l.layer ?? 'light'}`);
  }
  for (const f of recipe.fx ?? []) {
    const m = fxModel(f.fx);
    shapeMass[m.shape] = (shapeMass[m.shape] ?? 0) + FX_MASS;
    totalCount += FX_MASS;
    look.add(`fx:${f.fx}`);
  }
  for (const p of recipe.visual?.passes ?? []) look.add(`pass:${p.kind}`);
  const washes = recipe.visual?.washes ?? {};
  for (const [kind, list] of Object.entries(washes)) if (Array.isArray(list) && list.length) look.add(`wash:${kind}`);
  const lights = recipe.visual?.lights ?? [];
  if (lights.length) look.add(lights.length >= 3 ? 'lights:many' : 'lights:few');
  if (recipe.stage?.backdrop) look.add('stage:backdrop');
  if (recipe.visual?.environment) look.add('stage:environment');
  for (const k of characters.flatMap((c) => c.keyframes ?? [])) if (k.blur) look.add('hero:blur');

  // Spatial composition: where particles are born and where they go, weighted by count.
  const cells = {}; const directions = {};
  for (const l of layers) {
    const n = Math.max(1, hi(l.count ?? l.fixedCount ?? 1));
    const cs = cellsOf(l, charById);
    for (const c of cs) cells[c] = (cells[c] ?? 0) + n / cs.length;
    const d = directionOf(l);
    directions[d] = (directions[d] ?? 0) + n;
  }
  for (const f of recipe.fx ?? []) {
    const m = fxModel(f.fx);
    const at = Array.isArray(f.at) ? f.at : charById.get(f.at?.character)?.at ?? [0.5, 0.5];
    const c = `${at[1] < 0.36 ? 't' : at[1] > 0.64 ? 'b' : 'm'}${at[0] < 0.36 ? 'l' : at[0] > 0.64 ? 'r' : 'c'}`;
    cells[c] = (cells[c] ?? 0) + FX_MASS;
    directions[m.dir] = (directions[m.dir] ?? 0) + FX_MASS;
  }
  const heroAt = lead?.at ?? [0.5, 0.5];
  const heroPlacement = Math.abs(heroAt[0] - 0.5) < 0.12 && Math.abs(heroAt[1] - 0.5) < 0.15 ? 'centred' : 'off-centre';

  // Temporal structure: when things happen, normalised by the show's length.
  const events = []; // { t, weight, kind }
  const addEvent = (t, weight, kind) => { if (isNum(t)) events.push({ t, weight, kind }); };
  for (const track of recipe.audio?.tracks ?? []) for (const e of track.events ?? []) addEvent(resolveTime(e.t), (e.gain ?? 0.7), 'audio');
  for (const e of recipe.audio?.cues ?? []) addEvent(resolveTime(e.t), (e.intensity ?? 0.7), 'audio');
  for (const track of recipe.haptics?.tracks ?? []) for (const e of track.events ?? []) addEvent(resolveTime(e.t), (e.intensity ?? 0.6) * (e.kind === 'impact' || e.kind === 'thud' ? 1.2 : 0.8), 'haptic');
  for (const f of washes.flashes ?? []) addEvent(resolveTime(f.t), 1.5 * (f.strength ?? 0.2) * 5, 'flash');
  for (const s of washes.shakes ?? []) addEvent(resolveTime(s.t), Math.min(1.5, (s.amplitude ?? 5) / 8), 'shake');
  for (const l of layers) addEvent(lo(l.timing?.delay), 0.15, 'layer');
  for (const f of recipe.fx ?? []) { const m = fxModel(f.fx); addEvent(resolveTime(f.start) ?? 0, m.weight * (f.intensity ?? 1), m.flash ? 'flash' : 'fx'); }
  for (const ex of recipe.expressions ?? []) addEvent(resolveTime(ex.start) ?? 0, 0.3, 'expression');
  for (const c of characters) for (const k of c.keyframes ?? []) if (k.emoji) addEvent(resolveTime(k.t), 0.4, 'swap');
  const lastEvent = Math.max(0, ...events.map((e) => e.t));
  const charactersEnd = Math.max(0, ...characters.map((c) => (resolveTime(c.start) ?? 0) + (c.duration ?? 0)));
  const duration = Math.max(0.5, metrics?.duration ?? 0, lastEvent, charactersEnd);
  const BINS = 10;
  const pacing = new Array(BINS).fill(0);
  for (const e of events) pacing[Math.min(BINS - 1, Math.floor((e.t / duration) * BINS))] += e.weight;
  const sensoryEvents = events.filter((e) => e.kind !== 'layer');
  const climaxEvent = sensoryEvents.reduce((best, e) => (!best || e.weight > best.weight + 1e-9 ? e : best), null);
  const climax = climaxEvent ? climaxEvent.t : duration / 2;
  const beatTimes = [...new Set(sensoryEvents.map((e) => Math.round(e.t / 0.15)))].sort((a, b) => a - b);
  const beats = beatTimes.length;
  const anticipation = sensoryEvents.filter((e) => e.t < climax - 0.3).length;
  const aftermath = sensoryEvents.filter((e) => e.t > climax + 0.3).length;

  // Audio and haptics.
  const sounds = new Set();
  for (const track of recipe.audio?.tracks ?? []) for (const e of track.events ?? []) sounds.add(e.sound);
  for (const e of recipe.audio?.cues ?? []) sounds.add(e.sound);
  const audio = new Set([...sounds].flatMap((s) => [`sound:${s}`, `family:${SOUND_FAMILY[s] ?? s}`]));
  if (recipe.stage?.space) audio.add(`space:${recipe.stage.space}`);
  const audioCount = events.filter((e) => e.kind === 'audio').length;
  audio.add(`density:${audioCount === 0 ? 'silent' : audioCount <= 2 ? 'sparse' : audioCount <= 5 ? 'phrased' : 'busy'}`);
  const haptic = new Set();
  for (const track of recipe.haptics?.tracks ?? []) for (const e of track.events ?? []) { haptic.add(`kind:${e.kind}`); if (e.style) haptic.add(`style:${e.style}`); }
  const hapticCount = events.filter((e) => e.kind === 'haptic').length;
  haptic.add(`density:${hapticCount === 0 ? 'none' : hapticCount <= 2 ? 'accent' : 'rhythm'}`);

  // Palette: 12 hue bins weighted by saturation, plus neutral and dark/light mass.
  const palette = new Array(14).fill(0);
  const addColor = (c, w = 1) => {
    const v = hsl(c); if (!v) return;
    const [h, s, l] = v;
    if (s < 0.15) palette[l > 0.6 ? 12 : 13] += w;
    else palette[Math.floor(h * 12) % 12] += w * Math.min(1, s + 0.2);
  };
  for (const l of layers) for (const c of l.colors ?? []) addColor(c, Math.max(1, hi(l.count ?? 1)) / Math.max(1, (l.colors ?? []).length));
  for (const c of recipe.visual?.text?.colors ?? []) addColor(c, 2);
  for (const li of lights) addColor(li.color, 4);
  for (const f of washes.flashes ?? []) addColor(f.color, 2);
  if (recipe.stage?.backdrop?.color) addColor(recipe.stage.backdrop.color, 3);

  // Message text treatment.
  const t = recipe.visual?.text;
  const text = new Set(t ? ['shape', 'spawn', 'hold', 'disperse', 'position'].map((k) => `${k}:${t[k] ?? '-'}`) : ['none']);

  const rendered = metrics?.frames?.length ? renderedSignature(metrics) : null;

  return {
    id: source.id ?? null,
    cast: { emoji: [...emoji], size: characters.length, glyphSwaps: cast.swaps, heroPlacement, heroTravel: round(cast.heroTravel) },
    facets: {
      motion: [...motion].sort(),
      vocabulary: { shapes: Object.fromEntries(Object.entries(shapeMass).map(([k, v]) => [k, round(v / Math.max(1, totalCount))])), look: [...look].sort() },
      spatial: {
        cells: normalize(cells),
        directions: normalize(directions),
        hero: heroPlacement,
      },
      temporal: {
        duration: round(duration, 2),
        climax: round(climax / duration),
        beats,
        anticipation,
        aftermath,
        pacing: normalizeArray(pacing),
      },
      audio: [...audio].sort(),
      haptic: [...haptic].sort(),
      palette: normalizeArray(palette),
      text: [...text].sort(),
    },
    rendered,
    archetypes: detectArchetypes(recipe, { lead, layers, layerPaths, washes, climax, duration, events, directions, shapeMass, totalCount, cast }),
  };
}

function normalize(map) {
  const total = Object.values(map).reduce((a, b) => a + b, 0) || 1;
  return Object.fromEntries(Object.entries(map).sort().map(([k, v]) => [k, round(v / total)]));
}
function normalizeArray(arr) {
  const total = arr.reduce((a, b) => a + b, 0) || 1;
  return arr.map((v) => round(v / total));
}

/** The rendered energy and lit curves resampled to 16 bins of the show, each scaled to its own peak. */
export function renderedSignature(metrics) {
  const { frames } = metrics;
  const duration = metrics.duration ?? Math.max(...frames.map((f) => f.t));
  const BINS = 16;
  const curve = (key) => {
    const bins = new Array(BINS).fill(0); const counts = new Array(BINS).fill(0);
    for (const f of frames) {
      const b = Math.min(BINS - 1, Math.floor((f.t / Math.max(duration, 1e-6)) * BINS));
      bins[b] += f[key] ?? 0; counts[b]++;
    }
    const avg = bins.map((v, i) => (counts[i] ? v / counts[i] : 0));
    const peak = Math.max(...avg) || 1;
    return avg.map((v) => round(v / peak));
  };
  return { energy: curve('energy'), lit: curve('lit') };
}

/**
 * Composition anti-patterns found by the catalogue identity audit (docs/audit/HALO_EMOJI_RECIPE_IDENTITY_AUDIT.md §1).
 * Each is a habit, not an error: it names the recipe paths that carry it so a refinement can change exactly those.
 */
function detectArchetypes(recipe, ctx) {
  const { lead, layers, layerPaths, washes, climax, duration, events, directions, shapeMass, totalCount, cast } = ctx;
  const found = [];
  const flashes = washes.flashes ?? [];
  const resolveTime = timeResolver(recipe);
  const near = (t) => Math.abs((t ?? -9) - climax) <= 0.25;
  const fxAt = (id) => (recipe.fx ?? []).map((f, i) => [f, i]).filter(([f]) => f.fx === id && near(resolveTime(f.start)));
  const flashPaths = flashes.map((f, i) => [f, i]).filter(([f]) => (f.strength ?? 0) >= 0.15 && near(resolveTime(f.t))).map(([, i]) => `/visual/washes/flashes/${i}`)
    .concat(fxAt('fx.impact.flash').map(([, i]) => `/fx/${i}`));
  const ringPaths = layers.map((l, i) => [l, i]).filter(([l]) => String(l.shape).split('.')[0] === 'ring' && near(lo(l.timing?.delay))).map(([, i]) => layerPaths[i])
    .concat(fxAt('fx.impact.shockwave').map(([, i]) => `/fx/${i}`));
  if (flashPaths.length && ringPaths.length) {
    found.push({ id: 'ring-flash-climax', message: 'The climax is a drawn ring plus a flash: the catalogue\'s most repeated climax shape for every kind of energy.', paths: [...ringPaths, ...flashPaths] });
  }
  if (lead) {
    const leadIndex = (recipe.characters ?? []).indexOf(lead);
    const centred = Math.abs((lead.at?.[0] ?? 0.5) - 0.5) < 0.12 && Math.abs((lead.at?.[1] ?? 0.5) - 0.5) < 0.15;
    const kfs = lead.keyframes ?? [];
    const acted = kfs.some((k) => Array.isArray(k.at) || k.emoji || (isNum(k.scale) && Math.abs(k.scale - (lead.scale ?? 1)) > 0.15) || isNum(k.rotation) || k.wobble || k.melt || k.wave || k.bend || k.bulge || k.squash || isNum(k.scaleX) || isNum(k.scaleY))
      || (recipe.expressions ?? []).some((e) => e.character === lead.id) || (recipe.actions ?? []).some((a) => a.actor === lead.id || a.actors?.includes(lead.id)) || lead.path;
    if (centred && !acted) {
      found.push({ id: 'static-centred-hero', message: 'The hero sits centred and nothing happens to it; the effect happens around the emoji instead of through it.', paths: [`/characters/${leadIndex}`] });
    }
  }
  const HALO = ['glow', 'spark', 'star', 'bokeh'];
  const halo = HALO.reduce((a, k) => a + (shapeMass[k] ?? 0), 0) / Math.max(1, totalCount);
  if (halo >= 0.7 && layers.length + (recipe.fx ?? []).length >= 2) {
    found.push({
      id: 'sparkle-halo',
      message: 'Glow, sparkles and stars carry most of the particles: the generic golden-halo look the audit retired.',
      paths: layers.map((l, i) => [l, i]).filter(([l]) => HALO.includes(String(l.shape).split('.')[0])).map(([, i]) => layerPaths[i])
        .concat((recipe.fx ?? []).map((f, i) => [f, i]).filter(([f]) => HALO.includes(fxModel(f.fx).shape)).map(([, i]) => `/fx/${i}`)),
    });
  }
  const totalDir = Object.values(directions).reduce((a, b) => a + b, 0) || 1;
  const topRain = layers.map((l, i) => [l, i]).filter(([l]) => l.emitter?.type === 'area' && hi(l.emitter.y) <= 0.2 && hi(l.emitter.x) - lo(l.emitter.x) >= 0.6 && directionOf(l) === 'down');
  const rainShare = topRain.reduce((a, [l]) => a + Math.max(1, hi(l.count ?? 1)), 0) / totalDir;
  if (rainShare >= 0.5) {
    found.push({ id: 'screen-rain', message: 'Most particles fall from a screen-wide band at the top: the "falling from the top" cluster.', paths: topRain.map(([, i]) => layerPaths[i]) });
  }
  const sensory = events.filter((e) => e.kind !== 'layer');
  if (sensory.length >= 2 && !sensory.some((e) => e.t < climax - 0.3)) {
    found.push({ id: 'no-anticipation', message: 'Nothing happens before the climax: there is no build-up for the peak to pay off.', paths: ['/audio/tracks', '/haptics/tracks', '/characters'] });
  }
  if (duration - climax > duration * 0.55 && !sensory.some((e) => e.t > climax + 0.5)) {
    found.push({ id: 'long-silent-fade', message: 'After an early climax the show only fades: no aftermath beat or resolution.', paths: ['/audio/tracks', '/characters'] });
  }
  if (cast.swaps === 0 && (recipe.characters ?? []).length === 1 && (recipe.expressions ?? []).length === 0 && !(lead?.keyframes ?? []).some((k) => k.tint || isNum(k.glow) || k.wobble)) {
    found.push({ id: 'flat-hero', message: 'A single emoji with no change of face, look or expression: the protagonist has no emotional beat.', paths: ['/characters/0/keyframes'] });
  }
  return found;
}

// ---------------------------------------------------------------------------------------------------------------
// Similarity

const jaccard = (a, b) => {
  const A = new Set(a); const B = new Set(b);
  if (!A.size && !B.size) return 1;
  let inter = 0; for (const x of A) if (B.has(x)) inter++;
  return inter / (A.size + B.size - inter);
};
const cosineMap = (a, b) => {
  const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
  let dot = 0; let na = 0; let nb = 0;
  for (const k of keys) { const x = a[k] ?? 0; const y = b[k] ?? 0; dot += x * y; na += x * x; nb += y * y; }
  return na && nb ? dot / Math.sqrt(na * nb) : (na || nb ? 0 : 1);
};
const cosine = (a, b) => cosineMap({ ...a }, { ...b });
const closeness = (x, y, scale) => Math.max(0, 1 - Math.abs(x - y) / scale);

/** Per-facet similarity (0..1) between two fingerprints, and the weighted composition similarity. */
export function compareFingerprints(a, b, weights = FACET_WEIGHTS) {
  const fa = a.facets; const fb = b.facets;
  const facets = {
    motion: jaccard(fa.motion, fb.motion),
    vocabulary: 0.6 * cosineMap(fa.vocabulary.shapes, fb.vocabulary.shapes) + 0.4 * jaccard(fa.vocabulary.look, fb.vocabulary.look),
    spatial: 0.45 * cosineMap(fa.spatial.cells, fb.spatial.cells) + 0.4 * cosineMap(fa.spatial.directions, fb.spatial.directions) + 0.15 * (fa.spatial.hero === fb.spatial.hero ? 1 : 0),
    temporal: 0.45 * cosine(fa.temporal.pacing, fb.temporal.pacing) + 0.25 * closeness(fa.temporal.climax, fb.temporal.climax, 0.3)
      + 0.15 * closeness(fa.temporal.beats, fb.temporal.beats, 6) + 0.15 * closeness(fa.temporal.duration, fb.temporal.duration, 2),
    audio: jaccard(fa.audio, fb.audio),
    haptic: jaccard(fa.haptic, fb.haptic),
    palette: cosine(fa.palette, fb.palette),
    text: jaccard(fa.text, fb.text),
  };
  let composition = Object.entries(weights).reduce((sum, [k, w]) => sum + w * facets[k], 0);
  let renderedSim = null;
  if (a.rendered && b.rendered) {
    const pearsonish = (x, y) => cosine(x, y);
    renderedSim = 0.6 * pearsonish(a.rendered.energy, b.rendered.energy) + 0.4 * pearsonish(a.rendered.lit, b.rendered.lit);
    composition = 0.85 * composition + 0.15 * renderedSim;
  }
  const cast = jaccard(a.cast.emoji, b.cast.emoji);
  const shared = Object.entries(facets).filter(([, v]) => v >= 0.75).map(([k]) => k);
  return {
    composition: round(composition),
    cast: round(cast),
    rendered: renderedSim === null ? null : round(renderedSim),
    facets: Object.fromEntries(Object.entries(facets).map(([k, v]) => [k, round(v)])),
    shared,
  };
}

/**
 * Compare a fingerprint against a corpus ([{ id, fingerprint }]). Returns the nearest neighbours, the verdict
 * (`distinct`, `similar` or `duplicate`) and, for the closest one, which facets are shared and which differ.
 */
export function diversityReport(fingerprint, corpus, { top = 3, thresholds = DIVERSITY, excludeId = null } = {}) {
  const ranked = corpus
    .filter((c) => c.id !== excludeId)
    .map((c) => ({ id: c.id, ...compareFingerprints(fingerprint, c.fingerprint) }))
    .sort((x, y) => y.composition - x.composition || String(x.id).localeCompare(String(y.id)));
  const nearest = ranked.slice(0, top);
  const max = nearest[0]?.composition ?? 0;
  const verdict = max >= thresholds.duplicate ? 'duplicate' : max >= thresholds.similar ? 'similar' : 'distinct';
  const advice = [];
  if (verdict !== 'distinct') {
    const n = nearest[0];
    advice.push(`Closest to \`${n.id}\` (${n.composition}); shared facets: ${n.shared.join(', ') || 'none individually above 0.75'}.`);
    if (n.cast >= 0.5) advice.push('It also uses much of the same cast: change the underlying behaviour, not only the glyphs.');
    advice.push('Change the composition strategy in the shared facets (behaviour, spatial layout, pacing or sound identity); different values in the same structure do not count.');
  }
  return { verdict, maxSimilarity: max, nearest, thresholds, advice };
}

/**
 * Collection habits: what a set of recipes (a catalogue, or a batch generated in one session) keeps repeating. The
 * identity audit's clusters were collection-level: each recipe was valid on its own, but most of them peaked the same
 * way around an anchored hero inside a sparkle halo. Shared infrastructure the catalogue requires on purpose (bloom,
 * point lights, drag, depth layers) is not a habit. Calibrated: the 30 catalogue recipes show none; their
 * pre-identity-pass versions (git 002fa58) show four.
 */
export const HABITS = { archetypeShare: 0.3, anchoredHeroShare: 0.5, shapeShare: 0.85, soundFamilyShare: 0.6, climaxSpread: 0.08 };

export function collectionReport(entries, { thresholds = DIVERSITY, habits = HABITS } = {}) {
  const n = entries.length;
  const pairs = [];
  for (let i = 0; i < n; i++) {
    for (let j = i + 1; j < n; j++) {
      const sim = compareFingerprints(entries[i].fingerprint, entries[j].fingerprint).composition;
      pairs.push({ a: entries[i].id, b: entries[j].id, composition: sim });
    }
  }
  pairs.sort((x, y) => y.composition - x.composition);
  const share = (pred) => (n ? entries.filter((e) => pred(e.fingerprint)).length / n : 0);
  const found = [];
  const add = (id, value, message) => found.push({ id, share: round(value, 2), message });
  const archetypeIds = [...new Set(entries.flatMap((e) => e.fingerprint.archetypes.map((a) => a.id)))].sort();
  const archetypes = {};
  for (const id of archetypeIds) {
    archetypes[id] = round(share((f) => f.archetypes.some((a) => a.id === id)), 2);
    if (archetypes[id] >= habits.archetypeShare) add(`archetype:${id}`, archetypes[id], `${Math.round(archetypes[id] * 100)}% of the set share the \`${id}\` anti-pattern.`);
  }
  if (n >= 3) {
    const anchored = share((f) => f.facets.motion.includes('hero:anchored'));
    if (anchored >= habits.anchoredHeroShare) add('anchored-hero', anchored, `${Math.round(anchored * 100)}% of the set keep the hero where it starts.`);
    const presence = {};
    for (const e of entries) for (const k of Object.keys(e.fingerprint.facets.vocabulary.shapes)) presence[k] = (presence[k] ?? 0) + 1;
    for (const [k, v] of Object.entries(presence)) if (v / n >= habits.shapeShare) add(`shape:${k}`, v / n, `\`${k}\` particles appear in ${Math.round((v / n) * 100)}% of the set.`);
    const fam = {};
    for (const e of entries) for (const t of e.fingerprint.facets.audio.filter((x) => x.startsWith('family:'))) fam[t] = (fam[t] ?? 0) + 1;
    for (const [k, v] of Object.entries(fam)) if (v / n >= habits.soundFamilyShare) add(`sound:${k.slice(7)}`, v / n, `${Math.round((v / n) * 100)}% of the set use the ${k.slice(7)} sound family.`);
    const climaxes = entries.map((e) => e.fingerprint.facets.temporal.climax);
    const mean = climaxes.reduce((a, b) => a + b, 0) / n;
    const sd = Math.sqrt(climaxes.reduce((a, b) => a + (b - mean) ** 2, 0) / n);
    if (sd < habits.climaxSpread) add('same-climax-timing', sd, `Every show peaks at about ${Math.round(mean * 100)}% of its length (spread ${round(sd)}).`);
  }
  return {
    size: n,
    maxPair: pairs[0] ?? null,
    meanSimilarity: pairs.length ? round(pairs.reduce((a, p) => a + p.composition, 0) / pairs.length) : null,
    duplicates: pairs.filter((p) => p.composition >= thresholds.duplicate),
    similar: pairs.filter((p) => p.composition >= thresholds.similar && p.composition < thresholds.duplicate),
    archetypes,
    habits: found,
  };
}
