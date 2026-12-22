# ADR-0028: Metal soft-fill on by default, with a runtime GPU-budget fallback

- **Status:** Superseded by [ADR-0039](ADR-0039-remove-metal-soft-fill.md)
- **Date:** 2026-12-10
- **Supersedes:** the M6 rule "the Metal soft-fill renderer on by default once device timing passes"
  (`ROADMAP` M6, `METAL_RENDERING`), which made `.automatic` use Metal
  only on a platform and GPU family whose recorded device run passed every measured effect.

## Context

M6 built the Metal soft-fill path with a clean fallback to Canvas, and a static gate for turning it on: a device run
of `HaloFXProfiler.metalTiming` had to pass on all 20 heaviest soft-fill effects. Two runs are recorded
(`docs/performance/evidence/metal_timing.json`):

- Apple M2 Mac (macOS, family 8): 9 of 20 pass.
- iPhone 16 (A18, family 9): 12 of 20 pass. One effect, `tornado_chaos`, needs 14.6 ms of GPU time at p95 (budget 8 ms).
  The seven other failures cost Canvas 0.13–0.76 ms a frame and the Metal path 0.01–0.16 ms more.

So the static gate keeps Metal off everywhere, although on most effects the Metal path costs the CPU less, and on all but
one it fits the GPU budget. Product direction (2026-12-10) is to make Metal the default.

## Decision

1. **`.automatic` uses Metal** wherever a Metal device exists and `EffectFramePlan.coversSoftLayers` holds for the show,
   on iOS and macOS. Elsewhere the whole frame is Canvas, as before. The static per-family gate (`EffectMetalGate`) is
   removed from selection.
2. **A runtime GPU-budget fallback replaces the static gate.** Under `.automatic`, a show whose Metal frames take more than
   the 60 FPS budget of GPU time (8 ms, as `EffectFrameStats`) for **20 presented frames in a row** (about a third of a
   second) is handed to Canvas for the rest of the show, like a GPU error or a stall (`EffectMetalHealth`, reason
   `overBudget`). One slow frame never triggers it. A declined show never returns to Metal.
3. **`.metal` stays an explicit choice** that never declines for budget (only for errors, stalls or no device), for
   profiling and tests. **`.canvas`** never uses Metal.
4. **Device timing stays recorded** with `tools/device-harness`. It no longer decides selection; `npm run check` reports
   it and fails only on a malformed evidence file.

## Consequences

- Verified on an iPhone 16 (`docs/performance/evidence/metal_fallback.json`, `tools/device-harness -probe-only`):
  `tornado_chaos` and `waterfall` fell back to Canvas at 1.4 s and 1.9 s of the show (on-screen GPU p95 15.1 and
  15.3 ms); `rocket_launch`, `firework_burst` and `inferno_burst` kept Metal to the end at about 60 FPS (GPU p95
  5.2–6.3 ms). On-screen GPU time runs higher than the offscreen timing (`waterfall` measured 6.2 ms offscreen), which
  is why selection measures at run time rather than from the offscreen record.
- The effects that cost slightly more CPU per frame on Metal (at most 0.16 ms) stay on it; the difference is far inside
  the frame budget.
- Canvas and Metal draw the same picture: the parity tests (`EffectMetalRendererTests`) compare them offscreen. A fallback
  mid-show changes the backend, not the picture; it is not pixel-identical, so a reader may see at most one subtle frame
  change.
- The ADR-0020 quality governor (built after this decision) measures the frame either way: a show over budget under
  Metal falls back to Canvas within about a third of a second, before the governor's 2 s overload rule can step down.
- Physical-device verification targets iPhone 16 (Apple GPU family 9); lower families rely on the runtime fallback and are not required for v1.0 release gating.
  reference-device run remains part of the M2/R1 device validation.

## Correction (2026-12-10)

Until this date the player (`EffectPlayer`) never drew the Metal soft layers on iOS. `EffectPassLayer` wrapped the picture
in SwiftUI colour and distortion modifiers (disabled when unused), the Metal surface is a UIKit view, and SwiftUI does not
lay out a platform view inside a shader effect: the surface stayed at size zero and drew nothing, while reporting
nothing wrong. The device evidence above came from `HaloFXMetalFallbackProbe`, which drives the surface without the pass
layer, so it measured the GPU cost correctly but did not exercise the player. Found by the ADR-0020 governor's device run
(GPU time never reached it).

Fixed: `EffectPassLayer` applies the colour and distortion modifiers only to scripts that have such passes (fixed per
show), and the player uses Metal only for scripts without them (`EffectPassLayer.wrapsContent`): 10 of the 15 covered
release effects; `crying_rain`, `rage_burst`, `inferno_burst`, `tornado_chaos` and `energy_shield` draw on Canvas. A
surface that is never laid out now stalls and declines to Canvas instead of drawing nothing. Verified on the iPhone 16
by GPU timings reaching the governor from the player (`waterfall`: p95 16.4 ms); no screenshot comparison was made.
Verified on iOS only; macOS uses the same routing.

## Amendment: the whole-frame compositor (implemented)

`EffectMetalCompositor` draws a whole frame on the GPU: particles, emoji, passes, bloom, dynamic lights and the camera.
One decision, `EffectBackend.pick` (`packages/ios/Sources/HaloFXVisual/EffectBackend.swift`), now chooses the backend for
`EffectPlayer`, `HaloFXProfiler` and the `HaloFXRender` CLI, in this order:

1. **Compositor**, when the configuration allows Metal and the compositor has its own shape for every particle in the show.
   A kind it has no shape for (orb, ray, ribbon, beam, arc, butterfly, balloon, note, glyph, emblem, a tilted ring, a
   defocused flake) sends the whole show elsewhere; it is never drawn as a different shape.
2. **Soft fill** (this ADR's decision), when the show uses none of the cinematic features.
3. **Canvas**, which draws every show, including the camera, dynamic lights, emoji fragments, life curves, stretch and the
   elemental materials. It approximates the elemental shaders with gradients, and chromatic aberration needs the compiled
   shader library.

All 30 Halo Emoji release recipes take the compositor. The runtime fallback above applies to it too. Its GPU time has
**not** been measured on a physical device.

## Alternatives considered

- **Keep the static gate until every effect passes.** Rejected: it keeps Metal off for 19 effects because of one, and its
  "costs no more than Canvas" criterion fails on differences of hundredths of a millisecond.
- **Per-effect allow-list from the device runs.** Rejected: it hard-codes measurements of two devices into selection and
  needs a run per device; the runtime fallback measures every device as it plays.
- **Set the default renderer to `.metal`.** Rejected: `.metal` keeps over-budget shows on the GPU, which would play
  `tornado_chaos` below 60 FPS on an iPhone 16.
