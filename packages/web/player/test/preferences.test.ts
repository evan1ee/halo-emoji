import assert from "node:assert/strict";
import { test } from "node:test";
import { loadPreferences, savePreferences, visualIndex, wantsStill } from "../src/preferences.ts";

function store(initial?: string) {
  let value = initial ?? null;
  return { getItem: () => value, setItem: (_: string, next: string) => void (value = next) };
}

test("defaults: motion, full detail", () => {
  assert.deepEqual(loadPreferences(store()), { reduceMotion: false, visual: "full" });
});

test("choices are kept", () => {
  const kept = store();
  savePreferences(kept, { reduceMotion: true, visual: "subtle" });
  assert.deepEqual(loadPreferences(kept), { reduceMotion: true, visual: "subtle" });
});

test("unreadable, unknown or blocked storage gives the defaults", () => {
  for (const saved of ["{", "null", '{"visual":"loud","reduceMotion":"yes"}'])
    assert.deepEqual(loadPreferences(store(saved)), { reduceMotion: false, visual: "full" });
  const blocked = { getItem: () => { throw new Error("blocked"); }, setItem: () => { throw new Error("blocked"); } };
  assert.deepEqual(loadPreferences(blocked), { reduceMotion: false, visual: "full" });
  savePreferences(blocked, { reduceMotion: true, visual: "full" });
});

test("the system's Reduce Motion wins over the reader's choice", () => {
  assert.equal(wantsStill({ reduceMotion: false, visual: "full" }, true), true);
  assert.equal(wantsStill({ reduceMotion: true, visual: "full" }, false), true);
  assert.equal(wantsStill({ reduceMotion: false, visual: "full" }, false), false);
});

test("levels are numbered as the engine reads them", () => {
  assert.deepEqual(["subtle", "balanced", "full"].map((l) => visualIndex(l as "full")), [0, 1, 2]);
});
