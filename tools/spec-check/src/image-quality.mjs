// Image quality: how well the picture itself is made, whatever the idea. Three advisory checks over what HaloFXRender measures
// on rendered frames (packages/ios/Sources/HaloFXVisual/EffectImageQuality.swift). They never accept or refuse a recipe and
// enter no score: two of the three faults are the engine's, and a recipe could only avoid them by shrinking or slowing its
// emoji, which would make it worse. They say what the picture lacks and give engine work a number to move.
//
// Limits proposed on 2026-12-24 from the 34 catalogue recipes on one Mac; no person has confirmed them.

export const IMAGE = {
  softness: 1.5, // edges on a 3x screen may be this many times softer than the emoji's own artwork; drawn at 2x, 1.5 is as good as it gets
  burnedPeak: 0.05, // share of the stage that may be burned to flat white in the worst frame
  burned: 0.01, // a frame with more burned than this counts toward the time below
  burnedSeconds: 0.5, // a hit may burn out; it may not stay so for longer than this
  step: 12, // points an emoji may move between two frames at 60 fps before its edges are seen apart
  run: 6, // this many such steps in a row (0.1 s) read as strobing; fewer are a pop or a hit
};

const FRAME = 1 / 60;
const round = (x, d = 3) => Math.round(x * 10 ** d) / 10 ** d;

/** Uninterrupted fast movement of one character: `{ character, from, frames, points }`, the longest first. */
export function strobes(steps, limits = IMAGE) {
  const runs = [];
  const open = new Map();
  for (const s of [...steps].filter((x) => x.points >= limits.step).sort((a, b) => a.t - b.t)) {
    const run = open.get(s.character);
    if (run && s.t - run.last < 1.5 * FRAME) Object.assign(run, { last: s.t, frames: run.frames + 1, points: Math.max(run.points, s.points) });
    else {
      const started = { character: s.character, from: s.t, last: s.t, frames: 1, points: s.points };
      open.set(s.character, started);
      runs.push(started);
    }
  }
  return runs.filter((r) => r.frames >= limits.run).sort((a, b) => b.frames - a.frames || b.points - a.points)
    .map(({ character, from, frames, points }) => ({ character, from: round(from, 2), frames, points: round(points, 1) }));
}

/** The measures of one dark render's metrics. A value the render did not measure is null, never a pass or a failure. */
export function imageMeasures(metrics, limits = IMAGE) {
  if (!metrics?.frames?.length) return null;
  const { frames, image } = metrics;
  const lit = frames.filter((f) => typeof f.burned === 'number');
  const step = frames.length > 1 ? frames[1].t - frames[0].t : 0;
  const worst = lit.reduce((best, f) => (best === null || f.burned > best.burned ? f : best), null);
  return {
    softness: typeof image?.softness === 'number' ? round(image.softness, 2) : null,
    // Drawn at the screen's full resolution, which the quality governor allows on a phone with room for it. Not judged.
    softnessFull: typeof image?.softnessFull === 'number' ? round(image.softnessFull, 2) : null,
    burnedPeak: worst && round(worst.burned, 4),
    burnedAt: worst && worst.t,
    burnedSeconds: lit.length ? round(lit.filter((f) => f.burned > limits.burned).length * step, 2) : null,
    strobes: Array.isArray(image?.steps) ? strobes(image.steps, limits) : null,
  };
}

/** `cause`: who can fix it, `engine` or `recipe`. `gap`: the entry of `explore_capabilities` with `gaps: true` it belongs to. */
export function imageQuality(metrics, recipe = null, limits = IMAGE) {
  const m = imageMeasures(metrics, limits);
  if (!m) return null;
  const run = m.strobes?.[0];
  const actor = Math.max(0, (recipe?.characters ?? []).findIndex((c) => c.id === run?.character));
  const checks = [
    {
      id: 'sharpness', pass: m.softness === null ? null : m.softness <= limits.softness, cause: 'engine', gap: 'gap.glyph-sharpness',
      evidence: m.softness === null ? 'not measured' : `edges ${m.softness}x as soft as the artwork, wants ${limits.softness}x${m.softnessFull === null ? '' : `; ${m.softnessFull}x at full resolution`}`,
      fail: 'The emoji looks softer than its artwork where the engine draws at 2x. Do not shrink the emoji.', paths: [],
    },
    {
      id: 'clipping', pass: m.burnedPeak === null ? null : m.burnedPeak <= limits.burnedPeak && m.burnedSeconds <= limits.burnedSeconds, cause: 'recipe', gap: 'gap.highlights',
      evidence: m.burnedPeak === null ? 'not measured' : `${round(m.burnedPeak * 100, 1)}% of the stage burned white at ${m.burnedAt}s, wants ${limits.burnedPeak * 100}%; over ${limits.burned * 100}% for ${m.burnedSeconds}s, wants ${limits.burnedSeconds}s`,
      fail: 'Light burns out to flat white and hides colour and shape. Overlap fewer bright layers, or lower the light and bloom there.', paths: ['/visual/layers', '/visual/lights', '/visual/passes'],
    },
    {
      id: 'strobing', pass: m.strobes === null ? null : m.strobes.length === 0, cause: 'engine', gap: 'gap.motion-blur',
      evidence: m.strobes === null ? 'not measured' : run ? `\`${run.character}\` jumps up to ${run.points}pt a frame for ${run.frames} frames from ${run.from}s (${m.strobes.length} such stretch(es))` : 'no fast stretch',
      fail: 'A fast emoji is seen as separate copies. The engine cannot blur it along its path yet: keep the speed the story needs.', paths: run ? [`/characters/${actor}`] : [],
    },
  ];
  return {
    advisory: true,
    note: 'Never blocks and enters no score. `cause: engine` is not for the recipe to fix.',
    measures: m,
    checks: checks.map(({ id, pass, cause, gap, evidence }) => ({ id, pass, cause, gap, evidence })),
    findings: checks.filter((c) => c.pass === false).map(({ id, cause, gap, fail, paths }) => ({ id, message: fail, cause, gap, paths, strategy: 'image-quality' })),
  };
}
