// Semantic validation of a schema 4 Halo FX recipe against the Capability Registry.
//
// The JSON Schema checks structure; this checks meaning: every name resolves to a registered capability, references
// resolve, and the comfort/variation bounds hold. It is the reference implementation of docs/recipes/RECIPE_VALIDATION.md
// (rules S1-S17) that the Swift and TypeScript runtimes and the AI Authoring Service must agree with. Pure: no I/O.

/** @typedef {{ rule: string, path: string, message: string }} Problem */

const CONTINUOUS_HAPTICS = new Set(['swell', 'pulse', 'rumble', 'ramp']);
const GRAPHEME_SEGMENTER = new Intl.Segmenter('en', { granularity: 'grapheme' });
const EMOJI_PATTERN = /(?:\p{Extended_Pictographic}|[\u{1F1E6}-\u{1F1FF}]{2}|[#*0-9]\uFE0F?\u20E3)/u;

/** Returns true iff `value` is a single extended grapheme cluster representing a native emoji. */
export function isSingleNativeEmoji(value) {
  if (typeof value !== 'string' || value.length === 0) return false;
  const segments = [...GRAPHEME_SEGMENTER.segment(value)];
  if (segments.length !== 1) return false;
  return EMOJI_PATTERN.test(value);
}

export function indexRegistry(registry) {
  const byId = new Map(registry.capabilities.map((c) => [c.id, c]));
  return { registry, byId, limits: registry.limits };
}

/**
 * @returns {{ problems: Problem[], capabilities: string[], playable: Record<string, boolean>, estimatedEnd: number }}
 */
export function validateSemantics(recipe, index) {
  const { byId, limits } = index;
  /** @type {Problem[]} */
  const problems = [];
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
  const named = new Set([
    ...(recipe.visual?.shapes ?? []).map((s) => s.name).filter(Boolean),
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
  const knownEvents = new Set();
  const eventTimes = new Map();
  if (isV5) {
    for (const act of recipe.actions ?? []) {
      if (act.id) {
        knownEvents.add(`${act.id}.start`);
        knownEvents.add(`${act.id}.peak`);
        knownEvents.add(`${act.id}.end`);
      }
      if (act.emits) knownEvents.add(act.emits);
    }
  }

  let estimatedEnd = 0;
  const end = (t) => { if (Number.isFinite(t)) estimatedEnd = Math.max(estimatedEnd, t); };

  const checkLayer = (layer, path, { interaction = false } = {}) => {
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
    if (kind === 'glyph' && !(recipe.visual?.glyphs ?? []).length) report('S5', path, '`glyph` shape without `visual.glyphs`');
    if (layer.motion) need(`motion.${layer.motion.type === 'orbit' ? 'orbit' : layer.motion.type}`, `${path}/motion`, 'motion');
    for (const m of Object.keys(layer.modifiers ?? {})) used.add(`modifier.${m}`);
    if (interaction && layer.modifiers?.depth !== undefined) report('S5', `${path}/modifiers/depth`, '`depth` is for stage layers, not interaction layers');
    if (layer.timing.start !== undefined) checkRef(layer.timing.start, `${path}/timing/start`);
    if (!interaction) end(resolve(layer.timing.start ?? 0) + hi(layer.timing.delay) + hi(layer.timing.life));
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
    if (!(recipe.characters?.length || recipe.fx?.length || recipe.visual)) {
      report('S18', '/', 'schema 5 recipe must define at least one of `characters`, `fx`, or `visual`');
    }
    const characters = new Map();
    (recipe.characters ?? []).forEach((ch, i) => {
      const p = `/characters/${i}`;
      need('emoji.character', p, 'emoji capability');
      if (characters.has(ch.id)) report('S18', `${p}/id`, `duplicate character id \`${ch.id}\``);
      else characters.set(ch.id, ch);
      if (!isSingleNativeEmoji(ch.emoji)) report('S18', `${p}/emoji`, `\`${ch.emoji}\` is not a single native emoji grapheme cluster`);
      if (ch.start !== undefined) checkRef(ch.start, `${p}/start`);
      const chStart = resolve(ch.start ?? 0);
      if (ch.duration !== undefined) end(chStart + ch.duration);
      if (ch.keyframes?.length) {
        need('emoji.keyframes', `${p}/keyframes`, 'emoji capability');
        ch.keyframes.forEach((kf, ki) => {
          const kp = `${p}/keyframes/${ki}`;
          checkRef(kf.t, `${kp}/t`);
          if (kf.emoji !== undefined) {
            need('emoji.glyph-swap', `${kp}/emoji`, 'emoji capability');
            if (!isSingleNativeEmoji(kf.emoji)) report('S18', `${kp}/emoji`, `\`${kf.emoji}\` is not a single native emoji grapheme cluster`);
          }
          end(resolve(kf.t));
        });
      }
    });

    // Resolve action event timestamps so S12 catches event-chained durations > 5.0s.
    for (let pass = 0; pass < 9; pass++) {
      let changed = false;
      for (const act of recipe.actions ?? []) {
        const ref = act.start;
        if (ref && typeof ref === 'object' && 'on' in ref && !eventTimes.has(ref.on)) continue;
        const tStart = resolve(ref);
        const tPeak = tStart + act.duration * 0.5;
        const tEnd = tStart + act.duration;
        const setIf = (k, v) => { if (eventTimes.get(k) !== v) { eventTimes.set(k, v); changed = true; } };
        if (act.id) {
          setIf(`${act.id}.start`, tStart);
          setIf(`${act.id}.peak`, tPeak);
          setIf(`${act.id}.end`, tEnd);
        }
        if (act.emits) setIf(act.emits, tPeak);
      }
      if (!changed) break;
    }

    // Expressions (S19).
    (recipe.expressions ?? []).forEach((ex, i) => {
      const p = `/expressions/${i}`;
      if (!characters.has(ex.character)) report('S19', `${p}/character`, `unknown character \`${ex.character}\``);
      need(ex.expression, `${p}/expression`, 'expression');
      checkRef(ex.start, `${p}/start`);
      if (ex.glyphSwap !== undefined) {
        need('emoji.glyph-swap', `${p}/glyphSwap`, 'emoji capability');
        if (!isSingleNativeEmoji(ex.glyphSwap)) report('S18', `${p}/glyphSwap`, `\`${ex.glyphSwap}\` is not a single native emoji`);
      }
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
      const p = `/actions/${i}`;
      need(act.kind, `${p}/kind`, 'interaction action');
      for (const refField of ['actor', 'target', 'from']) {
        if (act[refField] && !characters.has(act[refField])) report('S19', `${p}/${refField}`, `unknown character \`${act[refField]}\``);
      }
      (act.actors ?? []).forEach((cid, ci) => {
        if (!characters.has(cid)) report('S19', `${p}/actors/${ci}`, `unknown character \`${cid}\``);
      });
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
    // Cycle check on action event dependencies (S20).
    for (const [startNode] of actionDeps) {
      const visiting = new Set([startNode]);
      let cur = startNode;
      let depth = 0;
      while (actionDeps.has(cur)) {
        const depEvent = actionDeps.get(cur);
        const producer = eventProducer.get(depEvent);
        if (!producer) break;
        if (visiting.has(producer)) {
          report('S20', '/actions', `cyclic event dependency involving \`${depEvent}\``);
          break;
        }
        visiting.add(producer);
        cur = producer;
        if (++depth > 8) {
          report('S20', '/actions', `event dependency chain exceeds depth limit (8) at \`${depEvent}\``);
          break;
        }
      }
    }

    // FX presets (S19).
    const checkAnchor = (anchor, path) => {
      if (!anchor || Array.isArray(anchor)) return;
      if ('character' in anchor && !characters.has(anchor.character)) report('S19', path, `unknown character \`${anchor.character}\``);
      if ('event' in anchor && !knownEvents.has(anchor.event)) report('S20', path, `unknown event \`${anchor.event}\``);
    };
    (recipe.fx ?? []).forEach((fx, i) => {
      const p = `/fx/${i}`;
      need(fx.fx, `${p}/fx`, 'FX preset');
      checkAnchor(fx.at, `${p}/at`);
      if (fx.target) checkAnchor(fx.target, `${p}/target`);
      checkRef(fx.start, `${p}/start`);
      end(resolve(fx.start) + fx.duration);
    });
  }

  (recipe.visual?.layers ?? []).forEach((l, i) => checkLayer(l, `/visual/layers/${i}`));
  (recipe.visual?.fields ?? []).forEach((f, i) => {
    used.add('module.field');
    checkLayer(f.layer, `/visual/fields/${i}/layer`);
    const k = f.layer.shape.split('.')[0];
    if (k === 'stroke' || k === 'beam') report('S5', `/visual/fields/${i}`, `a field cannot carry \`${k}\``);
  });
  (recipe.visual?.shapes ?? []).forEach((s, i) => {
    const p = `/visual/shapes/${i}`;
    need(`module.shapes.${s.shape}`, `${p}/shape`, 'shape operator');
    checkRef(s.delay, `${p}/delay`);
    checkRef(s.release, `${p}/release`);
    checkParam(s.size, `${p}/size`);
    checkParam(s.strength, `${p}/strength`);
    if (s.shape === 'morph' && (!s.points || !s.target)) report('S5', p, '`morph` needs `points` and `target`');
    end(resolve(s.delay ?? 0) + (s.life ?? 0));
  });
  (recipe.visual?.environment ?? []).forEach((e, i) => {
    const p = `/visual/environment/${i}`;
    need(`module.environment.${e.kind}`, `${p}/kind`, 'environment kind');
    if (e.kind === 'accumulate' && !e.layer) report('S5', p, '`accumulate` needs a `layer`');
    if (e.layer) checkLayer(e.layer, `${p}/layer`);
    checkRef(e.delay, `${p}/delay`);
    checkParam(e.strength, `${p}/strength`);
  });
  (recipe.visual?.passes ?? []).forEach((pass, i) => {
    const p = `/visual/passes/${i}`;
    need(`pass.${pass.kind}`, `${p}/kind`, 'pass');
    checkRef(pass.start, `${p}/start`);
    checkRef(pass.end, `${p}/end`);
    checkParam(pass.radius, `${p}/radius`);
    checkParam(pass.strength, `${p}/strength`);
    if (pass.end !== undefined) end(resolve(pass.end));
  });
  const washes = recipe.visual?.washes ?? {};
  for (const [key, cap] of [['vignettes', 'wash.vignette'], ['flashes', 'wash.flash'], ['shakes', 'wash.shake']]) {
    for (const w of washes[key] ?? []) { used.add(cap); end(w.t + w.life); }
  }

  // Audio.
  const audio = recipe.audio ?? {};
  const remapped = (recipe.timeline?.remap ?? []).length > 0;
  (audio.cues ?? []).forEach((c, i) => { need(`audio.sound.${c.sound}`, `/audio/cues/${i}/sound`, 'sound'); end(c.t + 0.6); });
  (audio.motifs ?? []).forEach((m, i) => need(`audio.sound.${m.sound}`, `/audio/motifs/${i}/sound`, 'sound'));
  const lim = limits.audio;
  (audio.tracks ?? []).forEach((track, ti) => {
    used.add('audio.tracks');
    track.events.forEach((ev, ei) => {
      const p = `/audio/tracks/${ti}/events/${ei}`;
      checkRef(ev.t, `${p}/t`);
      if (ev.loop) checkRef(ev.loop.until, `${p}/loop/until`);
      const sounds = [ev.sound, ...(ev.variants ?? []).map((v) => v.sound)].filter(Boolean);
      if (!sounds.length) report('S5', p, 'event has no `sound` or `variants`');
      sounds.forEach((s) => need(`audio.sound.${s}`, `${p}`, 'sound'));
      if (Array.isArray(ev.pitch) && ev.pitch[1] / Math.max(ev.pitch[0], 1e-6) > 1 + 2 * lim.maxPitchJitter + 1e-9) report('S8', `${p}/pitch`, 'pitch range too wide');
      if ((ev.timingJitter ?? 0) > lim.maxTimingJitter) report('S8', `${p}/timingJitter`, `timing jitter above ${lim.maxTimingJitter}s`);
      if ((ev.gainJitter ?? 0) > lim.maxGainJitter) report('S8', `${p}/gainJitter`, `gain jitter above ${lim.maxGainJitter}`);
      end(resolve(ev.t) + 0.6);
    });
  });

  // Haptics.
  const haptics = recipe.haptics ?? {};
  (haptics.beats ?? []).forEach((h, i) => need(`haptic.${h.kind}`, `/haptics/beats/${i}/kind`, 'haptic kind'));
  let energy = 0;
  (haptics.tracks ?? []).forEach((track, ti) => track.events.forEach((ev, ei) => {
    const p = `/haptics/tracks/${ti}/events/${ei}`;
    checkRef(ev.t, `${p}/t`);
    need(`haptic.${ev.kind}`, `${p}/kind`, 'haptic kind');
    if (ev.kind === 'impact' && ev.style) need(`haptic.style.${ev.style}`, `${p}/style`, 'impact style');
    if ((ev.timingJitter ?? 0) > lim.maxTimingJitter) report('S8', `${p}/timingJitter`, `timing jitter above ${lim.maxTimingJitter}s`);
    if (CONTINUOUS_HAPTICS.has(ev.kind) && ev.optional !== true) energy += hi(ev.intensity ?? 0.6) * (ev.duration ?? 0.3);
  }));
  if (energy > limits.haptics.comfortBudget + 1e-9) report('S9', '/haptics', `continuous haptic energy ${energy.toFixed(2)} exceeds the comfort budget ${limits.haptics.comfortBudget}`);
  if (remapped && ((audio.tracks ?? []).length || (haptics.tracks ?? []).length)) report('S10', '/timeline/remap', 'audio and haptic tracks cannot be combined with a time remap');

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

  checkDataOnlyAndPii(recipe, report);
  checkOwnership(recipe, report);

  const capabilities = [...used].sort();
  const playable = {};
  for (const platform of ['ios', 'web']) {
    playable[platform] = capabilities.every((id) => ['recipe', 'degraded'].includes(byId.get(id)?.platforms[platform]));
  }
  return { problems, capabilities, playable, estimatedEnd };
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
