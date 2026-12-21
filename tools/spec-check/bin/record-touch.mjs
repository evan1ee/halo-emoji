#!/usr/bin/env node
// Turns a phone's `-acceptance touches` recording (Documents/acceptance, pulled with devicectl) into
// `spec/conformance/expressive/felt.json`, which the capability catalog grades touch from (ADR-0033).
// Usage: record-touch.mjs <folder> "<device>" "<os>" <date>
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, readJSON } from '../src/load.mjs';
import { judge, movement } from '../src/felt.mjs';

const [folder, device, os, date] = process.argv.slice(2);
if (!date) { console.error('usage: record-touch.mjs <folder> "<device>" "<os>" <date>'); process.exit(2); }
const probes = readJSON('spec/conformance/expressive/probes.json');
const shows = readdirSync(folder).filter((f) => /^touches\d+_.+\.json$/.test(f)).sort().map((f) => JSON.parse(readFileSync(join(folder, f), 'utf8')));
const plans = Object.fromEntries(shows.map((s) => [s.effect, s.authored]));
// Silence is listened to for as long as the longest touch here lasts, at the same moment.
const window = (id) => plans[id]?.[0] ? { t: Math.min(...plans[id].map((h) => h.t)), duration: Math.max(...plans[id].map((h) => h.t + h.duration)) - Math.min(...plans[id].map((h) => h.t)) } : { t: 0.3, duration: 1 };
const plays = {};
for (const s of shows) {
  if (s.effect !== 'silence' && !s.madeTouch) { console.error(`${s.effect}: the phone made no touch`); process.exit(1); }
  const m = movement(s.motion, window(s.effect));
  if (m) (plays[s.effect] ??= []).push(m);
}
const touches = judge(plays, probes);
// Short touches are struck several times in a show (tools/device-harness); the probe has the first of them.
const struck = (id) => (id.startsWith('haptic.style.') || ['haptic.tap', 'haptic.thud', 'haptic.impact'].includes(id) ? plans[id].length : 1);
for (const [id, t] of Object.entries(touches)) Object.assign(t, { perPlay: struck(id) }, { plan: (struck(id) > 1 ? plans[id].slice(0, 1) : plans[id]).map(({ t: at, kind, intensity, sharpness, duration }) => ({ t: at, kind, intensity, sharpness, duration })) });
const out = {
  $comment: 'Recorded by tools/spec-check/bin/record-touch.mjs from a phone\'s accelerometer; do not edit. `moves`: every play moved the phone more than every silence. `differsIn`: measures in which no play overlaps the neighbour it is compared with. Not a judgement of how it feels.',
  device, os, date, silence: { plays: plays.silence.length, peak: Math.round(Math.max(...plays.silence.map((x) => x.peak)) * 100) / 100, rms: Math.round(Math.max(...plays.silence.map((x) => x.rms)) * 100) / 100 },
  touches,
};
writeFileSync(join(ROOT, 'spec/conformance/expressive/felt.json'), `${JSON.stringify(out, null, 1)}\n`);
for (const [id, t] of Object.entries(touches)) console.log(t.observed ? 'observed' : 'NOT     ', id.padEnd(22), JSON.stringify(t.median), t.against ? `vs ${t.against}: ${t.differsIn.join(', ') || 'the same'}` : '');
