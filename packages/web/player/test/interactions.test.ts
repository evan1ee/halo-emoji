import assert from "node:assert/strict";
import { test } from "node:test";
import { createGestureTracker, type GestureEvent } from "../src/interactions.ts";
import { createSound } from "../src/sound.ts";

test("classifies quick release as tap", () => {
  const seen: GestureEvent[] = [];
  const tracker = createGestureTracker((e) => seen.push(e));
  tracker.down(100, 200, 1000);
  tracker.up(104, 203, 1120);
  assert.deepEqual(seen, [{ kind: "tap", x: 104, y: 203, strength: 0.6 }]);
});

test("classifies held press as longPress with scaled strength", () => {
  const seen: GestureEvent[] = [];
  const tracker = createGestureTracker((e) => seen.push(e));
  tracker.down(50, 80, 0);
  tracker.up(52, 81, 600);
  assert.equal(seen.length, 1);
  assert.equal(seen[0].kind, "longPress");
  assert.ok(Math.abs(seen[0].strength - 0.5) < 1e-6);
});

test("classifies movement past 10 pt as throttled drag events and suppresses tap", () => {
  const seen: GestureEvent[] = [];
  const tracker = createGestureTracker((e) => seen.push(e));
  tracker.down(0, 0, 0);
  tracker.move(30, 0, 20);
  tracker.move(60, 0, 50); // within 60 ms throttle
  tracker.move(120, 0, 100);
  tracker.up(120, 0, 120);
  assert.equal(seen.length, 2);
  assert.equal(seen[0].kind, "drag");
  assert.equal(seen[1].kind, "drag");
});

test("playBuffer does nothing while sound is disabled", () => {
  let created = 0;
  let started = 0;
  const fakeContext = {
    destination: {},
    resume() { return Promise.resolve(); },
    createBuffer(channels: number, length: number) {
      return {
        duration: length / 44_100,
        channels,
        copyToChannel() {},
      };
    },
    createBufferSource() {
      return {
        buffer: undefined,
        connect() {},
        start() { started++; },
        stop() {},
      };
    },
  } as unknown as AudioContext;
  const sound = createSound(() => (created++, fakeContext), () => undefined);
  sound.playBuffer([new Float32Array(128), new Float32Array(128)]);
  assert.equal(created, 0);
  assert.equal(started, 0);
  sound.enable();
  sound.playBuffer([new Float32Array(128), new Float32Array(128)]);
  assert.equal(created, 1);
  assert.equal(started, 1);
});
