// Tracks pointer input on the stage canvas and classifies tap, longPress, and drag matching EffectPlayer.swift.
export type GestureKind = "tap" | "longPress" | "drag";
export interface GestureEvent {
  kind: GestureKind;
  x: number;
  y: number;
  strength: number;
}

interface PressState {
  startMs: number;
  startX: number;
  startY: number;
  lastX: number;
  lastY: number;
  lastMs: number;
  lastDragMs: number;
  dragged: boolean;
}

export function createGestureTracker(onGesture: (event: GestureEvent) => void) {
  let press: PressState | undefined;
  return {
    down(x: number, y: number, nowMs: number) {
      press = { startMs: nowMs, startX: x, startY: y, lastX: x, lastY: y, lastMs: nowMs, lastDragMs: -Infinity, dragged: false };
    },
    move(x: number, y: number, nowMs: number) {
      if (!press) return;
      const moved = Math.hypot(x - press.startX, y - press.startY);
      if (moved > 10) {
        press.dragged = true;
        if (nowMs - press.lastDragMs > 60) {
          const dt = Math.max((nowMs - press.lastMs) / 1000, 0.008);
          const speed = Math.hypot(x - press.lastX, y - press.lastY) / dt;
          onGesture({ kind: "drag", x, y, strength: Math.min(1, Math.max(0.2, speed / 1500)) });
          press.lastDragMs = nowMs;
        }
      }
      press.lastX = x;
      press.lastY = y;
      press.lastMs = nowMs;
    },
    up(x: number, y: number, nowMs: number) {
      const current = press;
      press = undefined;
      if (!current || current.dragged) return;
      const heldS = (nowMs - current.startMs) / 1000;
      if (heldS >= 0.35) {
        onGesture({ kind: "longPress", x, y, strength: Math.min(1, Math.max(0.2, heldS / 1.2)) });
      } else {
        onGesture({ kind: "tap", x, y, strength: 0.6 });
      }
    },
    cancel() {
      press = undefined;
    },
  };
}
