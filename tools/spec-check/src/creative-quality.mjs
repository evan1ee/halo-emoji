// Recipe quality evaluation (ADR-0032): technical gates that nothing can average away, creative dimensions scored from
// the compiled plan, the rendered frame metrics and the fingerprint, and the diversity gate. Every finding names the
// recipe paths responsible, so a refinement changes those components and keeps the rest.
//
// Pure: the MCP server (tools/mcp-server) gathers the evidence (validation, HaloFXRender plans and renders) and passes it
// in. Thresholds were calibrated on 2026-12-18 against the 30 catalogue recipes rendered with HaloFXRender (dark, seed
// 42); they are proposed until the blind human review confirms them, like the visual gates.

import { imageQuality } from './image-quality.mjs';
import { HALO_EMOJI_GATES } from './visual-gates.mjs';

export const QUALITY = {
  flashCeiling: 0.2, // V1CatalogueTests flash comfort
  syncWindow: 0.06, // every flash >= 0.2 and shake >= 5 has an audio cue this close (V1CatalogueTests)
  cueDrift: 0.25, // cue times may move this much between variation seeds (V1CatalogueTests)
  maxWireBytes: 32 * 1024,
  minDimension: 2, // no creative dimension may score below this
  minMean: 3.2, // and the mean of the scored dimensions must reach this
};

/**
 * Screen presence: how much of the frame the show uses, measured on rendered dark frames between 10 % and 85 % of it.
 * Calibrated on 2026-12-23 on one engine build with the 34 redirected catalogue recipes, their previous versions and the
 * 22 older drafts: 31, 13 and 3 of them pass. `emoji_fight` fails it; `wilting_rose` and `heartbreak` pass as quiet stagings.
 * It measures size and light, not taste: a big, bright and dull effect passes.
 */
export const PRESENCE = {
  minPassed: 5, // of the seven checks below
  heroPx: 170, // median emoji height, on a 390 pt stage
  bodyLit: 0.12, // median lit share
  emptyLit: 0.07, // a frame that lights less than this is empty
  emptyShare: 0.12, // share of the body that may be empty
  peakLit: 0.15,
  bodyEnergy: 0.07, // median energy
  span: 0.29, // median share of the frame inside the lit bounding box
  surge: 0.036, // largest frame-to-frame change
};

export const CREATIVE_DIMENSIONS = ['screen_presence', 'emoji_identity', 'motion', 'temporal_arc', 'visual_impact', 'composition', 'sensory', 'originality'];

const median = (values) => {
  const s = [...values].sort((a, b) => a - b);
  if (!s.length) return 0;
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
};
const round = (x, d = 3) => Math.round(x * 10 ** d) / 10 ** d;

/** A creative dimension: the share of its checks that pass, on 0..5. Checks without evidence are left out, not failed. */
function dimension(checks) {
  const scored = checks.filter((c) => c.pass !== null);
  const passed = scored.filter((c) => c.pass).length;
  const score = scored.length ? round((passed / scored.length) * 5, 1) : null;
  return {
    score,
    checks: checks.map((c) => ({ id: c.id, pass: c.pass, evidence: c.evidence })),
    findings: checks.filter((c) => c.pass === false).map((c) => ({ id: c.id, message: c.fail, paths: c.paths ?? [], strategy: c.strategy })),
  };
}

/** The creative dimension a lost value belongs to, from the first part of its JSON pointer. */
const DIMENSION_OF = [
  [/^\/(audio|haptics)\//, 'sensory'], [/^\/timeline\//, 'temporal_arc'], [/^\/stage\//, 'composition'],
  [/^\/(characters|expressions)\//, 'emoji_identity'], [/^\/(actions|interaction)\/|\/(motion|velocity|forces|forceField|vortices|attractors|stretch)(\/|$)/, 'motion'],
];
const dimensionOf = (path) => DIMENSION_OF.find(([pattern]) => pattern.test(path))?.[1] ?? 'visual_impact';

/** Rendered measures over one theme's frame metrics. */
export function renderedMeasures(metrics) {
  const frames = metrics?.frames ?? [];
  if (!frames.length) return null;
  const duration = metrics.duration ?? Math.max(...frames.map((f) => f.t));
  const energies = frames.map((f) => f.energy);
  const peak = Math.max(...energies);
  const peakFrame = frames.find((f) => f.energy === peak);
  const start = median(frames.filter((f) => f.t <= 0.15 * duration).map((f) => f.energy));
  const end = median(frames.filter((f) => f.t >= 0.9 * duration).map((f) => f.energy));
  const body = frames.filter((f) => f.t >= 0.3 && f.t <= 0.75 * duration);
  const main = frames.filter((f) => f.t >= 0.1 * duration && f.t <= 0.85 * duration);
  const of = (key) => main.map((f) => f[key] ?? 0);
  const motionValues = body.map((f) => f.motion).filter((m) => typeof m === 'number');
  return {
    duration,
    peakEnergy: round(peak, 4),
    peakTime: round(peakFrame?.t ?? 0, 2),
    peakLit: round(Math.max(...frames.map((f) => f.lit)), 4),
    startRatio: round(peak ? start / peak : 0),
    endRatio: round(peak ? end / peak : 0),
    bodyMotion: motionValues.length ? round(median(motionValues), 4) : null,
    maxEmojiPx: round(Math.max(0, ...frames.map((f) => f.emojiHeightPx ?? 0)), 1),
    bodyEmojiPx: round(median(of('emojiHeightPx').filter((h) => h > 0)), 1),
    bodyLit: round(median(of('lit')), 4),
    emptyShare: round(main.length ? main.filter((f) => f.lit < PRESENCE.emptyLit).length / main.length : 1),
    bodyEnergy: round(median(of('energy')), 4),
    bodySpan: main.some((f) => typeof f.boxW === 'number') ? round(median(main.map((f) => (f.boxW ?? 0) * (f.boxH ?? 0)))) : null,
    maxMotion: motionValues.length ? round(Math.max(...frames.map((f) => f.motion ?? 0)), 4) : null,
    emojiAtPeak: round(peakFrame?.emojiHeightPx ?? 0, 1),
  };
}

/**
 * The screen presence checks. A `quiet` staging (a sigh, a goodbye) is judged only on its emoji, which must carry the frame.
 * Returns the checks and whether enough of them pass.
 */
export function presence(measures, staging = 'full', lead = 0) {
  const m = measures, P = PRESENCE;
  const check = (id, ok, evidence, fail, paths) => ({ id, pass: !m || ok === null ? null : ok, evidence: m && evidence, fail, paths, strategy: 'screen-presence' });
  const hero = check('hero-fills-frame', m?.bodyEmojiPx >= P.heroPx, `typical emoji ${m?.bodyEmojiPx}px, wants ${P.heroPx}`, 'The emoji is small for most of the show.', [`/characters/${lead}/scale`, `/characters/${lead}/keyframes`]);
  const checks = staging === 'quiet' ? [hero] : [
    hero,
    check('stage-stays-lit', m?.bodyLit >= P.bodyLit, `typical lit share ${m?.bodyLit}, wants ${P.bodyLit}`, 'Most of the frame is black for most of the show.', ['/visual/layers', '/visual/lights']),
    check('no-empty-stretch', m?.emptyShare <= P.emptyShare, `${m?.emptyShare} of the show is nearly empty, allows ${P.emptyShare}`, 'There are stretches with next to nothing on screen.', ['/visual/layers', '/characters']),
    check('peak-fills-frame', m?.peakLit >= P.peakLit, `peak lit share ${m?.peakLit}, wants ${P.peakLit}`, 'The climax stays small.', ['/visual/layers']),
    check('light-carries', m?.bodyEnergy >= P.bodyEnergy, `typical energy ${m?.bodyEnergy}, wants ${P.bodyEnergy}`, 'The body of the show is dim.', ['/visual/lights', '/visual/layers']),
    check('uses-the-stage', m?.bodySpan === null ? null : m?.bodySpan >= P.span, `the action spans ${m?.bodySpan} of the frame, wants ${P.span}`, 'Everything happens in one small area.', ['/characters', '/visual/layers']),
    check('peak-surges', m?.maxMotion === null ? null : m?.maxMotion >= P.surge, `largest frame change ${m?.maxMotion}, wants ${P.surge}`, 'The climax does not hit: nothing changes much from one frame to the next.', ['/stage/camera', '/visual/layers']),
  ];
  const scored = checks.filter((c) => c.pass !== null);
  const allowed = staging === 'quiet' ? 0 : 7 - P.minPassed;
  const missed = scored.filter((c) => !c.pass).length;
  return { checks, missed, pass: scored.length > 0 && missed <= allowed };
}

/**
 * Evaluate a recipe from gathered evidence.
 *
 * @param {object} evidence
 *   recipe, validation ({ ok, problems, playable }), share ({ problems }) or null,
 *   plan (HaloFXRender inspect, seed s), planRepeat (same seed again), variants (inspect with variation 2, other seeds),
 *   renders ({ dark, light }: HaloFXRender render reports with .metrics/.budget), renderRepeat (dark, same seed),
 *   gates ({ dark, light }: evaluateHaloEmojiEffect results), fingerprint, diversity (diversityReport),
 *   staging ('full', or 'quiet' for an effect meant to be small and still),
 *   losses ([{ message, paths }]: values the runtime is recorded as not playing).
 */
export function evaluateQuality(evidence) {
  const { recipe, validation, plan, planRepeat, variants = [], renders = {}, renderRepeat, gates = {}, fingerprint, diversity, losses = [], staging = 'full' } = evidence;
  const technical = [];
  const gate = (id, pass, detail, paths = []) => technical.push({ id, pass: Boolean(pass), detail, paths });

  gate('T1-valid', validation?.ok, validation?.ok ? 'schema 5 and semantic rules S1–S21 pass' : (validation?.problems ?? []).slice(0, 8).map((p) => `${p.rule} ${p.path}: ${p.message}`).join('; '));
  gate('T2-playable-ios', validation?.playable?.ios, validation?.playable?.ios ? 'every capability is playable on iOS' : 'uses a capability iOS cannot play; never ship half a recipe', ['/requires/capabilities']);
  gate('T3-compiles', plan?.ok, plan?.ok ? `EffectRecipeReader + EffectScript compiled (${plan.duration}s)` : (plan?.problems ?? ['plan unavailable']).join('; '));
  const budget = renders.dark?.budget ?? plan?.budget;
  gate('T4-budget', budget?.pass, budget ? `peak particles ${budget.peakParticles}/${budget.limits?.peakParticles}, soft fill ${budget.peakSoftFill}/${budget.limits?.peakSoftFill}` : 'no budget measured', ['/visual/layers']);
  for (const theme of ['dark', 'light']) {
    const g = gates[theme];
    if (g) gate(`T5-visual-gates-${theme}`, g.failed.length === 0, g.failed.length ? `fails ${g.failed.join(', ')} (Q1 energy ${round(g.energy, 4)}, Q2 dead ${round(g.dead)}, emoji ${round(g.maxEmojiPx, 1)}px${g.clipped ? ', clipped' : ''})` : 'passes Q1, Q2, Q4a, Q4b', g.failed.includes('Q4b') ? ['/characters'] : ['/visual']);
    else gate(`T5-visual-gates-${theme}`, false, `not rendered in ${theme}`);
  }
  const samePlan = plan?.ok && planRepeat?.ok && JSON.stringify(plan) === JSON.stringify(planRepeat);
  const sameRender = renders.dark?.metrics && renderRepeat?.metrics && JSON.stringify(renders.dark.metrics.frames) === JSON.stringify(renderRepeat.metrics.frames);
  gate('T6-deterministic', samePlan && (renderRepeat ? sameRender : true), samePlan ? (renderRepeat ? (sameRender ? 'same seed gives an identical plan and identical rendered frames' : 'same seed rendered different frames') : 'same seed gives an identical plan') : 'same seed gave a different plan');
  if (variants.length >= 2) {
    const [a, b] = variants;
    const sameCount = a.audioCues?.length === b.audioCues?.length && a.haptics?.length === b.haptics?.length;
    let drift = 0;
    if (sameCount) a.audioCues.forEach((c, i) => { drift = Math.max(drift, Math.abs(c.t - b.audioCues[i].t)); });
    gate('T7-variation-stable', sameCount && drift <= QUALITY.cueDrift + 1e-9, sameCount ? `cue drift across per-send seeds ${round(drift)}s (limit ${QUALITY.cueDrift}s)` : 'cue or haptic counts change between per-send seeds', ['/variation', '/audio', '/haptics']);
  }
  const flashes = plan?.flashes ?? [];
  const brightest = Math.max(0, ...flashes.map((f) => f.strength));
  gate('T8-flash-comfort', brightest <= QUALITY.flashCeiling + 1e-9, `brightest flash ${brightest} (ceiling ${QUALITY.flashCeiling})`, ['/visual/washes/flashes', '/fx']);
  const peaks = [...flashes.filter((f) => f.strength >= 0.2).map((f) => f.t), ...(plan?.shakes ?? []).filter((s) => s.amplitude >= 5).map((s) => s.t)];
  const cueTimes = (plan?.audioCues ?? []).map((c) => c.t);
  const unsynced = peaks.filter((t) => !cueTimes.some((c) => Math.abs(c - t) <= QUALITY.syncWindow + 1e-9));
  gate('T9-av-sync', unsynced.length === 0, unsynced.length ? `visual peaks without an audio cue within ${QUALITY.syncWindow}s at ${unsynced.map((t) => round(t, 2)).join(', ')}s` : `${peaks.length} flash/shake peak(s), each with an audio cue within ${QUALITY.syncWindow}s`, ['/audio/tracks', '/visual/washes']);
  const prefs = ['optional', 'preferred'];
  gate('T10-preferences', prefs.includes(recipe?.requires?.audio ?? 'optional') && prefs.includes(recipe?.requires?.haptics ?? 'optional'), 'sound and haptics stay optional/preferred and defer to reader and system settings', ['/requires']);
  const shareProblems = evidence.share?.problems ?? [];
  const wire = shareProblems.find((p) => p.rule === 'W1');
  gate('T11-wire-size', !wire, wire ? wire.message : `fits the ${QUALITY.maxWireBytes / 1024} KB wire limit`);

  // Creative dimensions.
  const fp = fingerprint;
  const dark = renderedMeasures(renders.dark?.metrics);
  const motionTokens = fp?.facets.motion ?? [];
  const heroTokens = motionTokens.filter((t) => t.startsWith('hero:') && t !== 'hero:anchored');
  const archetypes = new Set((fp?.archetypes ?? []).map((a) => a.id));
  const archetypePaths = (id) => fp?.archetypes.find((a) => a.id === id)?.paths ?? [];
  const leadTrack = (plan?.characters ?? []).find((c) => c.role === 'lead') ?? plan?.characters?.[0];
  const leadIndex = Math.max(0, (recipe?.characters ?? []).findIndex((c) => c.id === leadTrack?.id));
  const climaxT = dark?.peakTime ?? (fp ? fp.facets.temporal.climax * fp.facets.temporal.duration : null);
  const cuesNear = (t, w) => cueTimes.some((c) => Math.abs(c - t) <= w);
  const hapticTimes = (plan?.haptics ?? []).map((h) => h.t);
  const sounds = new Set((fp?.facets.audio ?? []).filter((t) => t.startsWith('family:')));
  const directions = Object.values(fp?.facets.spatial.directions ?? {}).filter((v) => v >= 0.1).length;
  const look = fp?.facets.vocabulary.look ?? [];
  const palette = [...(fp?.facets.palette ?? [])].sort((a, b) => b - a);

  // Each kind of value that will not play is one failed check where it was meant to count. A recipe that loses nothing has no
  // such check, so its scores stay what they were.
  const lost = (name) => losses.filter(({ paths }) => dimensionOf(paths[0]) === name).map(({ message, paths }, i) => ({
    id: `plays-as-written${i ? `-${i + 1}` : ''}`, pass: false, evidence: `${paths.length} value(s)`, fail: `Will not play as written: ${message}.`, paths, strategy: 'plays-as-written',
  }));

  const screen = presence(dark, staging, leadIndex);
  const creative = {
    screen_presence: dimension(screen.checks),
    emoji_identity: dimension([
      { id: 'hero-legible', pass: dark ? dark.maxEmojiPx >= 72 : null, evidence: dark && `largest hero ${dark.maxEmojiPx}px`, fail: 'The emoji never reads large: the protagonist is lost in its own effect.', paths: [`/characters/${leadIndex}/scale`], strategy: 'hero-staging' },
      { id: 'hero-at-climax', pass: leadTrack && climaxT !== null ? leadTrack.start <= climaxT + 0.05 && leadTrack.end >= climaxT - 0.05 : null, evidence: leadTrack && `on stage ${leadTrack.start}–${leadTrack.end}s, peak ${climaxT}s`, fail: 'The hero is off stage when the effect peaks.', paths: [`/characters/${leadIndex}`], strategy: 'hero-staging' },
      { id: 'hero-acts', pass: heroTokens.length >= 2, evidence: heroTokens.join(', ') || 'hero only sits', fail: 'Nothing happens to the hero: give it a physical behaviour drawn from its meaning.', paths: [`/characters/${leadIndex}/keyframes`], strategy: 'emoji-behaviour' },
      { id: 'emotional-beat', pass: (fp?.cast.glyphSwaps ?? 0) > 0 || (recipe?.expressions ?? []).length > 0 || heroTokens.some((t) => /lights-up|deforms|squash|changes-face/.test(t)), evidence: `${fp?.cast.glyphSwaps ?? 0} face change(s)`, fail: 'The protagonist has no emotional beat (face change, look, squash or expression).', paths: [`/characters/${leadIndex}/keyframes`], strategy: 'emoji-behaviour' },
      { id: 'not-decorated', pass: !archetypes.has('static-centred-hero') && !archetypes.has('flat-hero'), evidence: [...archetypes].filter((a) => /hero/.test(a)).join(', ') || 'hero carries the story', fail: 'The effect decorates a static emoji instead of happening through it.', paths: [...archetypePaths('static-centred-hero'), ...archetypePaths('flat-hero')].length ? [...archetypePaths('static-centred-hero'), ...archetypePaths('flat-hero')] : [`/characters/${leadIndex}`], strategy: 'emoji-behaviour' },
      ...lost('emoji_identity'),
    ]),
    motion: dimension([
      { id: 'hero-motion-language', pass: heroTokens.length >= 2, evidence: heroTokens.join(', '), fail: 'The hero has at most one kind of movement.', paths: [`/characters/${leadIndex}/keyframes`], strategy: 'motion-language' },
      { id: 'particle-directions', pass: directions >= 2, evidence: JSON.stringify(fp?.facets.spatial.directions ?? {}), fail: 'All particles move the same way.', paths: ['/visual/layers'], strategy: 'motion-language' },
      { id: 'physics', pass: motionTokens.some((t) => t.startsWith('force:') || t.startsWith('particles:')), evidence: motionTokens.filter((t) => t.startsWith('force:') || t.startsWith('particles:')).join(', ') || 'ballistic only', fail: 'Particles are purely ballistic: no drag, wind, vortex, wave or sub-emission gives them material.', paths: ['/visual/layers'], strategy: 'motion-language' },
      { id: 'rendered-motion', pass: dark?.bodyMotion === null || dark === null ? null : dark.bodyMotion >= 0.003, evidence: dark && `median frame motion ${dark.bodyMotion}`, fail: 'The rendered body of the show barely moves (frame-to-frame change below 0.003).', paths: ['/characters', '/visual/layers'], strategy: 'motion-language' },
      { id: 'secondary-motion', pass: motionTokens.some((t) => t.startsWith('cast:') || t.startsWith('camera:')) || look.includes('wash:shakes'), evidence: motionTokens.filter((t) => t.startsWith('cast:') || t.startsWith('camera:')).join(', ') || (look.includes('wash:shakes') ? 'shake' : 'none'), fail: 'No secondary motion (supporting cast, camera or shake) frames the hero\'s action.', paths: ['/stage/camera', '/characters'], strategy: 'motion-language' },
      ...lost('motion'),
    ]),
    temporal_arc: dimension([
      { id: 'anticipation', pass: (fp?.facets.temporal.anticipation ?? 0) >= 1 && !archetypes.has('no-anticipation'), evidence: `${fp?.facets.temporal.anticipation ?? 0} beat(s) before the climax`, fail: 'Nothing builds before the climax.', paths: archetypePaths('no-anticipation').length ? archetypePaths('no-anticipation') : ['/audio/tracks', '/haptics/tracks', `/characters/${leadIndex}/keyframes`], strategy: 'anticipation-climax' },
      { id: 'resolution', pass: (fp?.facets.temporal.aftermath ?? 0) >= 1 && !archetypes.has('long-silent-fade'), evidence: `${fp?.facets.temporal.aftermath ?? 0} beat(s) after the climax`, fail: 'After the climax the show only fades: add an aftermath or resolution beat.', paths: archetypePaths('long-silent-fade').length ? archetypePaths('long-silent-fade') : ['/audio/tracks', `/characters/${leadIndex}/keyframes`], strategy: 'resolution' },
      { id: 'beats', pass: (fp?.facets.temporal.beats ?? 0) >= 4, evidence: `${fp?.facets.temporal.beats ?? 0} distinct sensory beats`, fail: 'Fewer than four distinct beats: the show has no phrasing.', paths: ['/audio/tracks', '/characters'], strategy: 'anticipation-climax' },
      { id: 'rendered-shape', pass: dark ? Math.min(dark.startRatio, dark.endRatio) <= 0.6 : null, evidence: dark && `start ${dark.startRatio}× / end ${dark.endRatio}× of peak energy`, fail: 'Rendered energy is flat from start to end: no arc is visible.', paths: ['/visual/layers'], strategy: 'anticipation-climax' },
      { id: 'settles', pass: dark ? dark.endRatio <= 0.5 : null, evidence: dark && `ends at ${dark.endRatio}× of peak`, fail: 'The show is still at full energy when it ends: it cuts off instead of landing.', paths: ['/visual/layers', '/characters'], strategy: 'resolution' },
      ...lost('temporal_arc'),
    ]),
    visual_impact: dimension([
      { id: 'peak-energy', pass: dark ? dark.peakEnergy >= 2 * HALO_EMOJI_GATES.q1MinEnergy : null, evidence: dark && `peak energy ${dark.peakEnergy}`, fail: 'The brightest moment is dim.', paths: ['/visual/layers', '/visual/lights'], strategy: 'impact' },
      { id: 'peak-coverage', pass: dark ? dark.peakLit >= 0.08 : null, evidence: dark && `peak lit share ${dark.peakLit}`, fail: 'The peak lights under 8% of the stage.', paths: ['/visual/layers'], strategy: 'impact' },
      { id: 'cinematic-tools', pass: look.some((t) => t.startsWith('pass:') || t.startsWith('lights:') || t.startsWith('wash:')), evidence: look.filter((t) => /^(pass|lights|wash):/.test(t)).join(', ') || 'none', fail: 'No pass, light or wash shapes the climax.', paths: ['/visual/passes', '/visual/lights', '/visual/washes'], strategy: 'impact' },
      { id: 'depth', pass: look.filter((t) => t.startsWith('depth:')).length >= 2, evidence: look.filter((t) => t.startsWith('depth:')).join(', '), fail: 'Everything is drawn on one depth layer.', paths: ['/visual/layers'], strategy: 'composition-hierarchy' },
      { id: 'deliberate-palette', pass: palette.length ? palette.slice(0, 3).reduce((a, b) => a + b, 0) >= 0.6 : null, evidence: palette.length && `top three hues hold ${round(palette.slice(0, 3).reduce((a, b) => a + b, 0))}`, fail: 'The palette is scattered across many hues.', paths: ['/visual/layers'], strategy: 'palette' },
      ...lost('visual_impact'),
    ]),
    composition: dimension([
      { id: 'particle-headroom', pass: budget ? budget.peakParticles <= 0.6 * (budget.limits?.peakParticles ?? 500) : null, evidence: budget && `${budget.peakParticles} peak particles`, fail: 'Near the particle budget: crowded, and expensive on device.', paths: ['/visual/layers'], strategy: 'composition-hierarchy' },
      { id: 'fill-headroom', pass: budget ? budget.peakSoftFill <= 0.5 * (budget.limits?.peakSoftFill ?? 12) : null, evidence: budget && `soft fill ${budget.peakSoftFill}`, fail: 'Soft fill covers too many screens: haze hides the hero.', paths: ['/visual/layers'], strategy: 'composition-hierarchy' },
      { id: 'hero-clear-at-peak', pass: dark ? dark.emojiAtPeak >= HALO_EMOJI_GATES.q4bMinEmojiPixels : null, evidence: dark && `hero ${dark.emojiAtPeak}px in the peak frame`, fail: 'The hero is missing or tiny in the peak frame.', paths: [`/characters/${leadIndex}`], strategy: 'hero-staging' },
      { id: 'layer-economy', pass: (() => { const n = (recipe?.visual?.layers ?? []).length + (recipe?.fx ?? []).length; return n >= 3 && n <= 24; })(), evidence: `${(recipe?.visual?.layers ?? []).length} layers, ${(recipe?.fx ?? []).length} fx cues`, fail: 'Too few layers to build a scene, or so many that nothing leads.', paths: ['/visual/layers'], strategy: 'composition-hierarchy' },
      { id: 'no-generic-layout', pass: !archetypes.has('screen-rain') && !archetypes.has('sparkle-halo'), evidence: [...archetypes].filter((a) => a === 'screen-rain' || a === 'sparkle-halo').join(', ') || 'specific layout', fail: 'A generic layout carries the scene (screen-wide rain or a sparkle halo).', paths: [...archetypePaths('screen-rain'), ...archetypePaths('sparkle-halo')].length ? [...archetypePaths('screen-rain'), ...archetypePaths('sparkle-halo')] : ['/visual/layers'], strategy: 'composition-hierarchy' },
      ...lost('composition'),
    ]),
    sensory: dimension([
      { id: 'audio-phrased', pass: cueTimes.length >= 3, evidence: `${cueTimes.length} audio cue(s)`, fail: 'Fewer than three sound cues: the sound does not tell the story.', paths: ['/audio/tracks'], strategy: 'sound-identity' },
      { id: 'audio-at-climax', pass: climaxT === null ? null : cuesNear(climaxT, 0.15), evidence: climaxT !== null && `peak ${climaxT}s`, fail: 'No sound lands on the visual peak.', paths: ['/audio/tracks'], strategy: 'sound-identity' },
      { id: 'haptic-at-climax', pass: climaxT === null ? null : hapticTimes.some((t) => Math.abs(t - climaxT) <= 0.15), evidence: `${hapticTimes.length} haptic event(s)`, fail: 'No haptic lands on the visual peak.', paths: ['/haptics/tracks'], strategy: 'haptic-meaning' },
      { id: 'sound-palette', pass: sounds.size >= 2, evidence: [...sounds].join(', '), fail: 'One family of sound for the whole show.', paths: ['/audio/tracks'], strategy: 'sound-identity' },
      { id: 'haptics-follow-beats', pass: hapticTimes.length ? hapticTimes.filter((t) => cuesNear(t, 0.1)).length / hapticTimes.length >= 0.6 : null, evidence: hapticTimes.length && `${hapticTimes.filter((t) => cuesNear(t, 0.1)).length}/${hapticTimes.length} haptics on a sound beat`, fail: 'Haptics fire away from the sound beats.', paths: ['/haptics/tracks'], strategy: 'haptic-meaning' },
      ...lost('sensory'),
    ]),
  };
  if (diversity) {
    const s = diversity.maxSimilarity;
    let base = s < 0.55 ? 5 : s < 0.62 ? 4 : s < 0.7 ? 3 : s < 0.8 ? 2 : 1;
    base = Math.max(1, base - Math.floor(archetypes.size / 2));
    creative.originality = {
      score: base,
      checks: [{ id: 'nearest-composition', pass: diversity.verdict === 'distinct', evidence: `${diversity.nearest[0]?.id ?? '—'} at ${s}` }],
      findings: diversity.verdict === 'distinct' && archetypes.size < 2 ? [] : [{ id: 'originality', message: [...diversity.advice, ...(fp?.archetypes ?? []).map((a) => a.message)].join(' '), paths: (fp?.archetypes ?? []).flatMap((a) => a.paths), strategy: 'composition-strategy' }],
    };
  }

  const scored = Object.values(creative).map((d) => d.score).filter((v) => v !== null);
  const mean = scored.length ? round(scored.reduce((a, b) => a + b, 0) / scored.length, 2) : 0;
  const lowDims = Object.entries(creative).filter(([k, d]) => k !== 'screen_presence' && d.score !== null && d.score < QUALITY.minDimension).map(([k]) => k);
  const technicalFailures = technical.filter((g) => !g.pass);

  const declaredRemix = new Set((recipe?.meta?.lineage ?? []).map((l) => l.id));
  const diversityBlocking = diversity && (diversity.verdict === 'duplicate' || (diversity.verdict === 'similar' && !declaredRemix.has(diversity.nearest[0]?.id)));

  const blocking = [
    ...technicalFailures.map((g) => `${g.id}: ${g.detail}`),
    ...lowDims.map((k) => `creative ${k} ${creative[k].score} < ${QUALITY.minDimension}`),
    ...(dark && !screen.pass ? [`creative screen_presence: ${screen.checks.filter((c) => c.pass === false).map((c) => `${c.id} (${c.evidence})`).join('; ')}`] : []),
    ...(mean < QUALITY.minMean ? [`creative mean ${mean} < ${QUALITY.minMean}`] : []),
    ...(diversityBlocking ? [`diversity: ${diversity.verdict} to ${diversity.nearest[0].id} (${diversity.maxSimilarity})${diversity.verdict === 'similar' ? '; declare it in meta.lineage if it is a deliberate remix' : ''}`] : []),
  ];

  // The weakest dimensions first, each with the components to change.
  const weakest = Object.entries(creative)
    .filter(([, d]) => d.score !== null && d.findings.length)
    .sort((a, b) => a[1].score - b[1].score)
    .map(([k, d]) => ({ dimension: k, score: d.score, findings: d.findings }));

  return {
    accepted: blocking.length === 0,
    staging,
    blocking,
    technical: { pass: technicalFailures.length === 0, gates: technical },
    creative: { mean, thresholds: { minDimension: QUALITY.minDimension, minMean: QUALITY.minMean }, dimensions: creative },
    diversity: diversity ? { verdict: diversity.verdict, maxSimilarity: diversity.maxSimilarity, nearest: diversity.nearest, advice: diversity.advice } : null,
    rendered: dark,
    // Advisory, so beside the verdict and not in it.
    imageQuality: imageQuality(renders.dark?.metrics, recipe),
    weakest,
    humanReview: {
      required: ['blind_recognizability'],
      note: 'Automated scores measure structure, timing and rendered light; they cannot tell whether the effect reads as its idea. Before a library or examples publish a person must watch it with the name hidden (docs/quality/HALO_EMOJI_ACCEPTANCE.md).',
    },
  };
}

/** Score deltas between two evaluations (by dimension), for compare_recipes. */
export function compareEvaluations(before, after) {
  const dims = {};
  for (const k of CREATIVE_DIMENSIONS) {
    const a = before?.creative?.dimensions?.[k]?.score; const b = after?.creative?.dimensions?.[k]?.score;
    if (a !== undefined || b !== undefined) dims[k] = { before: a ?? null, after: b ?? null, delta: a !== undefined && b !== undefined && a !== null && b !== null ? round(b - a, 1) : null };
  }
  return {
    accepted: { before: before?.accepted ?? null, after: after?.accepted ?? null },
    mean: { before: before?.creative?.mean ?? null, after: after?.creative?.mean ?? null },
    dimensions: dims,
    // Lower is better for each; null where a side was not measured.
    image: Object.fromEntries(['softness', 'burnedPeak', 'burnedSeconds', 'strobes'].map((k) => {
      const of = (e) => { const v = e?.imageQuality?.measures?.[k] ?? null; return Array.isArray(v) ? v.length : v; };
      return [k, { before: of(before), after: of(after) }];
    })),
    fixed: (before?.blocking ?? []).filter((b) => !(after?.blocking ?? []).includes(b)),
    introduced: (after?.blocking ?? []).filter((b) => !(before?.blocking ?? []).includes(b)),
  };
}
