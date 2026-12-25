import assert from "node:assert/strict";
import { test } from "node:test";
import { textBitmapSize } from "../src/text.ts";

test("textBitmapSize matches EffectTextFormation sampler dimensions", () => {
  assert.deepEqual(textBitmapSize(844), { width: 360, height: 240 });
  assert.deepEqual(textBitmapSize(359), { width: 360, height: 190 });
});
