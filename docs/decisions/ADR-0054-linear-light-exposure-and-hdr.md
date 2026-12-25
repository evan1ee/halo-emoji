# ADR-0054: Linear-light accumulation, exposure curve, and HDR output

- **Status:** Proposed
- **Date:** 2026-12-25
- **Amends:** [ADR-0044](ADR-0044-highlights-keep-their-colour.md) (blending space, exposure, and output range)

## Context

[ADR-0044](ADR-0044-highlights-keep-their-colour.md) kept bright highlights coloured and added dithering so all 34
catalogue recipes sit within the clipping limit on 8-bit displays. However, three limitations remain tracked under
`gap.highlights`:

1. Shapes, sprites, liquids, and bloom are accumulated in gamma-encoded sRGB rather than linear light, which darkens
   mid-tone mixtures and skews additive colour combinations.
2. Exposure is fixed at `1.0` in the final pass; recipes cannot gently breathe or dip exposure across a dramatic beat.
3. Final output is clamped to 8-bit sRGB even on EDR/HDR displays capable of peaks brighter than reference white.

Changing any of these alters every shipped catalogue look, so work may not start until this ADR is accepted and
reviewed side by side against the existing baseline.

## Decision

*Proposed — not yet implemented. No shader, runtime, or shipped recipe is changed while this ADR remains Proposed.*

1. **Linear-light accumulation (`rgba16float`).**
   - Decode recipe sRGB colours and uploaded sRGB emoji/sprite textures to linear light on read, and accumulate shape,
     sprite, liquid, and bloom passes in linear-light `rgba16float` targets.
   - Encode back to sRGB (or extended linear/EDR for HDR surfaces) only in the final tone-map pass.
2. **Optional `stage.camera.exposure` curve.**
   - Add an optional `stage.camera.exposure` scalar curve defaulting to `1.0` and bounded to `0.25…4.0`.
   - Closed-form and deterministic: evaluated purely from `(plan, t)`. When accepted, this adds capability
     `stage.exposure` to `spec/capabilities/registry.json` (bumping `registry` revision and
     `EffectCapabilities.registryRevision`) before runtime changes.
3. **Wide-colour / HDR output when display headroom allows.**
   - On Apple platforms, opt into Extended Dynamic Range (`CAMetalLayer.wantsExtendedDynamicRangeContent`) and scale
     highlights smoothly against `maximumExtendedDynamicRangeColorComponentValue`.
   - On WebGPU, use `toneMapping: { mode: "extended" }` where the browser and display report support.
   - On 8-bit SDR displays, WebGL 2, and Canvas fallbacks, retain the ADR-0044 SDR highlight roll-off curve and
     dithering so output stays clean and deterministic.
4. **Mandatory acceptance gate.**
   - Before enabling linear light, exposure, or HDR output by default, render side-by-side before/after frames of all
     34 catalogue recipes for human approval, and measure GPU time and power on an iPhone 16 reference device
     ([ADR-0016](ADR-0016-platform-minimums-and-performance-targets.md)).

## Alternatives considered

- **Stay in gamma-encoded sRGB permanently.** Keeps existing looks unchanged, but additive light mixing remains
  physically skewed and HDR displays cannot show peaks above reference white.
- **Global ACES/AgX filmic curve.** Produces pleasing cinema roll-off, but desaturates warm fire and native emoji
  faces compared with ADR-0044's selective highlight shoulder.
- **Unconditional HDR output without headroom scaling.** Clips harshly on SDR displays and creates inconsistent
  brightness across devices.

## Consequences

- Once accepted and implemented, every shipped catalogue look will change and require re-baseline review.
- Determinism (`frame = f(plan, t)`) holds across both SDR and HDR paths.
- WebGPU/Metal linear-light targets already use `rgba16float`; WebGL 2 requires `EXT_color_buffer_float` and
  `OES_texture_float_linear`.
- GPU cost and battery impact of HDR output on iPhone 16 remain unmeasured and must be captured before default rollout.
- While status is **Proposed**, no shipped recipe, capability registry entry, or compositor shader is modified.
