/**
 * Compile-time expansion of Schema 5 `templates` and `instances` (including `repeat`, `stagger`,
 * `scale`, `intensity`, `colors`, and time shifting).
 * Mirrors packages/ios/Sources/HaloFXCore/EffectRecipeV5+Templates.swift.
 */

type JsonObj = Record<string, unknown>;

function clone<T>(v: T): T {
  return JSON.parse(JSON.stringify(v)) as T;
}

function pair(v: unknown): [number, number] | null {
  if (Array.isArray(v) && v.length === 2 && typeof v[0] === 'number' && typeof v[1] === 'number') {
    return [v[0], v[1]];
  }
  return null;
}

function addTime(ref: unknown, startOffset: number): unknown {
  if (typeof ref === 'number') return ref + startOffset;
  if (ref && typeof ref === 'object') {
    const o = { ...(ref as JsonObj) };
    if (typeof o.offset === 'number') o.offset += startOffset;
    else o.offset = startOffset;
    return o;
  }
  return startOffset;
}

function shiftCurveParam(param: unknown, startOffset: number): unknown {
  if (param && typeof param === 'object' && Array.isArray((param as JsonObj).curve)) {
    const rows = (param as JsonObj).curve as unknown[][];
    return {
      curve: rows.map((row) => (row.length > 0 ? [addTime(row[0], startOffset), ...row.slice(1)] : row)),
    };
  }
  return param;
}

function scaleParam(param: unknown, factor: number): unknown {
  if (factor === 1) return param;
  if (typeof param === 'number') return param * factor;
  if (param && typeof param === 'object' && Array.isArray((param as JsonObj).curve)) {
    const rows = (param as JsonObj).curve as unknown[][];
    return {
      curve: rows.map((row) => (row.length > 1 && typeof row[1] === 'number' ? [row[0], row[1] * factor, ...row.slice(2)] : row)),
    };
  }
  return param;
}

export function expandTemplates(raw: JsonObj): JsonObj {
  const templates = raw.templates as Record<string, JsonObj> | undefined;
  const instances = raw.instances as JsonObj[] | undefined;
  if (!templates || !Array.isArray(instances) || instances.length === 0) return raw;

  const out = clone(raw);
  const visual = ((out.visual as JsonObj | undefined) ?? {}) as JsonObj;
  out.visual = visual;

  const pushTo = (container: JsonObj, key: string, item: JsonObj) => {
    if (!Array.isArray(container[key])) container[key] = [];
    (container[key] as JsonObj[]).push(item);
  };

  const copies: Record<string, number> = {};

  for (const inst of instances) {
    const name = typeof inst.template === 'string' ? inst.template : null;
    const tpl = name ? templates[name] : null;
    if (!name || !tpl) continue;

    const baseStart = typeof inst.start === 'number' ? inst.start : 0;
    const scale = typeof inst.scale === 'number' ? inst.scale : 1;
    const intensity = typeof inst.intensity === 'number' ? inst.intensity : 1;
    const colors = Array.isArray(inst.colors) && inst.colors.length > 0 ? inst.colors : null;
    const home = pair(inst.at);
    const rep = inst.repeat as JsonObj | undefined;
    const count = Math.max(1, Math.trunc(typeof rep?.count === 'number' ? rep.count : 1));
    let gap = typeof rep?.every === 'number' ? rep.every : 0;
    const gapScale = typeof rep?.gapScale === 'number' ? rep.gapScale : 1;
    const stagger = pair(rep?.stagger) ?? [0, 0];

    let after = 0;
    for (let copy = 0; copy < count; copy++) {
      const num = (copies[name] ?? 0) + 1;
      copies[name] = num;
      const start = baseStart + after;
      after += gap;
      gap *= gapScale;

      const dx = stagger[0] * copy;
      const dy = stagger[1] * copy;
      const moves = dx !== 0 || dy !== 0;
      const middle: [number, number] = home ? [home[0] + dx, home[1] + dy] : [0.5 + dx, 0.5 + dy];
      const stays = !home && !moves && scale === 1;
      const suffix = num > 1 ? `_${num}` : '';

      const movePt = (pt: unknown): unknown => {
        if (stays) return pt;
        const p = pair(pt);
        if (!p) return pt;
        return [middle[0] + (p[0] - 0.5) * scale, middle[1] + (p[1] - 0.5) * scale];
      };

      // Characters
      for (const rawCh of (tpl.characters as JsonObj[] | undefined) ?? []) {
        const ch = clone(rawCh);
        if (typeof ch.id === 'string') ch.id = `${ch.id}${suffix}`;
        ch.start = addTime(ch.start ?? 0, start);
        if (ch.at) ch.at = movePt(ch.at);
        if (scale !== 1) ch.scale = (typeof ch.scale === 'number' ? ch.scale : 1) * scale;
        if (Array.isArray(ch.keyframes)) {
          ch.keyframes = (ch.keyframes as JsonObj[]).map((kf) => {
            const k = clone(kf);
            k.t = addTime(k.t ?? 0, start);
            if (k.at) k.at = movePt(k.at);
            if (scale !== 1) {
              if (typeof k.scale === 'number') k.scale *= scale;
              if (typeof k.scaleX === 'number') k.scaleX *= scale;
              if (typeof k.scaleY === 'number') k.scaleY *= scale;
            }
            return k;
          });
        }
        pushTo(out, 'characters', ch);
      }

      // Layers
      for (const rawLayer of (tpl.layers as JsonObj[] | undefined) ?? []) {
        const layer = clone(rawLayer);
        const emitter = layer.emitter as JsonObj | undefined;
        if (emitter) {
          if (emitter.type === 'point') {
            if (home || moves) emitter.at = [middle[0], middle[1]];
          } else if (moves && emitter.type === 'area') {
            for (const [axis, delta] of [['x', dx], ['y', dy]] as const) {
              if (typeof emitter[axis] === 'number') emitter[axis] = (emitter[axis] as number) + delta;
              else if (pair(emitter[axis])) {
                const p = pair(emitter[axis])!;
                emitter[axis] = [p[0] + delta, p[1] + delta];
              }
            }
          }
        }
        const timing = (layer.timing ?? {}) as JsonObj;
        if (typeof timing.delay === 'number') timing.delay += start;
        else if (pair(timing.delay)) {
          const p = pair(timing.delay)!;
          timing.delay = [p[0] + start, p[1] + start];
        } else {
          timing.delay = start;
        }
        layer.timing = timing;
        if (scale !== 1) {
          if (typeof layer.size === 'number') layer.size *= scale;
          else if (pair(layer.size)) {
            const p = pair(layer.size)!;
            layer.size = [p[0] * scale, p[1] * scale];
          }
        }
        if (colors) layer.colors = clone(colors);
        pushTo(visual, 'layers', layer);
      }

      // Lights
      for (const rawLight of (tpl.lights as JsonObj[] | undefined) ?? []) {
        const l = clone(rawLight);
        l.start = addTime(l.start ?? 0, start);
        if (l.end !== undefined) l.end = addTime(l.end, start);
        if (l.intensity !== undefined) l.intensity = shiftCurveParam(l.intensity, start);
        if (l.radius !== undefined) l.radius = shiftCurveParam(l.radius, start);
        if (home || moves) l.at = [middle[0], middle[1]];
        if (colors) l.color = colors[0];
        pushTo(visual, 'lights', l);
      }

      // Passes
      for (const rawPass of (tpl.passes as JsonObj[] | undefined) ?? []) {
        const p = clone(rawPass);
        p.start = addTime(p.start ?? 0, start);
        if (p.end !== undefined) p.end = addTime(p.end, start);
        if (p.at) p.at = movePt(p.at);
        else if (!stays) p.at = [middle[0], middle[1]];
        if (p.radius !== undefined) p.radius = scaleParam(shiftCurveParam(p.radius, start), scale);
        if (p.strength !== undefined) p.strength = scaleParam(shiftCurveParam(p.strength, start), intensity);
        if (colors) p.colors = clone(colors);
        pushTo(visual, 'passes', p);
      }

      // FX cues
      for (const rawFx of (tpl.fx as JsonObj[] | undefined) ?? []) {
        const f = clone(rawFx);
        f.start = addTime(f.start ?? 0, start);
        if (home || moves) f.at = [middle[0], middle[1]];
        if (scale !== 1) f.scale = (typeof f.scale === 'number' ? f.scale : 1) * scale;
        if (intensity !== 1) f.intensity = Math.min(1, (typeof f.intensity === 'number' ? f.intensity : 1) * intensity);
        if (colors) f.colors = clone(colors);
        pushTo(out, 'fx', f);
      }

      // Audio cues inside template
      const tplAudio = tpl.audio as JsonObj | undefined;
      if (tplAudio && Array.isArray(tplAudio.tracks)) {
        const outAudio = ((out.audio as JsonObj | undefined) ?? { tracks: [] }) as JsonObj;
        out.audio = outAudio;
        for (const tr of tplAudio.tracks as JsonObj[]) {
          const trackCopy = clone(tr);
          if (Array.isArray(trackCopy.events)) {
            trackCopy.events = (trackCopy.events as JsonObj[]).map((ev) => ({
              ...ev,
              t: addTime(ev.t ?? 0, start),
            }));
          }
          pushTo(outAudio, 'tracks', trackCopy);
        }
      }
    }
  }

  return out;
}
