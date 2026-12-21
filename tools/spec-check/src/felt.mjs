// What a phone's own accelerometer recorded while it played the executed probes of touch (`-acceptance touches` in
// tools/device-harness). It shows that a touch moves the phone, and differently from its neighbour. It does not show that
// it feels good, or that a person can tell the two apart.
import { createHash } from 'node:crypto';

/** Ties a recording to the probe it was made with: a changed probe needs a new recording. */
export const probeKey = (probes, probe) => createHash('sha256').update(JSON.stringify([probes.contexts[probe.context], probe.path, probe.b])).digest('hex').slice(0, 12);

const mean = (v) => v.reduce((a, b) => a + b, 0) / v.length;

/**
 * Movement during a touch, gravity and slow drift removed: `peak` and `rms` in milli-g, `centre` (when the movement is, 0
 * at the start of the touch and 1 at its end) and `quick` (how much it changes from one sample to the next, against its size).
 */
export function movement(motion, { t, duration }) {
  const half = 8, size = motion.map((_, i) => {
    const near = motion.slice(Math.max(0, i - half), i + half + 1);
    return [1, 2, 3].map((axis) => (motion[i][axis] - mean(near.map((s) => s[axis]))) * 1000);
  });
  // A touch rings on a little after its planned end.
  const span = Math.max(duration, 0.1) + 0.15;
  const inside = size.map((v, i) => ({ v, t: motion[i][0] })).filter((s) => s.t >= t - 0.02 && s.t <= t + span);
  if (inside.length < 8) return null;
  const power = inside.map(({ v }) => v[0] ** 2 + v[1] ** 2 + v[2] ** 2), total = power.reduce((a, b) => a + b, 0);
  const steps = inside.slice(1).map(({ v }, i) => v.reduce((a, x, k) => a + (x - inside[i].v[k]) ** 2, 0));
  return { peak: Math.sqrt(Math.max(...power)), rms: Math.sqrt(total / power.length), centre: inside.reduce((a, s, i) => a + ((s.t - t) / span) * power[i], 0) / total, quick: Math.sqrt(steps.reduce((a, b) => a + b, 0) / total) };
}

/** Whether every value of `a` is above, or below, every value of `b`: with six plays each, chance does this once in 462. */
export const apart = (a, b) => Math.min(...a) > Math.max(...b) || Math.max(...a) < Math.min(...b);

const MEASURES = ['peak', 'rms', 'centre', 'quick'];

/** `plays`: `{ id: [movement, …] }` with `silence`, and `<id>.without` or the named neighbour to compare with. */
export function judge(plays, probes) {
  const out = {};
  for (const probe of probes.capabilities.filter((p) => p.id.startsWith('haptic'))) {
    const mine = plays[probe.id];
    if (!mine?.length) continue;
    const other = probe.id === 'haptics.curves' ? 'haptics.curves.without' : probe.id.startsWith('haptic.style.') ? `haptic.style.${probe.a}` : null;
    const moves = ['peak', 'rms'].some((m) => Math.min(...mine.map((x) => x[m])) > Math.max(...plays.silence.map((x) => x[m])));
    const differs = other ? MEASURES.filter((m) => apart(mine.map((x) => x[m]), plays[other].map((x) => x[m]))) : null;
    out[probe.id] = {
      plays: mine.length, observed: moves && (!differs || differs.length > 0), moves, ...(differs ? { against: other, differsIn: differs } : {}),
      median: Object.fromEntries(MEASURES.map((m) => [m, Math.round([...mine].map((x) => x[m]).sort((a, b) => a - b)[Math.floor(mine.length / 2)] * 100) / 100])),
      probe: probeKey(probes, probe),
    };
  }
  return out;
}
