import assert from "node:assert/strict";
import { test } from "node:test";
import { createSound } from "../src/sound.ts";

function fake() {
  const log: string[] = [];
  const context = {
    resume: async () => {},
    destination: {},
    createBuffer: (_: number, length: number, rate: number) => ({ duration: length / rate, copyToChannel: () => {} }),
    createBufferSource: () => ({
      connect: () => {},
      start: (_: number, offset: number) => log.push(`start ${offset}`),
      stop: () => log.push("stop"),
    }),
  } as unknown as AudioContext;
  let renders = 0;
  const sound = createSound(() => (log.push("context"), context), () => (renders++, [new Float32Array(44_100), new Float32Array(44_100)]));
  return { sound, log, renders: () => renders };
}

test("off until turned on: no context, no rendering, nothing played", () => {
  const { sound, log, renders } = fake();
  sound.play(0);
  sound.stop();
  assert.deepEqual(log, []);
  assert.equal(renders(), 0);
});

test("once on, plays from where the show is and renders once per show", () => {
  const { sound, log, renders } = fake();
  sound.enable();
  sound.play(0);
  sound.play(0.5);
  assert.deepEqual(log, ["context", "start 0", "stop", "start 0.5"]);
  assert.equal(renders(), 1);
  sound.forget();
  sound.play(0);
  assert.equal(renders(), 2);
});

test("turning it off stops at once; past the end plays nothing", () => {
  const { sound, log } = fake();
  sound.enable();
  sound.play(0);
  sound.disable();
  sound.play(0);
  assert.deepEqual(log, ["context", "start 0", "stop"]);
  sound.enable();
  sound.play(5);
  assert.deepEqual(log, ["context", "start 0", "stop"]);
});

test("a show the rules give no sound plays none", () => {
  const sound = createSound(() => ({ resume: async () => {} }) as unknown as AudioContext, () => undefined);
  sound.enable();
  sound.play(0);
});

test("held back by the browser, it joins the picture where it is, and not at all once stopped", async () => {
  const log: number[] = [];
  let release = () => {};
  const context = {
    state: "suspended",
    resume: () => new Promise<void>((done) => (release = done)),
    destination: {},
    createBuffer: (_: number, length: number, rate: number) => ({ duration: length / rate, copyToChannel: () => {} }),
    createBufferSource: () => ({ connect: () => {}, start: (_: number, offset: number) => log.push(offset), stop: () => {} }),
  } as unknown as AudioContext;
  const sound = createSound(() => context, () => [new Float32Array(441_000), new Float32Array(441_000)]);
  sound.enable();
  const now = performance.now;
  let clock = 1000;
  performance.now = () => clock;
  try {
    sound.play(0.5);
    clock += 2000;
    release();
    await new Promise((done) => setImmediate(done));
    assert.deepEqual(log, [2.5]);
    sound.play(0);
    sound.stop();
    release();
    await new Promise((done) => setImmediate(done));
    assert.deepEqual(log, [2.5]);
  } finally {
    performance.now = now;
  }
});
