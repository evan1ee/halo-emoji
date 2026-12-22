# ADR-0040: The web runs the Swift core and drawing rules through WebAssembly

- **Status:** Accepted
- **Date:** 2026-12-22
- **Supersedes:** [ADR-0002](ADR-0002-ios-first-native-backends.md), decision 2 (platforms do not share rendering
  code) and the consequence that each platform implements the compiler. Its other decisions stand.
- **Amends:** [ADR-0015](ADR-0015-platform-independent-core.md), decision 1 and amendment 1 (allowed imports).

## Context

ADR-0002 gave each platform its own compiler and renderer, held together by the specification and conformance vectors.
It rejected a shared C++ or Rust core in WebAssembly because of the toolchain, the binary boundary and the absence of a
benefit to the native GPU backends.

The web implementation has since drifted. A review on 2026-12-22 of the web branch (not merged to `main`) against iOS
found that only 3 of 34 catalogue recipes agreed on all compared plan summary fields. Lightning bolts and tornado
debris were missing, several recipes drew far fewer particles, and the player had no Reduce Motion or flash reduction.

A spike on branch `spike/wasm-core` (uncommitted) then tested the rejected idea in another form, with the existing
Swift code as the shared core:

- All 1,632 catalogue plan hashes computed in WebAssembly under Node match the recorded vectors.
- The module is 14.6 MB raw, 4.3 MB gzip and 2.9 MB Brotli. Recipe JSON adds about 0.7 MB.
- Per-frame calls took at most 1.8 ms on one Mac (Node, a Chromium browser and Safari in the iOS Simulator). This used
  a stand-in for the shape builder, drew nothing and ran on no phone.

The measurements and order of work are in [the web renderer plan](../plans/web-renderer.md).

## Decision (planned)

1. **One core.** The web compiles recipes with `HaloFXCore` and `HaloFXLibrary` built for WebAssembly. No second
   recipe compiler is maintained for the web.
2. **One set of drawing rules.** The step that turns a plan and a time into shapes, sprites and passes moves out of
   `HaloFXVisual` into a new portable target, `HaloFXDraw`, which depends only on `HaloFXCore`. iOS and the web both
   call it.
3. **Native GPU layers.** Metal stays on iOS. The web draws the same shape list with WebGPU first. The WebGL 2 and
   Canvas 2D order of ADR-0002 decision 3 stands. A runtime that cannot draw everything a recipe requires plays its
   fallback or nothing.
4. **Portability imports.** In portable targets, `FoundationEssentials` and `WASILibc` are allowed only behind
   `#if os(WASI)`. The WebAssembly build defines the few missing types in one file, with `CGFloat` as `Double` so plans
   match 64-bit platforms. `HaloFXDraw` joins the portable targets and imports no SwiftUI, Metal or CoreGraphics API.
5. **Equality is still the plan.** The plan conformance vectors gain a WebAssembly run in CI. Pixels may differ; a
   tolerance-based frame comparison covers drawing.

## Conditions that would reopen it

- Moving the drawing code changes iOS keyframes and the difference cannot be removed.
- A frame with the real shape builder takes more than 4 ms on a mid-range phone.

## Consequences

- Web users make a one-time download of about 3 to 4 MB, compressed. Accepted on 2026-12-22.
- A drawing rule changes in one place. Web work shrinks to the GPU layer, the host interface and playback.
- iOS rendering code must be refactored, which puts the shipping platform at some risk.
- The web build depends on a pinned Swift WebAssembly SDK, and on Swift for anyone changing the core.
- The TypeScript compiler, engine and renderer in `packages/web/runtime` are retired once the new path covers the
  catalogue. Whether `packages/web/core` stays is not decided here.
- Web capabilities stay `planned` in the registry until they are drawn.
- Audio is not decided: the synthesis may be compiled to WebAssembly or the web synth kept.

## Alternatives considered

- **Keep a TypeScript compiler and renderer (ADR-0002 as it stands).** No download cost and no iOS refactor, but two
  copies of the rules, which have already drifted.
- **Share the core only, and write the drawing rules in TypeScript.** Leaves iOS rendering untouched and fixes the
  plan differences, but keeps two copies of the drawing rules.
- **Precompute plans and ship them as data.** A small web player, but no drafts, custom seeds or custom stage sizes
  without a service.
