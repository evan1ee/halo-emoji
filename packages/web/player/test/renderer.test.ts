import assert from "node:assert/strict";
import { test } from "node:test";
import { selectRenderer } from "../src/renderer.ts";

test("selectRenderer prefers WebGPU in auto mode", async () => {
  const result = await selectRenderer(
    undefined,
    async () => "webgpu",
    async () => "webgl2",
  );
  assert.equal(result, "webgpu");
});

test("selectRenderer falls back to WebGL 2 when WebGPU fails in auto mode", async () => {
  const result = await selectRenderer(
    { backend: "auto" },
    async () => { throw new Error("WebGPU is not available"); },
    async () => "webgl2",
  );
  assert.equal(result, "webgl2");
});

test("selectRenderer refuses WebGL 2 fallback when WebGPU is explicitly requested", async () => {
  let calledGL = false;
  await assert.rejects(
    selectRenderer(
      { backend: "webgpu" },
      async () => { throw new Error("no webgpu"); },
      async () => {
        calledGL = true;
        return "webgl2";
      },
    ),
    /no webgpu/,
  );
  assert.equal(calledGL, false);
});

test("selectRenderer selects WebGL 2 directly when requested", async () => {
  let calledGPU = false;
  const result = await selectRenderer(
    { backend: "webgl2" },
    async () => {
      calledGPU = true;
      return "webgpu";
    },
    async () => "webgl2",
  );
  assert.equal(result, "webgl2");
  assert.equal(calledGPU, false);
});

test("selectRenderer reports both errors when neither backend is available", async () => {
  await assert.rejects(
    selectRenderer(
      { backend: "auto" },
      async () => { throw new Error("gpu missing"); },
      async () => { throw new Error("float targets missing"); },
    ),
    /No supported GPU renderer available \(WebGPU: gpu missing; WebGL 2: float targets missing\)/,
  );
});
