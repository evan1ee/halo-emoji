// Semantic validation of a schema 5 Halo Emoji recipe against the Capability Registry.
//
// The JSON Schema checks structure; this checks meaning: every name resolves to a registered capability, references
// resolve, and the comfort/variation bounds hold. It is the reference for rules S1-S22: the runtime, which is the Swift reader
// on every platform (`EffectRecipeV5.problems`), refuses the same recipes for the same rules at the same paths. Both read
// spec/conformance/expressive/scene-rules.json. Only S12, S13 and mistakes in a template nobody plays are left to authoring.
// Pure: no I/O.

import { expandTemplates } from './templates.mjs';
import { eventGraph } from './events.mjs';

/** @typedef {{ rule: string, path: string, message: string }} Problem */

const CONTINUOUS_HAPTICS = new Set(['swell', 'pulse', 'rumble', 'ramp']);
const GRAPHEME_SEGMENTER = new Intl.Segmenter('en', { granularity: 'grapheme' });
// A flag pair, a keycap, a character shown as emoji by default, or a pictograph asked to be (VS16 or ZWJ).
// Mirrors `EmojiLibrary.isSingleNativeEmoji`: a bare text symbol such as ★ or ❤ is lettering, not emoji.
const EMOJI_PATTERN = /^[\u{1F1E6}-\u{1F1FF}]{2}$|^[#*0-9]\uFE0F?\u20E3$|\p{Emoji_Presentation}/u;
const VARIABLE_EMOJI = /(?![#*0-9])\p{Emoji}/u;

/** Returns true iff `value` is a single extended grapheme cluster representing a native emoji. */
export function isSingleNativeEmoji(value) {
  if (typeof value !== 'string' || value.length === 0) return false;
  const segments = [...GRAPHEME_SEGMENTER.segment(value)];
  if (segments.length !== 1) return false;
  return EMOJI_PATTERN.test(value) || (/[\uFE0F\u200D]/.test(value) && VARIABLE_EMOJI.test(value));
}

const PAIR_ACTIONS = new Set(['interaction.relation.face-each-other', 'interaction.relation.group']);
const GROUP_ACTIONS = new Set(['interaction.action.hug', 'interaction.move.approach', 'interaction.relation.attract', 'interaction.relation.repel']);

/** Interactions with a hand-over, which needs some time on both sides of it. Mirrors `InteractionActionKind.phase`. */
const HANDOVERS = new Set(['absorb', 'merge', 'split', 'shield', 'carry', 'throw'].map((k) => `interaction.action.${k}`));

/** The cast an action cannot do without (S19), or null. Mirrors `InteractionSolver.missingCast`. */
export function missingCast(act) {
  const listed = (act.actors ?? []).length;
  const pair = act.actor && act.target && act.actor !== act.target;
  switch (act.kind) {
    case 'interaction.action.absorb': case 'interaction.action.shield': return pair ? null : 'an `actor` and another character as `target`';
    case 'interaction.action.carry': case 'interaction.action.throw': return pair && act.to ? null : 'an `actor`, another character as `target`, and a place to take it, `to`';
    case 'interaction.action.merge': return listed >= 2 && act.target && !act.actors.includes(act.target) ? null : 'two or more `actors` and what they become, another character as `target`';
    case 'interaction.action.split': return listed >= 2 && act.actor && !act.actors.includes(act.actor) ? null : 'an `actor` and the two or more other characters it becomes, `actors`';
    default:
  }
  if (PAIR_ACTIONS.has(act.kind)) return listed >= 2 ? null : 'two or more `actors`';
  if (act.actor || (GROUP_ACTIONS.has(act.kind) && listed >= 2) || (act.kind === 'interaction.force.impulse' && listed)) return null;
  if (GROUP_ACTIONS.has(act.kind)) return 'an `actor` or two `actors`';
  return act.kind === 'interaction.force.impulse' ? 'an `actor` or `actors`' : 'an `actor`';
}

const STAGE_WIDE = new Set(['sky', 'tint', 'dissolve', 'grade', 'bloom']);
/** The places each grown shape reads, so an anchor on another one is refused. Mirrors `EffectRecipeV5.anchorKeys`. */
const SHAPE_PLACES = { branch: ['from', 'to'], helix: ['from', 'to'], fragments: ['at'], ring: ['at'], morph: [], bloom: ['at'], unfold: ['at'] };
/** The fields only blades read, by shape. Mirrors `ShapeGrowthModule.Block.bladeProblems`. */
const BLADES = ['blade', 'count', 'whorls', 'open', 'stagger', 'tilt', 'angle', 'mirror', 'flap', 'flapRate'];
const BLADE_FIELDS = { bloom: BLADES.filter((k) => k !== 'mirror'), unfold: BLADES.filter((k) => !['whorls', 'tilt'].includes(k)) };
const isAnchor = (place) => !!place && !Array.isArray(place);

const capturing = (field) => (field?.attractors ?? []).some((a) => a.capture > 0);

const MAXIMUM_GENERATIONS = 3, MAXIMUM_FAMILY = 2000;
const generations = (sub) => 1 + Math.max(0, ...(sub.subEmitters ?? []).map(generations));
const bounds = (span, fallback) => { const v = span ?? fallback; return Array.isArray(v) ? [Math.min(...v), Math.max(...v)] : [v, v]; };

/** How many particles a layer and its generations have, at the busiest moment and altogether. Mirrors `EffectRecipeV5.familySize`. */
export function familySize(layer) {
  const [from, to] = bounds(layer.timing.delay, 0), [shortest, longest] = bounds(layer.timing.life, 0);
  const waves = [{ count: Math.floor(layer.count), from, to, shortest, longest }];
  const add = (subs, parent) => (subs ?? []).forEach((sub) => {
    let bursts = sub.count, start = parent.from, stop = parent.to + parent.longest;
    if (sub.trigger === 'onDeath') start += parent.shortest;
    else if (sub.trigger === 'pathHead') bursts = Math.max(2, sub.count);
    else if (sub.trigger === 'onInterval') {
      const step = Math.max(0.03, sub.interval ?? 0.12);
      start += step;
      bursts *= Math.max(0, Math.min(24, Math.floor(parent.longest / step - 1e-9)));
      stop = Math.max(start, stop);
    }
    const [short, long] = bounds(sub.life, [0.25, 0.55]);
    const wave = { count: parent.count * bursts, from: start, to: stop, shortest: short, longest: long };
    waves.push(wave);
    add(sub.subEmitters, wave);
  });
  add(layer.subEmitters, waves[0]);
  const live = (t) => waves.reduce((sum, w) => sum + (w.to - w.from < 1e-9 ? (t >= w.from && t <= w.from + w.longest ? w.count : 0)
    : w.count * Math.max(0, Math.min(t, w.to) - Math.max(t - w.longest, w.from)) / (w.to - w.from)), 0);
  const busiest = Math.max(...waves.flatMap((w) => [w.from, w.to, w.from + w.longest, w.to + w.longest]).map(live));
  return { live: Math.ceil(busiest), total: waves.reduce((sum, w) => sum + w.count, 0) };
}

export function indexRegistry(registry) {
  const byId = new Map(registry.capabilities.map((c) => [c.id, c]));
  return { registry, byId, limits: registry.limits };
}

/**
 * @returns {{ problems: Problem[], capabilities: string[], playable: Record<string, boolean>, estimatedEnd: number }}
 */
export function validateSemantics(source, index) {
  const { byId, limits } = index;
  // The rules below read the show as it will play: templates expanded, each expanded item reported at its place in its template.
  const { recipe, origin, problems } = expandTemplates(source);
  const at = (item, path) => origin.get(item) ?? path;
  const used = new Set();
  const report = (rule, path, message) => problems.push({ rule, path, message });
  const need = (id, path, what) => {
    if (byId.has(id)) used.add(id);
    else report('S1', path, `unknown ${what} \`${id.split('.').slice(1).join('.')}\``);
  };

  // Labels: acts and beats share one namespace; named curves another.
  const acts = new Map((recipe.timeline?.acts ?? []).map((a) => [a.id, a]));
  const beats = new Map((recipe.timeline?.beats ?? []).map((b) => [b.id, b]));
  for (const [id, a] of acts) if (a.end < a.start) report('S4', `/timeline/acts/${id}`, 'act ends before it starts');
  for (const id of beats.keys()) if (acts.has(id)) report('S4', `/timeline/beats/${id}`, `beat and act share the label \`${id}\``);
  if (recipe.timeline?.acts?.length) used.add('timeline.acts');
  if (recipe.timeline?.beats?.length) used.add('timeline.beats');
  if (recipe.timeline?.remap?.length) used.add('timeline.remap');
  if (recipe.timeline?.tempo) used.add('timeline.tempo');
  // A pass registers its `radius` and a ring its `size`; no other shape has a curve to share.
  const named = new Set([
    ...(recipe.visual?.shapes ?? []).filter((s) => s.shape === 'ring').map((s) => s.name).filter(Boolean),
    ...(recipe.visual?.passes ?? []).map((p) => p.name).filter(Boolean),
  ]);

  const resolve = (ref) => {
    if (typeof ref === 'number') return ref;
    if (ref && 'at' in ref) {
      const b = beats.get(ref.at) ?? (acts.has(ref.at) ? { t: acts.get(ref.at).start } : undefined);
      return b ? b.t + (ref.offset ?? 0) : 0;
    }
    if (ref && 'act' in ref) {
      const a = acts.get(ref.act);
      return a ? a.start + (a.end - a.start) * (ref.u ?? 0) : 0;
    }
    if (ref && 'on' in ref) {
      return eventTimes.get(ref.on) !== undefined ? eventTimes.get(ref.on) + (ref.offset ?? 0) : 0;
    }
    return 0;
  };
  const checkRef = (ref, path) => {
    if (ref === undefined || typeof ref === 'number') return;
    if ('on' in ref) {
      if (!knownEvents.has(ref.on)) report('S20', path, `references unknown interaction event \`${ref.on}\``);
      return;
    }
    const label = ref.at ?? ref.act;
    const known = 'at' in ref ? beats.has(label) || acts.has(label) : acts.has(label);
    if (!known) report('S3', path, `names unknown label \`${label}\``);
  };
  const checkParam = (param, path) => {
    if (param === undefined || typeof param === 'number') return;
    if ('ref' in param) {
      if (!named.has(param.ref)) report('S3', path, `refs unknown curve \`${param.ref}\``);
      return;
    }
    used.add('timeline.curves');
    param.curve.forEach((row, i) => checkRef(row[0], `${path}/curve/${i}`));
  };
  const hi = (span) => (Array.isArray(span) ? Math.max(...span) : span ?? 0);

  const isV5 = recipe.schema === 5 || recipe.format === 'halo-emoji.recipe';
  const graph = isV5 ? eventGraph(recipe) : { events: new Set(), world: new Set(), duplicates: [], loops: [] };
  const knownEvents = graph.events;
  const eventTimes = new Map();
  for (const { event, path } of graph.duplicates) report('S20', path, `event \`${event}\` is announced twice`);
  for (const { event, path } of graph.loops) report('S20', path.startsWith('/actions/') ? '/actions' : path, `cyclic event dependency: \`${event}\` waits for itself`);

  const forceFields = new Set((recipe.visual?.forceFields ?? []).map((f) => f.id));
  const colliders = new Set((recipe.visual?.colliders ?? []).map((c) => c.id));
  const masks = new Set((recipe.visual?.masks ?? []).map((m) => m.id));
  const checkMask = (block, path) => {
    if (block?.mask === undefined) return;
    used.add('visual.masks');
    if (!masks.has(block.mask)) report('S3', `${path}/mask`, `names unknown mask \`${block.mask}\``);
  };
  const checkCollides = (block, path) => {
    if (!block?.collides) return;
    used.add('visual.colliders');
    for (const id of block.collides) if (!colliders.has(id)) report('S3', `${path}/collides`, `names unknown collider \`${id}\``);
  };
  const characterIDs = new Set((recipe.characters ?? []).map((c) => c.id));
  const checkAnchor = (anchor, path) => {
    if (!anchor || Array.isArray(anchor)) return;
    if ('character' in anchor && !characterIDs.has(anchor.character)) report('S19', path, `unknown character \`${anchor.character}\``);
    if (anchor.part !== undefined) need('emoji.parts', `${path}/part`, 'emoji capability');
    if ('event' in anchor && !knownEvents.has(anchor.event)) report('S20', path, `unknown event \`${anchor.event}\``);
  };

  let estimatedEnd = 0;
  const end = (t) => { if (Number.isFinite(t)) estimatedEnd = Math.max(estimatedEnd, t); };

  // Layers attached to characters and events (`visual.layerAnchors`). Mirrors `LayerAnchorSpec.problems`.
  const checkLayerAnchors = (layer, path, kind, elsewhere) => {
    const named = (anchor) => !!anchor && !Array.isArray(anchor);
    const { at: home, follow } = layer.emitter;
    const motion = layer.motion ?? {};
    const from = named(home), to = named(motion.to);
    if (!from && !to && !follow) return;
    used.add('visual.layerAnchors');
    const refuse = (field, message) => report('S5', `${path}/${field}`, message);
    if (elsewhere) {
      refuse(to && !from ? 'motion/to' : 'emitter/at', 'only `visual.layers` can be attached to a character or an event; use a layer, with a `forceField` if it needs one');
      return;
    }
    if (from) {
      checkAnchor(home, `${path}/emitter/at`);
      if (kind === 'stroke') refuse('emitter/at', 'a `stroke` is drawn at its `points`, not at its emitter');
      if (layer.beam?.lit) refuse('emitter/at', 'a `lit` beam lights dust from a fixed place');
      if (motion.center) refuse('emitter/at', '`figureEight.center` already says where the particles are');
    }
    if (to) checkAnchor(motion.to, `${path}/motion/to`);
    if (follow) {
      if (!from || !('character' in home)) refuse('emitter/follow', 'only a character can be followed');
      if (['spring', 'homing', 'bezier', 'bounce'].includes(motion.type)) refuse('emitter/follow', 'this motion names a place on the stage, so it cannot move with a character');
      if (motion.glide) refuse('emitter/follow', 'a gliding plate falls through the air, not with a character');
      if (kind === 'bolt') refuse('emitter/follow', 'a `bolt` keeps the path it struck');
      if (layer.forceField !== undefined) refuse('emitter/follow', 'a force field carries these particles; anchor the field instead');
    }
    if (to && layer.forceField !== undefined) refuse('motion/to', 'a force field carries these particles, so they cannot be drawn to a target');
  };

  const checkLayer = (layer, path, { interaction = false, carried = false, carriedBy } = {}) => {
    const [kind, variant] = layer.shape.split('.');
    const shapeId = variant ? `shape.${kind}.${variant}` : `shape.${kind}`;
    need(shapeId, `${path}/shape`, 'shape');
    const base = byId.get(`shape.${kind}`);
    if (base && !base.layers.includes(layer.layer)) {
      report('S2', `${path}/layer`, `\`${kind}\` is not drawn on the \`${layer.layer}\` layer (drawn on: ${base.layers.join(', ')})`);
    }
    if (layer.material) need(`material.${layer.material}`, `${path}/material`, 'material');
    const emitter = layer.emitter.type;
    if (emitter === 'touch' && !interaction) report('S5', `${path}/emitter`, '`touch` emitters are only valid in interaction layers');
    if (emitter !== 'point' && emitter !== 'touch' && (kind === 'beam' || layer.motion?.type === 'orbit')) {
      report('S5', `${path}/emitter`, `\`${kind === 'beam' ? 'beam' : 'orbit'}\` needs a point emitter`);
    }
    const v = layer.velocity ?? {};
    if (emitter === 'area' && (v.speed !== undefined || v.angle !== undefined)) report('S5', `${path}/velocity`, 'area emitters take velocity `x`/`y`, not `speed`/`angle`');
    if (emitter !== 'area' && (v.x !== undefined || v.y !== undefined)) report('S5', `${path}/velocity`, 'point and touch emitters take `speed`/`angle`, not `x`/`y`');
    if (kind === 'stroke' && !layer.stroke) report('S5', path, '`stroke` needs `stroke.points`');
    if (kind !== 'stroke' && layer.stroke) report('S5', `${path}/stroke`, '`stroke` block on a non-stroke shape');
    if (kind !== 'beam' && layer.beam) report('S5', `${path}/beam`, '`beam` block on a non-beam shape');
    if (kind !== 'emblem' && layer.entrance) report('S5', `${path}/entrance`, '`entrance` is only for emblems');
    if (kind === 'emblem' && !variant) report('S5', `${path}/shape`, '`emblem` needs a variant (e.g. `emblem.crown`)');
    if (isV5 && kind === 'emblem') report('S18', `${path}/shape`, 'deprecated `shape.emblem.*` clip-art is forbidden in Halo Emoji schema 5 recipes (ADR-0030)');
    if (kind === 'glyph' && !(recipe.visual?.glyphs ?? []).length && !(layer.glyphs ?? []).length) {
      report('S5', path, '`glyph` shape without `visual.glyphs` or the layer\'s own `glyphs`');
    }
    if (layer.glyphs !== undefined) {
      need('emoji.particle-glyphs', `${path}/glyphs`, 'emoji capability');
      if (kind !== 'glyph') report('S5', `${path}/glyphs`, '`glyphs` is only for `glyph` layers');
      layer.glyphs.forEach((g, gi) => {
        if (!isSingleNativeEmoji(g)) report('S18', `${path}/glyphs/${gi}`, `\`${g}\` is not a single native emoji`);
      });
    }
    if (layer.motion) need(`motion.${layer.motion.type === 'orbit' ? 'orbit' : layer.motion.type}`, `${path}/motion`, 'motion');
    for (const m of Object.keys(layer.modifiers ?? {})) used.add(`modifier.${m}`);
    if (interaction && layer.modifiers?.depth !== undefined) report('S5', `${path}/modifiers/depth`, '`depth` is for stage layers, not interaction layers');
    if (layer.timing.start !== undefined) checkRef(layer.timing.start, `${path}/timing/start`);
    const layerEnd = resolve(layer.timing.start ?? 0) + hi(layer.timing.delay) + hi(layer.timing.life);
    if (!interaction) end(layerEnd);
    if (layer.forceField !== undefined) {
      if (!forceFields.has(layer.forceField)) report('S3', `${path}/forceField`, `names unknown force field \`${layer.forceField}\``);
      if (interaction) report('S5', `${path}/forceField`, 'interaction layers are not carried by force fields');
    }
    if (isV5 && carried) {
      // The block bakes these particles' paths, so a second source of motion would have no effect.
      if (layer.motion && layer.motion.type !== 'ballistic') report('S5', `${path}/motion`, `these particles are carried by the block, so \`${layer.motion.type}\` cannot move them`);
      if (layer.forceField !== undefined) report('S5', `${path}/forceField`, 'these particles are carried by the block\'s own forces');
    }
    checkLayerAnchors(layer, path, kind, interaction || carried);
    checkMask(layer, path);
    checkCollides(layer, path);
    if (interaction && layer.mask !== undefined) report('S5', `${path}/mask`, 'interaction layers are drawn over everything, uncut');
    if (layer.collides) {
      const refuse = (message) => report('S5', `${path}/collides`, message);
      if (interaction || carried) refuse('only `visual.layers` can meet a collider');
      if (layer.emitter.follow) refuse('particles that follow a character cannot also be stopped');
      if (layer.forceField === undefined && ((layer.motion && layer.motion.type !== 'ballistic'))) refuse(`\`${layer.motion.type}\` keeps to its own path; use plain flight or a \`forceField\``);
      if (layer.modifiers?.sway !== undefined || layer.modifiers?.bob !== undefined) refuse('`sway` and `bob` would carry it through the collider');
      if (['stroke', 'beam', 'bolt', 'ray', 'ribbon', 'arc'].includes(kind)) refuse(`a \`${kind}\` does not fly`);
    }
    if (layer.motion?.emits) {
      used.add('timeline.events');
      if (interaction || carried || layer.forceField !== undefined) report('S5', `${path}/motion/emits`, 'a landing is only noticed on a stage layer that no force field carries');
    }
    const field = carriedBy ?? (recipe.visual?.forceFields ?? []).find((f) => f.id === layer.forceField);
    const captures = capturing(field);
    const checkChildren = (subs, at, parent, parentEnd) => (subs ?? []).forEach((sub, i) => {
      const p = `${at}/subEmitters/${i}`;
      used.add('visual.subEmitters');
      need(`shape.${sub.shape}`, `${p}/shape`, 'shape');
      const target = sub.layer ?? parent?.layer ?? layer.layer;
      const child = byId.get(`shape.${sub.shape.split('.')[0]}`);
      if (child && !child.layers?.includes(target)) report('S2', `${p}/layer`, `\`${sub.shape}\` is not drawn on the \`${target}\` layer`);
      if (sub.shape.includes('.')) report('S5', `${p}/shape`, 'sub-emitters take a plain shape, not a variant');
      if (sub.material) need(`material.${sub.material}`, `${p}/material`, 'material');
      checkCollides(sub, p);
      const lands = parent ? parent.collides : layer.collides || (layer.motion?.type === 'bounce' && layer.forceField === undefined);
      if (sub.trigger === 'onBounce' && !lands) {
        report('S5', `${p}/trigger`, '`onBounce` needs a layer that bounces and is not carried by a force field, or one with `collides`');
      }
      const taken = parent ? capturing((recipe.visual?.forceFields ?? []).find((f) => f.id === parent.forceField)) : captures;
      if (sub.trigger === 'onCapture' && !taken) report('S5', `${p}/trigger`, '`onCapture` needs a field with an attractor that has `capture`');
      if (sub.trigger === 'pathHead' && (parent || kind !== 'stroke')) report('S5', `${p}/trigger`, '`pathHead` needs a `stroke` layer');
      if (sub.curves || sub.glyphs || sub.forceField !== undefined || sub.subEmitters?.length) used.add('visual.generations');
      if (sub.forceField !== undefined && !forceFields.has(sub.forceField)) report('S3', `${p}/forceField`, `names unknown force field \`${sub.forceField}\``);
      if (sub.glyphs) {
        need('emoji.particle-glyphs', `${p}/glyphs`, 'emoji capability');
        if (sub.shape !== 'glyph') report('S5', `${p}/glyphs`, '`glyphs` is only for `glyph` children');
        sub.glyphs.forEach((g, gi) => { if (!isSingleNativeEmoji(g)) report('S18', `${p}/glyphs/${gi}`, `\`${g}\` is not a single native emoji`); });
      }
      if (sub.curves?.emissionRate) report('S5', `${p}/curves/emissionRate`, 'the trigger decides when children are born');
      if (interaction) { report('S5', p, 'sub-emitters are for stage layers, not interaction layers'); return; }
      const childEnd = parentEnd + hi(sub.life ?? 0.55);
      end(childEnd);
      checkChildren(sub.subEmitters, p, { ...sub, layer: target }, childEnd);
    });
    checkChildren(layer.subEmitters, path, undefined, layerEnd);
    const depth = Math.max(0, ...(layer.subEmitters ?? []).map(generations));
    if (depth > 1) {
      if (depth > MAXIMUM_GENERATIONS) report('S22', `${path}/subEmitters`, `at most ${MAXIMUM_GENERATIONS} generations follow a layer`);
      const size = familySize(layer), most = limits.budget.peakParticles;
      if (size.live > most) report('S22', `${path}/subEmitters`, `about ${size.live} particles of this layer and its generations live at once, above the limit of ${most}`);
      if (size.total > MAXIMUM_FAMILY) report('S22', `${path}/subEmitters`, `this layer and its generations are ${size.total} particles, above the limit of ${MAXIMUM_FAMILY}`);
    }
  };

  if (recipe.stage?.space) need(`audio.space.${recipe.stage.space}`, '/stage/space', 'acoustic space');
  if (recipe.stage?.backdrop) used.add('wash.backdrop');
  if (recipe.visual?.text) {
    used.add('text.formation');
    if (!isV5 && recipe.visual.text.profile === undefined) {
      report('S1', '/visual/text', '`text` needs a `profile`');
    }
  }

  // Halo Emoji Schema 5 blocks: characters (S18), expressions/actions/fx (S19), event DAG (S20).
  if (isV5) {
    (recipe.visual?.glyphs ?? []).forEach((g, gi) => {
      if (!isSingleNativeEmoji(g)) report('S18', `/visual/glyphs/${gi}`, `\`${g}\` is not a single native emoji`);
    });
    if (!(recipe.characters?.length || recipe.fx?.length || recipe.visual)) {
      report('S18', '/', 'schema 5 recipe must define at least one of `characters`, `fx`, or `visual`');
    }
    // Event times, so S12 catches chains that run past the cap. Only running the show tells when something lands, is
    // consumed or is reached, so those events count as late as they can be: the end of their layer or pass.
    const setIf = (k, v) => { if (eventTimes.get(k) === v) return false; eventTimes.set(k, v); return true; };
    const ready = (...refs) => refs.every((ref) => !(ref && typeof ref === 'object' && 'on' in ref && !eventTimes.has(ref.on)));
    const familyEnd = (l) => {
      const children = (subs) => Math.max(0, ...(subs ?? []).map((s) => hi(s.life ?? 0.55) + children(s.subEmitters)));
      return resolve(l.timing.start ?? 0) + hi(l.timing.delay) + hi(l.timing.life) + children(l.subEmitters);
    };
    const usesField = (block, id) => block.forceField === id || (block.subEmitters ?? []).some((s) => usesField(s, id));
    const lastKey = (param) => (param?.curve ? Math.max(...param.curve.map((row) => resolve(row[0]))) : 0);
    const visual = recipe.visual ?? {};
    for (let pass = 0; pass < 9; pass++) {
      let changed = false;
      const set = (k, v) => { if (k) changed = setIf(k, v) || changed; };
      for (const act of recipe.actions ?? []) {
        if (!ready(act.start)) continue;
        const tStart = resolve(act.start);
        const tEnd = Math.min(tStart + act.duration, limits.maxDurationSeconds);
        // `emits` and `.peak` fire at the same phase (InteractionSolver.solve).
        const phase = act.emitsAt ?? 0.5;
        const tPeak = tStart + (tEnd - tStart) * (HANDOVERS.has(act.kind) ? Math.min(Math.max(phase, 0.1), 0.9) : phase);
        if (act.id) {
          set(`${act.id}.start`, tStart);
          set(`${act.id}.peak`, tPeak);
          set(`${act.id}.end`, tEnd);
        }
        set(act.emits, tPeak);
      }
      for (const key of (recipe.characters ?? []).flatMap((c) => c.keyframes ?? [])) if (key.emits && ready(key.t)) set(key.emits, resolve(key.t));
      for (const fx of recipe.fx ?? []) if (fx.emits && ready(fx.start)) set(fx.emits, resolve(fx.start) + fx.duration * (fx.emitsAt ?? 0));
      for (const l of visual.layers ?? []) if (l.motion?.emits && ready(l.timing.start)) set(l.motion.emits, resolve(l.timing.start ?? 0) + hi(l.timing.delay) + hi(l.timing.life));
      const taken = (forces, late) => (forces?.attractors ?? []).forEach((a) => set(a.emits, late));
      for (const f of visual.forceFields ?? []) {
        const users = (visual.layers ?? []).filter((l) => usesField(l, f.id));
        if (ready(...users.map((l) => l.timing.start))) taken(f, Math.max(0, ...users.map(familyEnd)));
      }
      const meets = (block, id) => (block.collides ?? []).includes(id) || (block.subEmitters ?? []).some((s) => meets(s, id));
      for (const c of visual.colliders ?? []) {
        const layers = (visual.layers ?? []).filter((l) => meets(l, c.id)), liquids = (visual.liquids ?? []).filter((l) => meets(l, c.id));
        if (!ready(...layers.map((l) => l.timing.start), ...liquids.flatMap((l) => [l.start, l.blobs?.start]))) continue;
        set(c.emits, Math.max(0, ...layers.map(familyEnd), ...liquids.map((l) => resolve(l.blobs?.start ?? l.start ?? 0) + (l.blobs?.over ?? 0) + (l.blobs?.life ?? 2))));
      }
      for (const f of visual.fields ?? []) if (ready(f.layer?.timing.start)) taken(f, familyEnd(f.layer));
      for (const e of visual.environment ?? []) if (e.layer && ready(e.layer.timing.start)) taken(e.then, familyEnd(e.layer));
      for (const s of visual.shapes ?? []) if (ready(s.delay, s.release)) taken(s.then, Math.max(resolve(s.delay ?? 0), resolve(s.release ?? 0)) + (s.life ?? 0));
      for (const p of visual.passes ?? []) {
        if (!p.emits || !ready(p.start, p.end)) continue;
        const late = p.end !== undefined ? resolve(p.end) : Math.max(lastKey(p.radius), lastKey(p.strength));
        for (const ch of recipe.characters ?? []) set(`${p.emits}.${ch.id}`, late);
      }
      if (!changed) break;
    }

    const characters = new Map();
    (recipe.characters ?? []).forEach((ch, i) => {
      const p = at(ch, `/characters/${i}`);
      need('emoji.character', p, 'emoji capability');
      if (characters.has(ch.id)) report('S18', `${p}/id`, `duplicate character id \`${ch.id}\``);
      else characters.set(ch.id, ch);
      if (!isSingleNativeEmoji(ch.emoji)) report('S18', `${p}/emoji`, `\`${ch.emoji}\` is not a single native emoji grapheme cluster`);
      if (ch.start !== undefined) checkRef(ch.start, `${p}/start`);
      if (ch.path === 'smooth') need('emoji.smooth-path', `${p}/path`, 'emoji capability');
      if (ch.ghost) need('emoji.ghost', `${p}/ghost`, 'emoji capability');
      if (ch.shadow) need('emoji.shadow', `${p}/shadow`, 'emoji capability');
      if (ch.jiggle !== undefined) need('emoji.jiggle', `${p}/jiggle`, 'emoji capability');
      if (ch.contact !== undefined) need('emoji.contact', `${p}/contact`, 'emoji capability');
      checkMask(ch, p);
      // A depth is for a camera that moves by it, or one that focuses by it.
      const rig = recipe.stage?.camera ?? {}, focuses = rig.focus !== undefined || rig.aperture !== undefined;
      if (ch.depth !== undefined) used.add(focuses && rig.depth === undefined ? 'stage.focus' : 'stage.camera-depth');
      const chStart = resolve(ch.start ?? 0);
      if (ch.duration !== undefined) end(chStart + ch.duration);
      if (ch.keyframes?.length) {
        need('emoji.keyframes', `${p}/keyframes`, 'emoji capability');
        ch.keyframes.forEach((kf, ki) => {
          const kp = `${p}/keyframes/${ki}`;
          checkRef(kf.t, `${kp}/t`);
          if (kf.emits) used.add('timeline.events');
          if (['skewX', 'skewY', 'tint', 'tintAmount', 'glow', 'glowColor', 'blur', 'wave', 'melt'].some((k) => kf[k] !== undefined)) {
            need('emoji.look', kp, 'emoji capability');
          }
          if (['bend', 'bulge', 'squash', 'squashAngle'].some((k) => kf[k] !== undefined)) need('emoji.flex', kp, 'emoji capability');
          if (kf.wobble !== undefined) need('emoji.wobble', `${kp}/wobble`, 'emoji capability');
          if (kf.swap === 'blend') need('emoji.glyph-blend', `${kp}/swap`, 'emoji capability');
          if (['elastic', 'bounce', 'anticipate', 'outExpo', 'inOutBack'].includes(kf.ease)) need('emoji.extended-ease', `${kp}/ease`, 'emoji capability');
          if (kf.emoji !== undefined) {
            need('emoji.glyph-swap', `${kp}/emoji`, 'emoji capability');
            if (!isSingleNativeEmoji(kf.emoji)) report('S18', `${kp}/emoji`, `\`${kf.emoji}\` is not a single native emoji grapheme cluster`);
          }
          end(resolve(kf.t));
        });
      }
    });

    // Expressions (S19).
    (recipe.expressions ?? []).forEach((ex, i) => {
      const p = at(ex, `/expressions/${i}`);
      if (!characters.has(ex.character)) report('S19', `${p}/character`, `unknown character \`${ex.character}\``);
      need(ex.expression, `${p}/expression`, 'expression');
      checkRef(ex.start, `${p}/start`);
      if (ex.glyphSwap !== undefined) {
        need('emoji.glyph-swap', `${p}/glyphSwap`, 'emoji capability');
        if (!isSingleNativeEmoji(ex.glyphSwap)) report('S18', `${p}/glyphSwap`, `\`${ex.glyphSwap}\` is not a single native emoji`);
      }
      if (ex.acting > 0) need('emoji.acting', `${p}/acting`, 'emoji capability');
      if (ex.overlayEmoji !== undefined) {
        need('emoji.overlay', `${p}/overlayEmoji`, 'emoji capability');
        if (!isSingleNativeEmoji(ex.overlayEmoji)) report('S18', `${p}/overlayEmoji`, `\`${ex.overlayEmoji}\` is not a single native emoji`);
      }
      end(resolve(ex.start) + ex.duration);
    });

    // Actions & event DAG (S19, S20).
    const eventProducer = new Map();
    const actionDeps = new Map();
    (recipe.actions ?? []).forEach((act, i) => {
      const p = at(act, `/actions/${i}`);
      need(act.kind, `${p}/kind`, 'interaction action');
      for (const refField of ['actor', 'target', 'from']) {
        if (act[refField] && !characters.has(act[refField])) report('S19', `${p}/${refField}`, `unknown character \`${act[refField]}\``);
      }
      (act.actors ?? []).forEach((cid, ci) => {
        if (!characters.has(cid)) report('S19', `${p}/actors/${ci}`, `unknown character \`${cid}\``);
      });
      const missing = missingCast(act);
      if (missing) report('S19', p, `\`${act.kind}\` needs ${missing}, or it moves nobody`);
      checkRef(act.start, `${p}/start`);
      const node = act.id ?? `#${i}`;
      if (act.id) {
        eventProducer.set(`${act.id}.start`, node);
        eventProducer.set(`${act.id}.peak`, node);
        eventProducer.set(`${act.id}.end`, node);
      }
      if (act.emits) eventProducer.set(act.emits, node);
      if (act.start && typeof act.start === 'object' && 'on' in act.start) {
        actionDeps.set(node, act.start.on);
      }
      end(resolve(act.start) + act.duration);
    });
    // How long a chain of actions may be (S20).
    for (const [startNode] of actionDeps) {
      const visiting = new Set([startNode]);
      let cur = startNode;
      let depth = 0;
      while (actionDeps.has(cur)) {
        const depEvent = actionDeps.get(cur);
        const producer = eventProducer.get(depEvent);
        if (!producer) break;
        if (visiting.has(producer)) break; // A loop: reported by the event graph.
        visiting.add(producer);
        cur = producer;
        if (++depth > 8) {
          report('S20', '/actions', `event dependency chain exceeds depth limit (8) at \`${depEvent}\``);
          break;
        }
      }
    }

    // FX presets (S19).
    (recipe.fx ?? []).forEach((fx, i) => {
      const p = at(fx, `/fx/${i}`);
      need(fx.fx, `${p}/fx`, 'FX preset');
      checkAnchor(fx.at, `${p}/at`);
      if (fx.target) checkAnchor(fx.target, `${p}/target`);
      checkRef(fx.start, `${p}/start`);
      checkMask(fx, p);
      if (fx.emits) used.add('timeline.events');
      end(resolve(fx.start) + fx.duration);
    });
  }

  const allForces = [...(recipe.visual?.fields ?? []), ...(recipe.visual?.forceFields ?? []), ...(recipe.visual?.shapes ?? []).map((s) => s.then), ...(recipe.visual?.environment ?? []).map((e) => e.then)];
  if (allForces.some((f) => (f?.attractors ?? []).some((a) => a.capture > 0))) used.add('visual.capture');
  for (const [key, forces] of [['fields', (b) => b], ['forceFields', (b) => b], ['shapes', (b) => b.then], ['environment', (b) => b.then]]) {
    (recipe.visual?.[key] ?? []).forEach((block, i) => (forces(block)?.attractors ?? []).forEach((a, ai) => {
      if (!a.emits) return;
      used.add('timeline.events');
      if (!(a.capture > 0)) report('S5', `/visual/${key}/${i}${['shapes', 'environment'].includes(key) ? '/then' : ''}/attractors/${ai}/emits`, '`emits` needs `capture`');
    }));
  }

  (recipe.visual?.layers ?? []).forEach((l, i) => checkLayer(l, at(l, `/visual/layers/${i}`)));
  (recipe.visual?.fields ?? []).forEach((f, i) => {
    used.add('module.field');
    checkLayer(f.layer, `/visual/fields/${i}/layer`, { carried: true, carriedBy: f });
    const k = f.layer.shape.split('.')[0];
    if (k === 'stroke' || k === 'beam' || (isV5 && k === 'bolt')) report('S5', `/visual/fields/${i}`, `a field cannot carry \`${k}\``);
  });
  (recipe.visual?.shapes ?? []).forEach((s, i) => {
    const p = at(s, `/visual/shapes/${i}`);
    need(`module.shapes.${s.shape}`, `${p}/shape`, 'shape operator');
    checkRef(s.delay, `${p}/delay`);
    checkRef(s.release, `${p}/release`);
    checkParam(s.size, `${p}/size`);
    checkParam(s.strength, `${p}/strength`);
    checkParam(s.open, `${p}/open`);
    checkMask(s, p);
    if (s.mask !== undefined && s.shape === 'ring') report('S5', `${p}/mask`, 'a `ring` is drawn by a pass, which cannot be cut');
    for (const key of BLADES) if (s[key] !== undefined && !BLADE_FIELDS[s.shape]?.includes(key)) report('S5', `${p}/${key}`, `\`${s.shape}\` does not use \`${key}\``);
    if (BLADE_FIELDS[s.shape] && (s.colors ?? []).length > 2) report('S5', `${p}/colors`, 'a blade shows two colours, at its hinge and at its tip');
    for (const key of ['at', 'from', 'to']) {
      if (!isAnchor(s[key])) continue;
      used.add('visual.sceneAnchors');
      checkAnchor(s[key], `${p}/${key}`);
      if (!(SHAPE_PLACES[s.shape] ?? []).includes(key)) report('S5', `${p}/${key}`, `\`${s.shape}\` does not use \`${key}\``);
    }
    if (s.shape === 'morph' && (!s.points || !s.target)) report('S5', p, '`morph` needs `points` and `target`');
    end(resolve(s.delay ?? 0) + (s.life ?? 0));
  });
  (recipe.visual?.environment ?? []).forEach((e, i) => {
    const p = `/visual/environment/${i}`;
    need(`module.environment.${e.kind}`, `${p}/kind`, 'environment kind');
    if (e.kind === 'accumulate' && !e.layer) report('S5', p, '`accumulate` needs a `layer`');
    if (e.layer) checkLayer(e.layer, `${p}/layer`, { carried: true, carriedBy: e.then ?? {} });
    checkRef(e.delay, `${p}/delay`);
    checkParam(e.strength, `${p}/strength`);
  });
  (recipe.visual?.passes ?? []).forEach((pass, i) => {
    const p = at(pass, `/visual/passes/${i}`);
    need(`pass.${pass.kind}`, `${p}/kind`, 'pass');
    checkRef(pass.start, `${p}/start`);
    checkRef(pass.end, `${p}/end`);
    checkParam(pass.radius, `${p}/radius`);
    checkParam(pass.strength, `${p}/strength`);
    if (isAnchor(pass.at)) {
      used.add('visual.sceneAnchors');
      checkAnchor(pass.at, `${p}/at`);
      if (STAGE_WIDE.has(pass.kind)) report('S5', `${p}/at`, `\`${pass.kind}\` covers the whole stage, so it has no centre`);
      if (['fog', 'shimmer'].includes(pass.kind) && !(typeof (pass.radius ?? 0) === 'object' || pass.radius > 0)) report('S5', `${p}/at`, `\`${pass.kind}\` without a \`radius\` covers the whole stage, so it has no centre`);
    }
    if (pass.emits) {
      used.add('timeline.events');
      if (STAGE_WIDE.has(pass.kind) || !(typeof (pass.radius ?? 0) === 'object' || pass.radius > 0)) report('S5', `${p}/emits`, 'only a pass with a `radius` can reach a character');
    }
    if (pass.end !== undefined) end(resolve(pass.end));
  });
  const washes = recipe.visual?.washes ?? {};
  for (const [key, cap] of [['vignettes', 'wash.vignette'], ['flashes', 'wash.flash'], ['shakes', 'wash.shake']]) {
    (washes[key] ?? []).forEach((w, i) => {
      used.add(cap);
      checkRef(w.t, `${at(w, `/visual/washes/${key}/${i}`)}/t`);
      end(resolve(w.t) + w.life);
    });
  }

  // Lights, force fields and camera (schema 5).
  (recipe.visual?.lights ?? []).forEach((light, i) => {
    const p = at(light, `/visual/lights/${i}`);
    used.add('visual.lights');
    checkAnchor(light.at, `${p}/at`);
    checkRef(light.start, `${p}/start`);
    checkRef(light.end, `${p}/end`);
    checkParam(light.intensity, `${p}/intensity`);
    checkParam(light.radius, `${p}/radius`);
    if (light.casts) used.add('visual.light-shadows');
    if (light.end !== undefined) end(resolve(light.end));
  });
  (recipe.visual?.forceFields ?? []).forEach((field, i, all) => {
    const p = `/visual/forceFields/${i}`;
    used.add('visual.forceFields');
    if (all.findIndex((f) => f.id === field.id) !== i) report('S3', `${p}/id`, `duplicate force field \`${field.id}\``);
    checkAnchor(field.anchor, `${p}/anchor`);
    checkParam(field.strength, `${p}/strength`);
  });
  for (const [key, param] of Object.entries(recipe.stage?.camera ?? {})) {
    used.add(key === 'depth' ? 'stage.camera-depth' : ['focus', 'aperture'].includes(key) ? 'stage.focus' : 'stage.camera');
    checkParam(param, `/stage/camera/${key}`);
  }

  // Colliders, masks and liquids (registry 24). Mirrors `checkScene` in EffectRecipeV5+Scene.swift.
  (recipe.visual?.colliders ?? []).forEach((c, i, all) => {
    const p = `/visual/colliders/${i}`;
    used.add('visual.colliders');
    if (all.findIndex((o) => o.id === c.id) !== i) report('S3', `${p}/id`, `duplicate collider \`${c.id}\``);
    checkAnchor(c.at, `${p}/at`);
    checkAnchor(c.to, `${p}/to`);
    checkParam(c.radius, `${p}/radius`);
    checkRef(c.start, `${p}/start`);
    checkRef(c.end, `${p}/end`);
    if (c.emits) used.add('timeline.events');
    if (c.kind === 'slope' && c.radius !== undefined) report('S5', `${p}/radius`, 'a `slope` is solid everywhere below its line');
    if (c.kind !== 'slope' && c.radius === undefined) report('S5', p, 'a `circle` and a `capsule` need a `radius`');
    if ((c.kind === 'capsule') !== (c.to !== undefined)) report('S5', `${p}/to`, 'a `capsule`, and only a capsule, has a second end');
    if (c.kind !== 'slope' && c.angle) report('S5', `${p}/angle`, 'only a `slope` is tilted');
  });
  (recipe.visual?.masks ?? []).forEach((m, i, all) => {
    const p = `/visual/masks/${i}`;
    used.add('visual.masks');
    if (all.findIndex((o) => o.id === m.id) !== i) report('S3', `${p}/id`, `duplicate mask \`${m.id}\``);
    checkAnchor(m.at, `${p}/at`);
    for (const key of ['radius', 'width', 'angle']) checkParam(m[key], `${p}/${key}`);
    checkRef(m.start, `${p}/start`);
    checkRef(m.end, `${p}/end`);
    if ((m.kind === 'path') !== (m.points !== undefined)) report('S5', `${p}/points`, 'a `path`, and only a path, has `points`');
    if ((m.kind === 'ring') !== (m.width !== undefined)) report('S5', `${p}/width`, 'a `ring`, and only a ring, has a `width`');
    if (m.angle !== undefined && ['circle', 'ring'].includes(m.kind)) report('S5', `${p}/angle`, `a \`${m.kind}\` looks the same at every angle`);
  });
  (recipe.visual?.liquids ?? []).forEach((l, i) => {
    const p = `/visual/liquids/${i}`;
    used.add('visual.liquid');
    checkMask(l, p);
    checkCollides(l, p);
    if (l.colors.length > 2) report('S5', `${p}/colors`, 'a liquid has two colours, its body and the light through its edge');
    if (!l.surface && !l.blobs) report('S5', p, 'a liquid needs a `surface`, `blobs`, or both');
    if (!l.surface && l.impacts?.length) report('S5', `${p}/impacts`, 'only a `surface` can ripple');
    if (!l.blobs && l.collides) report('S5', `${p}/collides`, 'only `blobs` can strike a collider');
    checkParam(l.surface?.level, `${p}/surface/level`);
    checkAnchor(l.blobs?.at, `${p}/blobs/at`);
    checkRef(l.blobs?.start, `${p}/blobs/start`);
    (l.impacts ?? []).forEach((hit, k) => { checkRef(hit.t, `${p}/impacts/${k}/t`); checkAnchor(hit.at, `${p}/impacts/${k}/at`); });
    checkRef(l.start, `${p}/start`);
    checkRef(l.end, `${p}/end`);
    if (l.blobs) end(resolve(l.blobs.start ?? l.start ?? 0) + (l.blobs.over ?? 0) + (l.blobs.life ?? 2));
    if (l.end !== undefined) end(resolve(l.end));
  });

  // Jointed bodies (registry 25). Mirrors `checkChains` in EffectRecipeV5+Chains.swift.
  (recipe.visual?.chains ?? []).forEach((c, i, all) => {
    const p = `/visual/chains/${i}`;
    used.add('visual.chains');
    checkMask(c, p);
    checkCollides(c, p);
    checkAnchor(c.at, `${p}/at`);
    checkAnchor(c.to, `${p}/to`);
    checkParam(c.length, `${p}/length`);
    if (c.forceField !== undefined) {
      used.add('visual.forceFields');
      if (!forceFields.has(c.forceField)) report('S3', `${p}/forceField`, `names unknown force field \`${c.forceField}\``);
    }
    (c.pushes ?? []).forEach((push, k) => checkRef(push.t, `${p}/pushes/${k}/t`));
    for (const key of ['release', 'start', 'end']) checkRef(c[key], `${p}/${key}`);
    if (c.colors?.length > 2) report('S5', `${p}/colors`, 'a chain shows two colours, at its held end and at its free one');
    if (c.to !== undefined) {
      if (c.angle !== undefined) report('S5', `${p}/angle`, 'with two held ends it hangs between them');
      if (c.stiffness > 0) report('S5', `${p}/stiffness`, 'only a chain with a free end can stand out');
      if (c.carries) report('S5', `${p}/carries`, 'with `to`, no end is free to carry anything');
    }
    if (c.wag && !(c.stiffness > 0)) report('S5', `${p}/wag`, 'only a chain with `stiffness` can beat');
    if (c.end !== undefined) end(resolve(c.end));
    else if (!c.carries && !(recipe.characters ?? []).length) end(resolve(c.start ?? 0) + 3);
    if (!c.carries) return;
    const id = c.carries.character;
    checkAnchor({ character: id }, `${p}/carries`);
    if (all.findIndex((o) => o.carries?.character === id) !== i) report('S5', `${p}/carries`, `\`${id}\` already hangs on another chain`);
    if (c.start !== undefined || c.end !== undefined) report('S5', p, 'a chain that carries a character lasts as long as it does, without `start` or `end`');
    const ch = (recipe.characters ?? []).find((o) => o.id === id);
    if (ch && (ch.rotation || (ch.keyframes ?? []).some((k) => k.at !== undefined || k.rotation !== undefined))) report('S5', `${p}/carries`, `the chain places and turns \`${id}\`, so it cannot have a \`rotation\` or keys with \`at\``);
    const seen = new Set([id]);
    for (let next = c.at?.character; next; next = all.find((o) => o.carries?.character === next)?.at?.character) {
      if (seen.has(next)) { report('S5', `${p}/carries`, `\`${id}\` would hang from itself`); break; }
      seen.add(next);
    }
  });

  // Templates (S21): every instance expands, and a template nobody plays must still be sound.
  if (source.templates && Object.keys(source.templates).length) {
    used.add('recipe.templates');
    if (Object.values(source.templates).some((t) => ['characters', 'expressions', 'actions', 'shapes', 'passes', 'camera'].some((k) => t[k]))) used.add('recipe.scenes');
    if ((source.instances ?? []).some((i) => i.repeat)) used.add('recipe.repeat');
    const played = new Set((source.instances ?? []).map((i) => i.template));
    for (const name of Object.keys(source.templates)) {
      if (played.has(name)) continue;
      const alone = { ...source, templates: { [name]: source.templates[name] }, instances: [{ template: name, start: 0 }] };
      problems.push(...validateSemantics(alone, index).problems.filter((p) => p.path.startsWith(`/templates/${name}/`)));
    }
  }

  // Audio.
  const audio = recipe.audio ?? {};
  (audio.cues ?? []).forEach((c, i) => {
    need(`audio.sound.${c.sound}`, `/audio/cues/${i}/sound`, 'sound');
    checkRef(c.t, `/audio/cues/${i}/t`);
    end(resolve(c.t) + 0.6);
  });
  (audio.motifs ?? []).forEach((m, i) => need(`audio.sound.${m.sound}`, `/audio/motifs/${i}/sound`, 'sound'));
  const lim = limits.audio;
  (audio.tracks ?? []).forEach((track, ti) => {
    used.add('audio.tracks');
    track.events.forEach((ev, ei) => {
      const p = at(ev, `/audio/tracks/${ti}/events/${ei}`);
      checkRef(ev.t, `${p}/t`);
      if (ev.loop) checkRef(ev.loop.until, `${p}/loop/until`);
      if (ev.curves || isAnchor(ev.at)) used.add('audio.motion');
      for (const [key, param] of Object.entries(ev.curves ?? {})) checkParam(param, `${p}/curves/${key}`);
      checkAnchor(ev.at, `${p}/at`);
      if (ev.at !== undefined && (ev.x !== undefined || ev.curves?.pan !== undefined)) report('S5', `${p}/at`, 'say where it is once: `at`, `x` or `curves.pan`');
      const sounds = [ev.sound, ...(ev.variants ?? []).map((v) => v.sound)].filter(Boolean);
      if (!sounds.length) report('S5', p, 'event has no `sound` or `variants`');
      sounds.forEach((s) => need(`audio.sound.${s}`, `${p}`, 'sound'));
      if (Array.isArray(ev.pitch) && ev.pitch[1] / Math.max(ev.pitch[0], 1e-6) > 1 + 2 * lim.maxPitchJitter + 1e-9) report('S8', `${p}/pitch`, 'pitch range too wide');
      if ((ev.timingJitter ?? 0) > lim.maxTimingJitter) report('S8', `${p}/timingJitter`, `timing jitter above ${lim.maxTimingJitter}s`);
      if ((ev.gainJitter ?? 0) > lim.maxGainJitter) report('S8', `${p}/gainJitter`, `gain jitter above ${lim.maxGainJitter}`);
      end(resolve(ev.t) + 0.6);
    });
  });

  if (audio.duck) used.add('audio.ducking');

  // Haptics.
  const haptics = recipe.haptics ?? {};
  (haptics.beats ?? []).forEach((h, i) => {
    need(`haptic.${h.kind}`, `/haptics/beats/${i}/kind`, 'haptic kind');
    checkRef(h.t, `/haptics/beats/${i}/t`);
  });
  let energy = 0;
  (haptics.tracks ?? []).forEach((track, ti) => track.events.forEach((ev, ei) => {
    const p = at(ev, `/haptics/tracks/${ti}/events/${ei}`);
    checkRef(ev.t, `${p}/t`);
    need(`haptic.${ev.kind}`, `${p}/kind`, 'haptic kind');
    if (ev.curves) {
      used.add('haptics.curves');
      for (const [key, param] of Object.entries(ev.curves)) checkParam(param, `${p}/curves/${key}`);
      if (!CONTINUOUS_HAPTICS.has(ev.kind)) report('S5', `${p}/curves`, `a \`${ev.kind}\` is over at once; only \`swell\`, \`pulse\`, \`rumble\` and \`ramp\` last`);
    }
    if (ev.kind === 'impact' && ev.style) need(`haptic.style.${ev.style}`, `${p}/style`, 'impact style');
    if ((ev.timingJitter ?? 0) > lim.maxTimingJitter) report('S8', `${p}/timingJitter`, `timing jitter above ${lim.maxTimingJitter}s`);
    if (CONTINUOUS_HAPTICS.has(ev.kind) && ev.optional !== true) energy += hi(ev.intensity ?? 0.6) * (ev.duration ?? 0.3);
  }));
  // What repeats is felt each time.
  const loop = typeof recipe.stage?.loop === 'object' ? recipe.stage.loop : undefined;
  energy *= loop?.times ?? 1;
  if (energy > limits.haptics.comfortBudget + 1e-9) report('S9', '/haptics', `continuous haptic energy ${energy.toFixed(2)} exceeds the comfort budget ${limits.haptics.comfortBudget}`);
  const timed = [audio.cues, audio.motifs, audio.tracks, haptics.beats, haptics.tracks].some((list) => list?.length);
  if (recipe.timeline?.remap?.length && timed) report('S10', '/timeline/remap', 'audio and haptics cannot be combined with a time remap');
  if (loop) {
    used.add('stage.loop');
    if (loop.to - loop.from < limits.loop.minSeconds - 1e-9) report('S4', '/stage/loop', `a part that repeats lasts at least ${limits.loop.minSeconds} s`);
    if ((loop.to - loop.from) * (loop.times - 1) > limits.loop.maxAddedSeconds + 1e-9) report('S4', '/stage/loop', `repeats add at most ${limits.loop.maxAddedSeconds} s`);
    if (recipe.timeline?.remap?.length) report('S10', '/stage/loop', 'a loop cannot be combined with a time remap');
  }

  // Interaction.
  (recipe.interaction ?? []).forEach((it, i) => {
    const p = `/interaction/${i}`;
    need(`interaction.${it.on}`, `${p}/on`, 'gesture');
    if (it.sound) need(`audio.sound.${it.sound}`, `${p}/sound`, 'sound');
    if (it.layer) checkLayer(it.layer, `${p}/layer`, { interaction: true });
    if (!it.layer && !it.sound && it.haptic === undefined) report('S5', p, 'interaction does nothing');
  });

  // Variation (S11): recipes may ask for less than the ceilings, never more.
  const v = recipe.variation;
  if (v) {
    if (v.profile) need(`variation.profile.${v.profile}`, '/variation/profile', 'variation profile');
    const c = limits.variationCeilings;
    if (v.energy && (v.energy[0] > v.energy[1] || v.energy[0] < c.energy[0] || v.energy[1] > c.energy[1])) report('S11', '/variation/energy', `energy must be an ordered range inside [${c.energy}]`);
    for (const k of ['eventJitter', 'hue', 'warmth', 'wind', 'flicker', 'flickerRate']) {
      if (v[k] !== undefined && v[k] > c[k]) report('S11', `/variation/${k}`, `${k} ${v[k]} above the ceiling ${c[k]}`);
    }
  }
  // `pitch`, `timing` and `gain` are the jitter of every sound (and touch) event that states none, under the same bounds (S8).
  for (const [k, most] of [['pitch', lim.maxPitchJitter], ['timing', lim.maxTimingJitter], ['gain', lim.maxGainJitter]]) {
    if ((v?.[k] ?? 0) > most) report('S8', `/variation/${k}`, `${k} jitter above ${most}`);
  }
  if (recipe.quality?.poster !== undefined) checkRef(recipe.quality.poster, '/quality/poster');
  if (recipe.quality?.minimumTier) used.add(`tier.${recipe.quality.minimumTier}`);

  // Duration (S12): the runtime clamps, but a recipe that relies on clamping is an authoring error.
  if (estimatedEnd > limits.maxDurationSeconds + 1e-9) report('S12', '/', `content runs to ${estimatedEnd.toFixed(2)}s, beyond the ${limits.maxDurationSeconds}s cap`);

  // Declared requirements (S13) must cover what is used and reference only valid capabilities.
  const declared = recipe.requires?.capabilities;
  if (declared) {
    for (const id of used) if (!declared.includes(id)) report('S13', '/requires/capabilities', `uses \`${id}\` without declaring it`);
    for (const id of declared) {
      if (!byId.has(id)) report('S1', '/requires/capabilities', `declares unknown capability \`${id}\``);
      else if (isV5 && (id === 'shape.emblem' || id.startsWith('shape.emblem.'))) {
        report('S18', '/requires/capabilities', `deprecated \`${id}\` is forbidden in Halo Emoji Schema 5 recipes`);
      }
    }
  }
  if (recipe.requires?.registry && recipe.requires.registry > index.registry.registry) report('S14', '/requires/registry', `needs registry ${recipe.requires.registry}, have ${index.registry.registry}`);

  checkDataOnlyAndPii(source, report);
  checkOwnership(source, report);

  // A template played several times would repeat its own mistakes once per instance.
  const distinct = [...new Map(problems.map((p) => [`${p.rule} ${p.path} ${p.message}`, p])).values()];
  const capabilities = [...used].sort();
  const playable = {};
  for (const platform of ['ios', 'web']) {
    // Touch is optional everywhere: a platform without it still plays the show.
    playable[platform] = capabilities.every((id) => ['haptic', 'haptic-style'].includes(byId.get(id)?.kind) || ['recipe', 'degraded'].includes(byId.get(id)?.platforms[platform]));
  }
  return { problems: distinct, capabilities, playable, estimatedEnd };
}

const CREATOR_ID = /^cr_[0-9a-z]{26}$/;
// Direct identifiers that must never appear as a creator id (ADR-0021): Matrix ids, e-mail addresses, phone numbers.
const DIRECT_IDENTIFIER = /[@:]|^\+?\d[\d\s-]{6,}$/;
const FORBIDDEN_URL_OR_SCRIPT = /(?:https?:\/\/|file:\/\/|javascript:|<script\b)/i;
const EMAIL_OR_MATRIX = /(?:^|\s)(?:@[^\s:]+:[^\s]+|[^\s@]+@[^\s@]+\.[^\s@]+)/;
const sameCreator = (a, b) => !!a && !!b && a.kind !== 'anonymous' && a.kind === b.kind && a.id === b.id;

/** Data-only & no-direct-identifiers scan across user-facing recipe strings (AGENTS.md #2, #13). */
function checkDataOnlyAndPii(recipe, report) {
  const fields = [
    ['/id', recipe.id],
    ['/meta/name', recipe.meta?.name],
    ['/meta/summary', recipe.meta?.summary],
    ...(recipe.meta?.tags ?? []).map((t, i) => [`/meta/tags/${i}`, t]),
    ...(recipe.characters ?? []).map((c, i) => [`/characters/${i}/role`, c.role]),
  ];
  for (const [path, val] of fields) {
    if (typeof val !== 'string') continue;
    if (FORBIDDEN_URL_OR_SCRIPT.test(val)) {
      report('S2', path, 'recipes are data only: URLs and script tags are forbidden');
    }
    if (EMAIL_OR_MATRIX.test(val)) {
      report('S16', path, 'direct identifiers (emails or Matrix IDs) are forbidden in recipes');
    }
  }
}

/** Ownership and lineage (S15-S17). Metadata only: none of this affects compilation. */
function checkOwnership(recipe, report) {
  const meta = recipe.meta ?? {};
  const lineage = meta.lineage ?? [];
  // S15: the chain is a list of distinct ancestors that never includes the recipe itself, and the parent and root
  // hashes agree with it.
  const seen = new Set();
  lineage.forEach((entry, i) => {
    const key = `${entry.id}@${entry.revision}`;
    if (seen.has(key)) report('S15', `/meta/lineage/${i}`, `ancestor \`${key}\` appears twice`);
    seen.add(key);
    if (entry.id === recipe.id) report('S15', `/meta/lineage/${i}`, 'a recipe cannot list itself as an ancestor; a new revision of the same id is not lineage');
  });
  const parent = lineage.at(-1);
  const expectedParent = parent?.hash;
  const expectedRoot = parent ? parent.rootHash ?? parent.hash : undefined;
  if (meta.parentHash !== expectedParent) report('S15', '/meta/parentHash', parent ? 'must equal the last lineage entry\'s hash' : 'an original has no parentHash');
  if (meta.rootHash !== expectedRoot) report('S15', '/meta/rootHash', parent ? 'must equal the parent\'s rootHash (or its hash when the parent is an original)' : 'an original has no rootHash');
  // S16: attribution is present, pseudonymous and well-formed.
  if ((lineage.length || meta.sharing) && !meta.author) {
    report('S16', '/meta/author', 'a shared or derived recipe must name its author');
  }
  const checkCreator = (creator, path) => {
    if (!creator) return;
    if (creator.kind === 'anonymous' && creator.id !== undefined) report('S16', path, 'anonymous attribution carries no id');
    if (creator.kind !== 'anonymous' && creator.id === undefined) report('S16', path, `a ${creator.kind} attribution needs an id`);
    if (creator.kind === 'creator' && creator.id !== undefined && !CREATOR_ID.test(creator.id)) {
      report('S16', path, DIRECT_IDENTIFIER.test(creator.id) ? 'creator ids must be pseudonymous Creator IDs, never account identifiers' : `\`${creator.id}\` is not a Creator ID (cr_ + 26 base32 characters)`);
    }
  };
  checkCreator(meta.author, '/meta/author');
  lineage.forEach((entry, i) => checkCreator(entry.author, `/meta/lineage/${i}/author`));
  // S17: deriving from someone else's recipe needs that recipe to have been public.
  lineage.forEach((entry, i) => {
    const deriver = i + 1 < lineage.length ? lineage[i + 1].author : meta.author;
    if (sameCreator(entry.author, deriver)) return;
    if (entry.permission !== 'public') {
      report('S17', `/meta/lineage/${i}/permission`, `\`${entry.id}\` was ${entry.permission ?? 'of unknown permission'}; only public recipes by others may be remixed`);
    }
  });
}
