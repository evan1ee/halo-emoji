// The expressive capability catalog (ADR-0033): one entry per registry capability, joined from the registry (what exists),
// the recipe schema (parameters and ranges), `spec/capabilities/taxonomy.json` (contracts, domains, gaps: curated) and the
// executed evidence (what it was seen to do). Status is computed here, never written by hand.
import { describeNode, fieldPaths } from './schema-paths.mjs';
import { inertFields } from './silent-drops.mjs';
import { probeKey } from './felt.mjs';
import { LABEL_ONLY, NON_RUNTIME, capabilityProbes, probeRecipe } from './probes.mjs';

export const STATUSES = {
  verified: 'Implemented and verified: running it changes the plan as expected, and what it changes was seen in a frame, measured in a phone\'s movement (touch), or is covered by a synthesis or solver test.',
  undertested: 'Implemented but insufficiently tested: the plan is right; nothing automatic has observed the result.',
  partial: 'Partially supported: some of what the specification offers has no effect. See `caveats`.',
  planned: 'Planned: designed, not implemented.',
  unsupported: 'Unsupported: not available to Schema 5 recipes.',
};

const tail = (id) => id.split('.').pop();
const matcher = (pattern) => new RegExp(`^${pattern.replace(/[.]/g, '\\.').replace(/\*/g, '.*')}$`);
export const matches = (pattern, id) => matcher(pattern).test(id);

const SHAPE_FIELDS = {
  branch: ['from', 'to', 'generations', 'kinks', 'jitter', 'spread', 'draw'], fragments: ['at', 'radius', 'cells', 'sweep', 'release', 'releaseSpan', 'then'],
  morph: ['points', 'target'], helix: ['from', 'to', 'turns', 'amplitude'], ring: ['at', 'size', 'strength', 'identity'],
  bloom: ['at', 'radius', 'blade', 'count', 'whorls', 'open', 'stagger', 'tilt', 'angle', 'flap', 'flapRate'],
  unfold: ['at', 'radius', 'blade', 'count', 'spread', 'open', 'stagger', 'angle', 'mirror', 'flap', 'flapRate'],
};
const ENVIRONMENT_FIELDS = { accumulate: ['layer', 'ground', 'then'], frost: ['edges', 'reach', 'density', 'colors', 'delay', 'life'], sky: ['strength', 'colors', 'delay', 'life'] };
const EMOJI_FIELDS = {
  'emoji.character': ['characters[].'], 'emoji.keyframes': ['characters[].keyframes[].'], 'emoji.glyph-swap': ['characters[].keyframes[].emoji', 'expressions[].glyphSwap'],
  'emoji.overlay': ['expressions[].overlayEmoji'], 'emoji.look': ['skewX', 'skewY', 'tint', 'tintAmount', 'glow', 'glowColor', 'blur', 'wave', 'melt'].map((k) => `characters[].keyframes[].${k}`),
  'emoji.flex': ['bend', 'bulge', 'squash', 'squashAngle'].map((k) => `characters[].keyframes[].${k}`), 'emoji.jiggle': ['characters[].jiggle'], 'emoji.contact': ['characters[].contact'], 'emoji.acting': ['expressions[].acting'],
  'emoji.parts': ['fx[].at', 'visual.layers[].emitter[point].at', 'visual.lights[].at', 'visual.passes[].at', 'visual.chains[].at'],
  'emoji.wobble': ['characters[].keyframes[].wobble'], 'emoji.glyph-blend': ['characters[].keyframes[].swap'], 'emoji.smooth-path': ['characters[].path'], 'emoji.ghost': ['characters[].ghost.'],
  'emoji.shadow': ['characters[].shadow.'], 'emoji.extended-ease': ['characters[].keyframes[].ease', 'actions[].ease'], 'emoji.particle-glyphs': ['visual.layers[].glyphs', 'visual.glyphs'],
};

/** Schema paths (or prefixes ending in `.`) that belong to a capability itself, not to its host block. */
function ownFields(c) {
  const t = tail(c.id);
  switch (c.kind) {
    case 'shape': return t === 'beam' ? ['visual.layers[].beam.'] : t === 'stroke' ? ['visual.layers[].stroke.'] : t === 'glyph' ? ['visual.layers[].glyphs'] : ['visual.layers[].shape'];
    case 'shape-variant': return ['visual.layers[].shape'];
    case 'material': return ['visual.layers[].material'];
    case 'motion': return t === 'ballistic' ? ['visual.layers[].velocity.', 'visual.layers[].forces.'] : [`visual.layers[].motion[${t}].`];
    case 'modifier': return [`visual.layers[].modifiers.${t}`];
    case 'wash': return t === 'backdrop' ? ['stage.backdrop.'] : [`visual.washes.${{ vignette: 'vignettes', flash: 'flashes', shake: 'shakes' }[t]}[].`];
    case 'module': {
      if (t === 'field') return ['visual.fields[].'];
      const [block, keys] = c.id.includes('.shapes.') ? ['visual.shapes[]', [...SHAPE_FIELDS[t], 'colors', 'layer', 'delay', 'life', 'width']] : ['visual.environment[]', ENVIRONMENT_FIELDS[t]];
      return keys.map((k) => `${block}.${k}${['then', 'layer'].includes(k) && k !== 'layer' ? '.' : ''}`).flatMap((p) => (p === 'visual.environment[].layer' ? ['visual.environment[].layer.'] : [p]));
    }
    case 'pass': return ['visual.passes[].'];
    case 'timeline': return { acts: ['timeline.acts[].'], beats: ['timeline.beats[].'], remap: ['timeline.remap'], tempo: ['timeline.tempo.'], events: ['characters[].keyframes[].emits', 'fx[].emits', 'fx[].emitsAt', 'visual.layers[].motion[bounce].emits', 'visual.passes[].emits', 'visual.forceFields[].attractors[].emits', 'visual.fields[].attractors[].emits', 'visual.shapes[].then.attractors[].emits', 'visual.environment[].then.attractors[].emits'], curves: [] }[t];
    case 'sound': return ['audio.tracks[].events[].sound'];
    case 'audio': return { 'audio.motion': ['audio.tracks[].events[].curves.', 'audio.tracks[].events[].at'], 'audio.ducking': ['audio.duck.', 'audio.tracks[].role'] }[c.id] ?? ['audio.tracks[].'];
    case 'acoustic-space': return ['stage.space'];
    case 'haptic': return c.id === 'haptics.curves' ? ['haptics.tracks[].events[].curves.'] : ['haptics.tracks[].events[].'];
    case 'haptic-style': return ['haptics.tracks[].events[].style'];
    case 'interaction': return ['interaction[].'];
    case 'variation-profile': return ['variation.profile'];
    case 'variation': return ['variation.performance.'];
    case 'text': return ['visual.text.'];
    case 'emoji': return EMOJI_FIELDS[c.id] ?? [];
    case 'expression': return ['expressions[].'];
    case 'fx': return ['fx[].'];
    case 'interaction-action': return ['actions[].start', 'actions[].duration', 'actions[].ease', 'actions[].persist', 'actions[].emits'];
    case 'cinematic': return { 'visual.colliders': ['visual.colliders[].', 'visual.layers[].collides', 'visual.layers[].subEmitters[].collides', 'visual.liquids[].collides'], 'visual.masks': ['visual.masks[].', 'visual.layers[].mask', 'visual.shapes[].mask', 'fx[].mask', 'characters[].mask', 'visual.liquids[].mask'], 'visual.liquid': ['visual.liquids[].'], 'visual.chains': ['visual.chains[].'], 'visual.light-shadows': ['visual.lights[].casts'], 'stage.camera-depth': ['stage.camera.depth', 'characters[].depth'], 'stage.focus': ['stage.camera.focus', 'stage.camera.aperture'], 'stage.loop': ['stage.loop.'],
      'visual.lights': ['visual.lights[].'], 'visual.forceFields': ['visual.forceFields[].', 'visual.layers[].forceField'], 'visual.subEmitters': ['visual.layers[].subEmitters[].'], 'visual.layerAnchors': ['visual.layers[].emitter[point].at', 'visual.layers[].emitter[point].follow', 'visual.layers[].motion[spring].to', 'visual.layers[].motion[homing].to', 'visual.layers[].motion[bezier].to'], 'visual.generations': ['curves', 'glyphs', 'forceField', 'subEmitters'].map((k) => `visual.layers[].subEmitters[].${k}`), 'visual.capture': ['visual.forceFields[]', 'visual.fields[]', 'visual.shapes[].then', 'visual.environment[].then'].map((f) => `${f}.attractors[].capture`), 'visual.sceneAnchors': ['visual.passes[].at', 'visual.shapes[].at', 'visual.shapes[].from', 'visual.shapes[].to'], 'stage.camera': ['stage.camera.'], 'recipe.templates': ['templates.', ...['template', 'start', 'at', 'scale', 'intensity', 'colors'].map((k) => `instances[].${k}`)], 'recipe.scenes': ['characters', 'expressions', 'actions', 'shapes', 'passes', 'camera'].map((k) => `templates.*.${k}`), 'recipe.repeat': ['instances[].repeat.'] }[c.id] ?? [];
    default: return [];
  }
}
const DRAWN = new Set(['back', 'light', 'front', 'flashes', 'shakes', 'vignettes', 'lights', 'pointLights', 'loop', 'characters', 'emojiFragments', 'camera', 'masks', 'liquids', 'backdrop', 'passes', 'textParticles', 'glyphs', 'interactions']);
// Kinds whose output an automated test observes without drawing it: synthesis, and settled plan arithmetic.
const ENGINE_ONLY = new Set(['quality-tier', 'renderer']);
const HEARD = new Set(['sound', 'acoustic-space', 'audio']);
const PLAN_IS_OUTPUT = new Set(['variation-profile', 'variation', 'timeline']);

const list = (items) => items.map((i) => `\`${i}\``).join(', ');

export function buildCatalog({ schema, registry, taxonomy, evidence, unseen, felt, probes: book }) {
  const inert = new Set(inertFields(evidence));
  const invisible = new Set([...unseen.fields.unseen, ...unseen.capabilities.unseen]);
  const paths = fieldPaths(schema).filter(({ path }) => !Object.keys(NON_RUNTIME).some((n) => path === n || path.startsWith(`${n}.`) || path.startsWith(`${n}[`)));
  const timeTrouble = (path) => Object.entries(evidence.changes.times).filter(([id, parts]) => parts.length && id.startsWith(`${path} `) && !id.includes('(curve time)')).map(([id]) => id.match(/\{(\w+)\}/)[1]);

  const parameters = {};
  for (const { path, node } of paths) {
    const p = describeNode(schema, node);
    if (LABEL_ONLY.has(path)) p.effect = 'label';
    else if (inert.has(path)) p.effect = 'none';
    else if (path === 'visual.lights[].rim' && invisible.has(`fields/${path}`)) p.effect = 'plan-only';
    else p.effect = 'plays';
    const forms = timeTrouble(path);
    if (forms.length) p.caveat = `${list(forms)} references do not work here; write seconds`;
    parameters[path] = p;
  }
  for (const [owner, params] of Object.entries(taxonomy.params)) for (const [name, d] of Object.entries(params)) {
    const { probe, with: _with, ...rest } = d;
    parameters[`${owner} ${name}`] = { ...rest, effect: evidence.changes.params[`${owner} ${name}`]?.length ? 'plays' : 'none' };
  }

  const twins = new Map();
  for (const group of evidence.identical) for (const id of group) twins.set(id, group.filter((other) => other !== id));
  const probes = new Map(capabilityProbes(registry).map((p) => [p.id, p]));

  const capabilities = registry.capabilities.map((c) => {
    const contract = taxonomy.kinds[c.kind];
    const prefixes = ownFields(c);
    const own = Object.keys(parameters).filter((path) => prefixes.some((p) => (p.endsWith('.') ? path.startsWith(p) : path === p)) || path.startsWith(`${c.id} `));
    const casting = c.kind === 'interaction-action' ? Object.entries(evidence.changes.casting).filter(([id, parts]) => parts.length && id.startsWith(`${c.id} `)).map(([id]) => `actions[].${id.split(' ')[1]}`) : [];
    const caveats = [];
    const changes = evidence.changes.capabilities[c.id];
    // Touch, measured on a phone with the probe as it is now.
    const touch = felt?.touches[c.id], recorded = touch && touch.probe === probeKey(book, probes.get(c.id));
    const seen = changes?.some((part) => DRAWN.has(part)) && !invisible.has(`capabilities/${c.id}`);
    const dead = own.filter((path) => ['none', 'plan-only'].includes(parameters[path].effect));
    const emblem = c.id.startsWith('shape.emblem');

    if (emblem) caveats.push('Schema 4 only: Schema 5 refuses drawn emblems (S18); use a native emoji.');
    if (changes && !changes.length) caveats.push('Changes nothing: the runtime ignores it.');
    if (changes?.length && invisible.has(`capabilities/${c.id}`)) caveats.push(c.id === 'shape.bolt' ? 'Draws nothing as a layer (it has no path); use `fx.energy.lightning` or `module.shapes.branch` with `draw: "bolt"`.' : 'Looks the same as without it on the default renderer.');
    const same = twins.get(c.id) ?? [];
    if (same.length && changes?.length) caveats.push(`Plays exactly like ${list(same)}.`);
    if (dead.length) caveats.push(`No effect: ${list(dead.map((p) => p.split(' ').pop()))}.`);
    for (const path of own) if (parameters[path].caveat) caveats.push(`\`${path}\`: ${parameters[path].caveat}.`);
    if (c.kind === 'fx' && invisible.has(`params/${c.id} colors`)) caveats.push('Ignores `colors`: its embers always cool from white to red.');
    if (c.id === 'visual.forceFields' || c.id === 'module.field') caveats.push('Radii are design points (the stage is 390 wide), not fractions.');
    if (c.kind === 'quality-tier' && inert.has('quality.minimumTier')) caveats.push('A recipe cannot ask for it: `quality.minimumTier` has no effect.');
    if (c.id === 'shape.beam') caveats.push('`beam.reach` is in stage heights: 0.5 is half the stage.');
    const eases = Object.entries(evidence.changes.eases).filter(([, parts]) => ['dropped', 'refused'].includes(parts[0])).filter(([id]) => id.startsWith(c.id === 'stage.camera' ? 'stage.camera ' : c.id.startsWith('visual.') ? `${c.id}[] ` : c.kind === 'pass' ? 'visual.passes[] ' : '\0'));
    if (eases.length) caveats.push(`Curves here do not take ${list(eases.map(([id]) => id.split(' ').pop()))}.`);

    // Seen by a person in rendered frames, where no probe can tell right from wrong.
    const defect = taxonomy.defects?.[c.id];
    if (defect) caveats.push(defect);

    if (recorded && !touch.observed) caveats.push(touch.moves ? `Measured on ${felt.device}: it moves the phone like ${list([touch.against])}.` : `Measured on ${felt.device}: its probe does not move the phone more than silence.`);

    let status;
    if (emblem || c.platforms.ios === 'unsupported') status = 'unsupported';
    else if (c.platforms.ios === 'planned') status = 'planned';
    else if (c.platforms.ios === 'engine' || ENGINE_ONLY.has(c.kind)) status = contract.tests.length ? 'verified' : 'undertested';
    else if (!changes) status = 'undertested';
    else if (!changes.length || invisible.has(`capabilities/${c.id}`) || defect || dead.length || own.some((path) => parameters[path].caveat) || eases.some(([, parts]) => parts[0] === 'dropped') || (c.kind === 'haptic' && same.length) || caveats.some((t) => t.startsWith('Ignores'))) status = 'partial';
    else if (seen || (recorded && touch.observed) || HEARD.has(c.kind) || PLAN_IS_OUTPUT.has(c.kind)) status = 'verified';
    else status = 'undertested';

    const probe = probes.get(c.id);
    const domains = taxonomy.domains.flatMap((d) => d.families.filter((f) => f.capabilities.some((p) => matches(p, c.id))).map((f) => `${d.id}/${f.name}`));
    return {
      id: c.id, name: tail(c.id).replace(/([a-z])([A-Z])/g, '$1 $2').replace(/-/g, ' ').toLowerCase(), category: c.kind, domains, description: c.summary, status,
      ...(caveats.length ? { caveats } : {}), ...(c.notes ? { notes: c.notes } : {}), parameters: [...new Set([...own, ...casting])].sort(),
      platforms: c.platforms, ...(c.layers ? { planes: c.layers } : {}),
      evidence: { plan: changes ?? null, ...(changes?.some((part) => DRAWN.has(part)) ? { seenInFrame: Boolean(seen) } : {}), ...(recorded ? { feltOnPhone: touch.observed } : {}), sources: c.evidence },
      ...(probe && !emblem ? { example: { context: probe.context, at: probe.path, value: probe.b } } : {}),
    };
  });

  const tally = Object.fromEntries(Object.keys(STATUSES).map((s) => [s, capabilities.filter((c) => c.status === s).length]));
  return {
    $comment: 'Generated by `npm run catalog` (tools/spec-check/bin/build-catalog.mjs, ADR-0033); do not edit. Curated parts live in spec/capabilities/taxonomy.json.',
    format: 'halo-emoji.capability-catalog', registry: registry.registry, recipeSchema: registry.recipeSchema, statuses: STATUSES, tally,
    domains: taxonomy.domains, contracts: taxonomy.kinds, gaps: taxonomy.gaps, parameters, capabilities,
  };
}

/** What is wrong with the curated taxonomy itself: patterns that match nothing, gaps nobody names, capabilities without a home. */
export function taxonomyProblems({ registry, taxonomy }) {
  const problems = [];
  const ids = registry.capabilities.map((c) => c.id), gaps = new Set(taxonomy.gaps.map((g) => g.id));
  for (const d of taxonomy.domains) for (const f of d.families) {
    for (const p of f.capabilities) if (!ids.some((id) => matches(p, id))) problems.push(`${d.id}/${f.name}: \`${p}\` matches no capability`);
    for (const g of f.gaps ?? []) if (!gaps.has(g)) problems.push(`${d.id}/${f.name}: unknown gap \`${g}\``);
    if (f.coverage === 'strong' && !f.capabilities.length) problems.push(`${d.id}/${f.name}: strong coverage without a capability`);
    if (f.coverage !== 'strong' && !f.gaps?.length && !f.note) problems.push(`${d.id}/${f.name}: ${f.coverage} without a gap or a note`);
  }
  for (const g of taxonomy.gaps) for (const dep of g.dependsOn ?? []) if (!gaps.has(dep)) problems.push(`${g.id} depends on unknown \`${dep}\``);
  for (const c of registry.capabilities) if (!taxonomy.kinds[c.kind]) problems.push(`${c.id}: no contract for kind \`${c.kind}\``);
  for (const id of Object.keys(taxonomy.defects ?? {})) if (!ids.includes(id)) problems.push(`defects: unknown capability \`${id}\``);
  for (const owner of Object.keys(taxonomy.params)) if (!ids.includes(owner)) problems.push(`params: unknown capability \`${owner}\``);
  return problems;
}

/** A complete, valid recipe using a capability, for the catalog's `example`. */
export const exampleRecipe = (probes, id) => {
  const probe = probes.capabilities.find((p) => p.id === id);
  return probe && probeRecipe(probes, probe, 'b').recipe;
};

const LABEL = { verified: 'Verified', undertested: 'Insufficiently tested', partial: 'Partial', planned: 'Planned', unsupported: 'Unsupported' };
const cell = (text) => String(text).replace(/\|/g, '\\|');

/** `docs/audit/EXPRESSIVE_CAPABILITY_MATRIX.md`. */
export function matrixMarkdown(catalog) {
  const kinds = [...new Set(catalog.capabilities.map((c) => c.category))];
  const of = (kind, status) => catalog.capabilities.filter((c) => c.category === kind && c.status === status).length;
  const out = ['# Expressive capability matrix', '', `Generated by \`npm run catalog\` from executed evidence (ADR-0033); do not edit. Registry revision ${catalog.registry}, recipe schema ${catalog.recipeSchema}, iOS. The machine-readable form is [catalog.json](../../spec/capabilities/catalog.json).`, '',
    '## Status', '', ...Object.entries(catalog.statuses).map(([s, text]) => `- **${LABEL[s]}** (${catalog.tally[s]}). ${text}`), '',
    '## Inventory', '', `| Category | Total | ${Object.values(LABEL).join(' | ')} | Determinism | Cost |`, `|---|--:|${'--:|'.repeat(5)}---|---|`,
    ...kinds.map((k) => `| ${k} | ${catalog.capabilities.filter((c) => c.category === k).length} | ${Object.keys(LABEL).map((s) => of(k, s) || '').join(' | ')} | ${cell(catalog.contracts[k].determinism)} | ${catalog.contracts[k].cost} |`), '',
    '## Completeness', '', 'Coverage is a judgement about expressive range, kept in [taxonomy.json](../../spec/capabilities/taxonomy.json). Gap ids are explained in [the audit](EXPRESSIVE_CAPABILITY_AUDIT.md#roadmap).'];
  for (const d of catalog.domains) {
    out.push('', `### ${d.letter}. ${d.name}`, '', '| Family | Coverage | Built from | What is missing | Gaps |', '|---|---|---|---|---|',
      ...d.families.map((f) => `| ${f.name} | ${f.coverage} | ${f.capabilities.map((c) => `\`${c}\``).join(', ') || 'nothing'} | ${cell(f.note ?? '')} | ${(f.gaps ?? []).map((g) => `\`${g}\``).join(', ')} |`));
  }
  const troubled = catalog.capabilities.filter((c) => ['partial', 'undertested', 'planned'].includes(c.status));
  out.push('', '## Everything that is not fully verified', '', '| Capability | Status | Why |', '|---|---|---|', ...troubled.map((c) => `| \`${c.id}\` | ${LABEL[c.status]} | ${cell((c.caveats ?? [c.status === 'planned' ? c.description : 'Nothing automatic observes the result.']).join(' '))} |`));
  const dead = Object.entries(catalog.parameters).filter(([, p]) => ['none', 'plan-only'].includes(p.effect));
  out.push('', '## Schema fields with no effect', '', `${dead.length} of ${Object.keys(catalog.parameters).length} documented parameters:`, '', ...dead.map(([path, p]) => `- \`${path}\`${p.effect === 'plan-only' ? ' (reaches the plan, not the picture)' : ''}`), '');
  return `${out.join('\n')}`;
}
