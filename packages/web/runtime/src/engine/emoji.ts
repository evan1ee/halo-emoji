/**
 * CharacterTrack evaluation matching packages/ios/Sources/HaloFXCore/EmojiLibrary.swift & EmojiLook.swift.
 * Pure function: evaluateCharacterPose(track, t) -> CharacterPose | null.
 */
import { clamp, evaluateEase, mixColor } from '../recipe/curves.ts';
import type {
  CharacterKeyframe,
  CharacterLook,
  CharacterLookKey,
  CharacterOverlayPose,
  CharacterPose,
  CharacterShadow,
  CharacterTrack,
  CharacterWobble,
} from '../recipe/types.ts';
import { clampExpressionScale, evaluateExpression } from './expressions.ts';

export const PLAIN_LOOK: CharacterLook = {
  skewX: 0,
  skewY: 0,
  tint: { r: 1, g: 1, b: 1, a: 1 },
  tintAmount: 0,
  glow: 0,
  glowColor: { r: 1, g: 0.9, b: 0.6, a: 1 },
  blur: 0,
  wave: 0,
  melt: 0,
};

export function isPlainLook(look: CharacterLook): boolean {
  return (
    Math.abs(look.skewX) +
      Math.abs(look.skewY) +
      look.tintAmount +
      look.glow +
      look.blur +
      look.wave +
      look.melt <
    1e-4
  );
}

export function mixLook(a: CharacterLook, b: CharacterLook, u: number): CharacterLook {
  const m = (x: number, y: number) => x + (y - x) * u;
  return {
    skewX: m(a.skewX, b.skewX),
    skewY: m(a.skewY, b.skewY),
    tint: a.tintAmount < 1e-4 ? b.tint : b.tintAmount < 1e-4 ? a.tint : mixColor(a.tint, b.tint, u),
    tintAmount: m(a.tintAmount, b.tintAmount),
    glow: m(a.glow, b.glow),
    glowColor: a.glow < 1e-4 ? b.glowColor : b.glow < 1e-4 ? a.glowColor : mixColor(a.glowColor, b.glowColor, u),
    blur: m(a.blur, b.blur),
    wave: m(a.wave, b.wave),
    melt: m(a.melt, b.melt),
  };
}

export function evaluateLook(looks: readonly CharacterLookKey[], time: number): CharacterLook {
  if (looks.length === 0) return PLAIN_LOOK;
  if (time <= looks[0]!.time) return looks[0]!.look;
  for (let i = 1; i < looks.length; i++) {
    const b = looks[i]!;
    if (time < b.time) {
      const a = looks[i - 1]!;
      const u = evaluateEase(b.ease, (time - a.time) / Math.max(b.time - a.time, 1e-9));
      return mixLook(a.look, b.look, u);
    }
  }
  return looks[looks.length - 1]!.look;
}

export function evaluateWobbleSquash(wobble: CharacterWobble, time: number): number {
  const dt = time - wobble.time;
  if (dt < 0 || dt >= 1.6) return 0;
  return 0.28 * wobble.amount * Math.exp(-dt * 4.2) * Math.sin(dt * 2 * Math.PI * 5.5);
}

export function evaluateShadowPlacement(
  shadow: CharacterShadow,
  feet: number,
): { y: number; width: number; alpha: number } {
  if (shadow.ground === null) {
    return { y: feet + 0.004, width: 1, alpha: shadow.opacity };
  }
  const height = Math.max(0, shadow.ground - feet);
  const k = Math.max(0, 1 - height / 0.35);
  return { y: shadow.ground, width: 0.45 + 0.55 * k, alpha: shadow.opacity * k };
}

function catmullRom(v0: number, v1: number, v2: number, v3: number, u: number): number {
  const u2 = u * u;
  const u3 = u2 * u;
  return (
    0.5 *
    (2 * v1 +
      (-v0 + v2) * u +
      (2 * v0 - 5 * v1 + 4 * v2 - v3) * u2 +
      (-v0 + 3 * v1 - 3 * v2 + v3) * u3)
  );
}

export function evaluateCharacterPose(track: CharacterTrack, time: number): CharacterPose | null {
  if (track.keyframes.length === 0 || time < track.start || time > track.end) return null;

  let base: CharacterKeyframe;
  const kfs = track.keyframes;
  if (time <= kfs[0]!.time) {
    base = kfs[0]!;
  } else if (time >= kfs[kfs.length - 1]!.time) {
    base = kfs[kfs.length - 1]!;
  } else {
    let idx = 0;
    while (idx + 1 < kfs.length && kfs[idx + 1]!.time < time) idx++;
    const a = kfs[idx]!;
    const b = kfs[idx + 1]!;
    const span = Math.max(b.time - a.time, 1e-9);
    const u = evaluateEase(b.ease, (time - a.time) / span);
    let px = a.x + (b.x - a.x) * u;
    let py = a.y + (b.y - a.y) * u;
    if (track.smoothPath) {
      const p0 = idx > 0 ? kfs[idx - 1]! : a;
      const p3 = idx + 2 < kfs.length ? kfs[idx + 2]! : b;
      px = catmullRom(p0.x, a.x, b.x, p3.x, u);
      py = catmullRom(p0.y, a.y, b.y, p3.y, u);
    }
    base = {
      time,
      x: px,
      y: py,
      scaleX: a.scaleX + (b.scaleX - a.scaleX) * u,
      scaleY: a.scaleY + (b.scaleY - a.scaleY) * u,
      rotation: a.rotation + (b.rotation - a.rotation) * u,
      opacity: a.opacity + (b.opacity - a.opacity) * u,
      flipX: u >= 0.5 ? b.flipX : a.flipX,
      emoji: u >= 0.5 ? b.emoji : a.emoji,
      ease: b.ease,
    };
  }

  let x = base.x;
  let y = base.y;
  let sx = base.scaleX;
  let sy = base.scaleY;
  let rot = base.rotation;
  let opacity = base.opacity;
  let activeEmoji = base.emoji;
  const overlays: CharacterOverlayPose[] = [];

  let exprSX = 1.0;
  let exprSY = 1.0;
  for (const layer of track.expressions) {
    const delta = evaluateExpression(layer, time);
    if (!delta) continue;
    x += delta.dx;
    y += delta.dy;
    exprSX *= delta.scaleXMul;
    exprSY *= delta.scaleYMul;
    rot += delta.dRotation;
    if (delta.glyphOverride) activeEmoji = delta.glyphOverride;
    if (delta.overlay) overlays.push(delta.overlay);
  }
  sx *= clampExpressionScale(exprSX);
  sy *= clampExpressionScale(exprSY);

  let jelly = 0;
  for (const wobble of track.wobbles) jelly += evaluateWobbleSquash(wobble, time);
  if (jelly !== 0) {
    sx *= 1 + jelly;
    sy *= 1 / (1 + jelly);
  }

  let blendFrom: string | null = null;
  let blend = 1.0;
  for (const change of track.glyphBlends) {
    if (time >= change.start && time < change.end) {
      const u = evaluateEase('easeInOut', (time - change.start) / Math.max(change.end - change.start, 1e-6));
      activeEmoji = change.to;
      blendFrom = change.from;
      blend = u;
      break;
    }
  }

  const age = time - track.start;
  if (track.enterDuration > 0 && age < track.enterDuration) {
    const u = clamp(age / track.enterDuration, 0, 1);
    switch (track.enterStyle) {
      case 'none':
        break;
      case 'fade':
        opacity *= u;
        break;
      case 'pop': {
        const k = evaluateEase('outBack', u);
        sx *= Math.max(k, 0.01);
        sy *= Math.max(k, 0.01);
        break;
      }
      case 'bounce': {
        const k = Math.sin(u * Math.PI * 0.5);
        const squash = 1 + 0.18 * Math.sin(u * Math.PI);
        sx *= Math.max(k * squash, 0.01);
        sy *= Math.max(k / squash, 0.01);
        break;
      }
    }
  }

  const remaining = track.end - time;
  if (track.exitDuration > 0 && remaining < track.exitDuration) {
    const u = clamp(remaining / track.exitDuration, 0, 1);
    switch (track.exitStyle) {
      case 'none':
        break;
      case 'fade':
      case 'bounce':
        opacity *= u;
        break;
      case 'pop': {
        const k = evaluateEase('easeIn', u);
        sx *= Math.max(k, 0.01);
        sy *= Math.max(k, 0.01);
        opacity *= u;
        break;
      }
    }
  }

  return {
    id: track.id,
    emoji: activeEmoji,
    x,
    y,
    scaleX: sx,
    scaleY: sy,
    rotation: rot,
    opacity: clamp(opacity, 0, 1),
    flipX: base.flipX,
    zIndex: track.zIndex,
    anchorX: track.anchorX,
    anchorY: track.anchorY,
    overlays,
    look: evaluateLook(track.looks, time),
    blendFrom,
    blend,
  };
}
