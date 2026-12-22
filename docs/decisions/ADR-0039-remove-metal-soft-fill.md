# ADR-0039: One Metal backend: remove soft fill, keep the compositor and the Canvas fallback

- **Status:** Accepted
- **Date:** 2026-12-22
- **Supersedes:** [ADR-0028](ADR-0028-metal-soft-fill-on-by-default.md)

## Context

ADR-0028 made the Metal soft-fill renderer (glows, smoke, bokeh, sparks and the light layer on the GPU, the rest on Canvas)
the default. Its amendment added the whole-frame compositor, which `EffectBackend.pick` tries first. Since then:

- No shipped show reached soft fill: all 34 catalogue recipes are drawn by the compositor, as were the 21 drafts and the
  11 examples when checked.
- A host recipe could reach it only with a front-layer shape the compositor has no shape for (clip-art emblems, lettering).
  Schema 5 refuses lettering glyphs (S18).
- The device timing harness timed only catalogue shows soft fill covered, so it timed nothing.

## Decision (implemented)

1. **Two backends.** `.automatic` and `.metal` use `EffectMetalCompositor` where it has a shape for every particle
   (`packages/ios/Sources/HaloFXVisual/EffectBackend.swift`). Every other show is drawn whole on Canvas, which draws the
   same picture.
2. **The runtime fallback stays**, unchanged from ADR-0028: under `.automatic`, 20 presented frames in a row over 8 ms of
   GPU time, a run of GPU errors or a stall hands the rest of the show to Canvas
   (`packages/ios/Sources/HaloFXVisual/EffectMetalHealth.swift`). `.metal` never declines for budget; `.canvas` never uses
   Metal.
3. **`render.metal.softfill` is deprecated**, not removed (capability IDs are permanent). It was an engine capability that
   no recipe could require.
4. **The static device-timing record is gone** (`metal_timing.json` and its `npm run check` report).
   `docs/performance/evidence/metal_fallback.json` stays as the record of ADR-0028's on-device check.

## Consequences

- A host recipe with an emblem now draws on Canvas. The CPU cost of that change was not measured.
- The compositor's GPU time has **not** been measured on a physical device. `tools/device-harness -probe-only` and the
  quality governor (ADR-0020) are the ways to measure it.
