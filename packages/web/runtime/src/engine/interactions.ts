/**
 * Deterministic 60 Hz Interaction Solver (mirrors packages/ios/Sources/HaloFXCore/InteractionLibrary.swift).
 * Evaluates multi-emoji actions and relations at composition time, baking poses into CharacterTrack keyframes
 * and emitting an EventTable so `frame = f(script, t)` remains a pure function.
 */
import { clamp, evaluateEase } from '../recipe/curves.ts';
import type { CharacterEase, CharacterKeyframe, CharacterTrack, InteractionEvent } from '../recipe/types.ts';
import { evaluateCharacterPose } from './emoji.ts';

export interface ActionInput {
  id?: string;
  kind: string;
  actor?: string;
  actors?: string[];
  target?: string;
  from?: string;
  to?: [number, number];
  start: number;
  duration: number;
  intensity: number;
  distance?: number;
  emits?: string;
  emitsAt?: number;
  ease?: CharacterEase;
}

export function solveInteractions(
  tracks: CharacterTrack[],
  actions: readonly ActionInput[],
): Record<string, InteractionEvent> {
  const events: Record<string, InteractionEvent> = {};
  if (actions.length === 0 || tracks.length === 0) return events;

  const byId = new Map<string, CharacterTrack>(tracks.map((t) => [t.id, t]));
  const sorted = [...actions].sort((a, b) => a.start - b.start);

  const sampleTrack = (track: CharacterTrack, t: number) => {
    const pose = evaluateCharacterPose(track, clamp(t, track.start, track.end));
    if (pose) return pose;
    const kf = track.keyframes[0]!;
    return {
      x: kf.x,
      y: kf.y,
      scaleX: kf.scaleX,
      scaleY: kf.scaleY,
      rotation: kf.rotation,
      opacity: kf.opacity,
      flipX: kf.flipX,
      emoji: kf.emoji,
    };
  };

  const insertKey = (track: CharacterTrack, kf: CharacterKeyframe) => {
    const existing = track.keyframes.findIndex((k) => Math.abs(k.time - kf.time) < 1e-4);
    if (existing >= 0) track.keyframes[existing] = kf;
    else track.keyframes.push(kf);
    track.keyframes.sort((a, b) => a.time - b.time);
  };

  for (const act of sorted) {
    const start = act.start;
    const dur = Math.max(act.duration, 0.05);
    const end = start + dur;
    const peakU = clamp(act.emitsAt ?? 0.5, 0, 1);
    const peakT = start + dur * peakU;
    const ease = act.ease ?? 'easeInOut';

    const actor = act.actor ? byId.get(act.actor) : undefined;
    const target = act.target ? byId.get(act.target) : undefined;
    const group = (act.actors ?? []).map((id) => byId.get(id)).filter((t): t is CharacterTrack => Boolean(t));

    let evX = 0.5;
    let evY = 0.5;
    const evActors: string[] = [];

    switch (act.kind) {
      case 'interaction.relation.face-each-other': {
        if (group.length >= 2) {
          const a = group[0]!;
          const b = group[1]!;
          const pa = sampleTrack(a, start);
          const pb = sampleTrack(b, start);
          insertKey(a, { ...pa, time: start, flipX: pa.x > pb.x, ease: 'hold' });
          insertKey(b, { ...pb, time: start, flipX: pb.x > pa.x, ease: 'hold' });
          evX = (pa.x + pb.x) * 0.5;
          evY = (pa.y + pb.y) * 0.5;
          evActors.push(a.id, b.id);
        }
        break;
      }

      case 'interaction.action.attack': {
        if (actor) {
          const pa = sampleTrack(actor, start);
          const pb = target ? sampleTrack(target, start) : { x: pa.x + 0.18, y: pa.y };
          const dx = pb.x - pa.x;
          const dy = pb.y - pa.y;
          const dist = Math.hypot(dx, dy) || 0.1;
          const reach = (act.distance ?? 0.72) * dist;
          const hitX = pa.x + (dx / dist) * reach;
          const hitY = pa.y + (dy / dist) * reach;
          const dir = dx >= 0 ? 1 : -1;

          insertKey(actor, { ...pa, time: start, ease: 'linear' });
          insertKey(actor, {
            ...pa,
            time: start + dur * 0.25,
            x: pa.x - dir * 0.04 * act.intensity,
            scaleX: pa.scaleX * 0.9,
            scaleY: pa.scaleY * 1.12,
            rotation: pa.rotation - dir * 0.18 * act.intensity,
            ease: 'anticipate',
          });
          insertKey(actor, {
            ...pa,
            time: peakT,
            x: hitX,
            y: hitY,
            scaleX: pa.scaleX * 1.18,
            scaleY: pa.scaleY * 0.88,
            rotation: pa.rotation + dir * 0.24 * act.intensity,
            ease: 'outExpo',
          });
          insertKey(actor, { ...pa, time: end, ease });
          evX = hitX;
          evY = hitY;
          evActors.push(actor.id);
          if (target) evActors.push(target.id);
        }
        break;
      }

      case 'interaction.action.dodge': {
        if (actor) {
          const pa = sampleTrack(actor, start);
          const dir = target && sampleTrack(target, start).x < pa.x ? 1 : -1;
          const dist = act.distance ?? 0.12 * act.intensity;
          insertKey(actor, { ...pa, time: start, ease: 'linear' });
          insertKey(actor, {
            ...pa,
            time: peakT,
            x: pa.x + dir * dist,
            y: pa.y - 0.04 * act.intensity,
            rotation: pa.rotation + dir * 0.22,
            scaleX: pa.scaleX * 0.92,
            scaleY: pa.scaleY * 1.08,
            ease: 'easeOut',
          });
          insertKey(actor, { ...pa, time: end, ease: 'easeInOut' });
          evX = pa.x + dir * dist;
          evY = pa.y;
          evActors.push(actor.id);
        }
        break;
      }

      case 'interaction.action.recoil':
      case 'interaction.action.hit': {
        if (actor) {
          const pa = sampleTrack(actor, start);
          const dir = target && sampleTrack(target, start).x < pa.x ? 1 : -1;
          const dist = act.distance ?? 0.1 * act.intensity;
          insertKey(actor, { ...pa, time: start, ease: 'linear' });
          insertKey(actor, {
            ...pa,
            time: start + dur * 0.3,
            x: pa.x + dir * dist,
            rotation: pa.rotation + dir * 0.35 * act.intensity,
            scaleX: pa.scaleX * 1.16,
            scaleY: pa.scaleY * 0.84,
            ease: 'outExpo',
          });
          insertKey(actor, { ...pa, time: end, x: pa.x + dir * dist * 0.35, ease: 'outBack' });
          evX = pa.x;
          evY = pa.y;
          evActors.push(actor.id);
        }
        break;
      }

      case 'interaction.action.hug': {
        const pair = group.length >= 2 ? [group[0]!, group[1]!] : actor && target ? [actor, target] : [];
        if (pair.length === 2) {
          const [a, b] = pair;
          const pa = sampleTrack(a!, start);
          const pb = sampleTrack(b!, start);
          const midX = (pa.x + pb.x) * 0.5;
          const midY = (pa.y + pb.y) * 0.5;
          insertKey(a!, { ...pa, time: start, ease: 'linear' });
          insertKey(b!, { ...pb, time: start, ease: 'linear' });
          insertKey(a!, { ...pa, time: peakT, x: midX - 0.045, y: midY, rotation: 0.12, scaleX: pa.scaleX * 1.08, ease: 'outBack' });
          insertKey(b!, { ...pb, time: peakT, x: midX + 0.045, y: midY, rotation: -0.12, scaleX: pb.scaleX * 1.08, ease: 'outBack' });
          insertKey(a!, { ...pa, time: end, x: midX - 0.06, y: midY, ease: 'easeInOut' });
          insertKey(b!, { ...pb, time: end, x: midX + 0.06, y: midY, ease: 'easeInOut' });
          evX = midX;
          evY = midY;
          evActors.push(a!.id, b!.id);
        }
        break;
      }

      case 'interaction.action.give':
      case 'interaction.action.receive':
      case 'interaction.action.celebrate': {
        if (actor) {
          const pa = sampleTrack(actor, start);
          const hop = 0.05 * act.intensity;
          insertKey(actor, { ...pa, time: start, ease: 'linear' });
          insertKey(actor, {
            ...pa,
            time: peakT,
            y: pa.y - hop,
            scaleX: pa.scaleX * 1.12,
            scaleY: pa.scaleY * 1.12,
            rotation: pa.rotation + (act.kind === 'interaction.action.give' ? 0.15 : -0.1),
            ease: 'outBack',
          });
          insertKey(actor, { ...pa, time: end, ease: 'easeInOut' });
          evX = pa.x;
          evY = pa.y;
          evActors.push(actor.id);
        }
        break;
      }

      case 'interaction.move.approach':
      case 'interaction.move.retreat':
      case 'interaction.move.jump':
      case 'interaction.move.fly':
      case 'interaction.move.launch': {
        if (actor) {
          const pa = sampleTrack(actor, start);
          let destX = act.to ? act.to[0] : pa.x;
          let destY = act.to ? act.to[1] : pa.y;
          if (!act.to && target) {
            const pb = sampleTrack(target, start);
            const sign = act.kind === 'interaction.move.retreat' ? -1 : 1;
            const frac = act.distance ?? 0.45;
            destX = pa.x + (pb.x - pa.x) * frac * sign;
            destY = pa.y + (pb.y - pa.y) * frac * sign;
          } else if (act.kind === 'interaction.move.jump') {
            destY = pa.y - (act.distance ?? 0.14) * act.intensity;
          }
          insertKey(actor, { ...pa, time: start, ease: 'linear' });
          if (act.kind === 'interaction.move.jump') {
            insertKey(actor, { ...pa, time: peakT, x: (pa.x + destX) * 0.5, y: destY, ease: 'easeOut' });
            insertKey(actor, { ...pa, time: end, x: destX, y: pa.y, ease: 'bounce' });
          } else {
            insertKey(actor, { ...pa, time: end, x: destX, y: destY, ease });
          }
          evX = destX;
          evY = destY;
          evActors.push(actor.id);
        }
        break;
      }

      default: {
        // Generic fallback for any other action: keep deterministic event placement
        if (actor) {
          const pa = sampleTrack(actor, start);
          evX = pa.x;
          evY = pa.y;
          evActors.push(actor.id);
          const u = evaluateEase(ease, 0.5);
          void u;
        }
        break;
      }
    }

    if (act.emits) {
      events[act.emits] = { id: act.emits, time: peakT, x: evX, y: evY, actors: evActors };
    }
  }

  return events;
}
