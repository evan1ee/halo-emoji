import assert from "node:assert/strict";
import { test } from "node:test";
import type { Engine, Frame } from "../src/engine.ts";
import type { Renderer } from "../src/renderer-types.ts";
import { createHaloEmojiPlayer, type SoundController } from "../src/sdk.ts";

function makeMocks(opts?: {
  missing?: number;
  loadResult?: { ok: true } | { ok: false; fallback?: string };
  systemReduced?: boolean;
}) {
  const calls: string[] = [];
  let lostListener: ((reason: string) => void) | undefined;
  let lost = false;
  let rafSeq = 0;
  const rafQueue = new Map<number, () => void>();
  let clock = 0;
  let disposedCount = 0;

  const engine = {
    recipes: ["lightning_strike", "fallback_show"],
    prepare(id: string, seed: number | bigint, w: number, h: number, still: boolean, _visual: number, variation: number, intensity: string) {
      calls.push(`prepare:${id}:${still}`, `asked:${seed}:${w}x${h}:${variation}:${intensity}`);
      return { missing: opts?.missing ?? 0, duration: 2.0 };
    },
    load() {
      calls.push("load");
      return opts?.loadResult ?? { ok: true };
    },
    prepareLoaded(_seed: number, _w: number, _h: number, still: boolean) {
      calls.push(`prepareLoaded:${still}`);
      return { missing: opts?.missing ?? 0, duration: 1.5 };
    },
    frame(time: number, w: number, h: number, scale: number, light: boolean) {
      calls.push(`frame:${time.toFixed(2)}`, `target:${w}x${h}@${scale}:${light ? "light" : "dark"}`);
      return {} as Frame;
    },
    opacity: () => 1,
    sound: () => undefined,
    interact(kind: string) {
      calls.push(`interact:${kind}`);
      return 1;
    },
    responseSound: () => [new Float32Array([0.2]), new Float32Array([0.2])],
    clearResponses: () => calls.push("clearResponses"),
    setMessage: (text: string) => calls.push(`setMessage:${text}`),
    clearMessage: () => calls.push("clearMessage"),
    emoji: () => "⚡",
    texture: () => new Uint8Array(),
  } as unknown as Engine;

  const renderer: Renderer = {
    backend: "webgl2",
    draw: () => calls.push("draw"),
    waitIdle: async () => {},
    getErrors: () => 0,
    isLost: () => lost,
    onContextLost(listener) {
      lostListener = listener;
      return () => { lostListener = undefined; };
    },
    dispose() {
      disposedCount++;
      calls.push("renderer.dispose");
    },
  };

  const sound: SoundController = {
    enable: () => calls.push("sound.enable"),
    disable: () => calls.push("sound.disable"),
    forget: () => calls.push("sound.forget"),
    play: (offset) => calls.push(`sound.play:${offset}`),
    playBuffer: (ch) => calls.push(`sound.buffer:${ch ? ch[0].length : 0}`),
    stop: () => calls.push("sound.stop"),
  };

  const canvas = {
    width: 0,
    height: 0,
    style: { opacity: "" },
    addEventListener() {},
    removeEventListener() {},
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 390, height: 844 }),
  } as unknown as HTMLCanvasElement;

  const triggerLoss = (reason: string) => {
    lost = true;
    lostListener?.(reason);
  };
  const stepFrame = (ms: number) => {
    clock += ms;
    const entries = [...rafQueue.entries()];
    rafQueue.clear();
    for (const [, cb] of entries) cb();
  };

  return {
    calls,
    canvas,
    engine,
    renderer,
    sound,
    triggerLoss,
    stepFrame,
    getDisposedCount: () => disposedCount,
    options: {
      canvas,
      engine,
      renderer,
      sound,
      systemReducedMotion: () => opts?.systemReduced ?? false,
      requestFrame: (cb: () => void) => {
        const id = ++rafSeq;
        rafQueue.set(id, cb);
        return id;
      },
      cancelFrame: (id: number) => { rafQueue.delete(id); },
      now: () => clock,
      rasterizeText: (_msg: string, w: number, h: number) => new Uint8Array(w * h),
    },
  };
}

test("HaloEmojiPlayer loads catalogue, plays, seeks, handles gestures, and disposes idempotently", async () => {
  const m = makeMocks();
  const player = await createHaloEmojiPlayer(m.options);

  assert.equal(player.backend, "webgl2");
  assert.equal(player.getState().soundEnabled, false);

  const loaded = player.loadCatalogue("lightning_strike", { message: "hi" });
  assert.equal(loaded.duration, 2.0);
  assert.ok(m.calls.includes("setMessage:hi"));
  assert.ok(m.calls.includes("draw"));

  player.setSoundEnabled(true);
  assert.equal(player.getState().soundEnabled, true);
  player.play();
  assert.equal(player.getState().playing, true);
  assert.equal(player.triggerGesture("tap", 100, 200), 1);
  assert.ok(m.calls.includes("sound.buffer:1"));

  m.stepFrame(1000);
  assert.equal(player.getState().time, 1.0);
  m.stepFrame(1500);
  assert.equal(player.getState().playing, false);

  player.seek(0.5);
  assert.equal(player.getState().time, 0.5);

  player.dispose();
  player.dispose();
  assert.equal(m.getDisposedCount(), 1);
  assert.equal(player.getState().disposed, true);
  assert.throws(() => player.play(), /disposed/);
});

test("HaloEmojiPlayer falls back for refused inline recipes and refuses missing capabilities", async () => {
  const fb = makeMocks({ loadResult: { ok: false, fallback: "fallback_show" } });
  const player1 = await createHaloEmojiPlayer(fb.options);
  const res = player1.loadRecipe('{"id":"x"}');
  assert.equal(res.id, "fallback_show");
  assert.equal(res.fellBackFrom, "inline");
  player1.dispose();

  const missing = makeMocks({ missing: 4 });
  const player2 = await createHaloEmojiPlayer(missing.options);
  assert.throws(() => player2.loadCatalogue("lightning_strike"), /cannot draw yet \(4\)/);
  player2.dispose();
});

test("HaloEmojiPlayer honors system Reduce Motion and stops cleanly on context loss", async () => {
  let lostReason = "";
  const m = makeMocks({ systemReduced: true });
  const player = await createHaloEmojiPlayer({
    ...m.options,
    onContextLost: (reason) => { lostReason = reason; },
  });

  const info = player.loadCatalogue("lightning_strike");
  assert.equal(info.still, true);
  player.play();
  assert.equal(player.getState().playing, true);
  assert.equal(player.triggerGesture("tap", 50, 50), 0);

  m.triggerLoss("GPU reset");
  assert.equal(lostReason, "GPU reset");
  assert.equal(player.getState().contextLost, true);
  assert.equal(player.getState().playing, false);
  player.dispose();
});

test("HaloEmojiPlayer passes the message's seed and intensity, the theme and a new stage size to the engine", async () => {
  const m = makeMocks();
  const player = await createHaloEmojiPlayer({ ...m.options, scale: 2, lightMode: true });
  player.loadCatalogue("lightning_strike", { seed: 0xf37bb03bd207b27cn, variation: 1, intensity: "epic" });
  assert.ok(m.calls.includes(`asked:${0xf37bb03bd207b27cn}:390x844:1:epic`));
  assert.ok(m.calls.includes("target:780x1688@2:light"));
  player.setLightMode(false);
  assert.equal(m.calls.filter((call) => call.startsWith("target")).at(-1), "target:780x1688@2:dark");
  player.seek(0.5);
  player.setStage(600, 400, 1);
  assert.equal(m.canvas.width, 600);
  assert.ok(m.calls.includes(`asked:${0xf37bb03bd207b27cn}:600x400:1:epic`));
  assert.equal(player.getState().time, 0.5);
  player.dispose();
});
