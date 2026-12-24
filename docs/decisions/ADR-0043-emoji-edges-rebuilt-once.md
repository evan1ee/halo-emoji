# ADR-0043: Emoji edges are rebuilt once, and full resolution is earned

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0020](ADR-0020-adaptive-frame-rate-and-quality.md) (a step above L0), [ADR-0041](ADR-0041-cinematic-look-of-the-shared-renderer.md)
  (the aura now reads copies of the enlarged picture; `GlyphMips.swift` is gone)

## Context

Apple Color Emoji has no picture of an emoji larger than 160 pixels. A typical lead is shown 3.6 times that large on a 3x screen,
and frames are drawn at 2x at most. Edges came out 2.7 times as soft as the artwork (median of the 34 catalogue recipes, the
`softness` of `EffectImageQuality.swift`), and none was within the proposed limit of 1.5.

## Decision

1. **The artwork is loaded one to one** (`EmojiGlyphCache.artwork`, `GlyphArtwork.swift`): 160 pixels, on whole pixels.
2. **It is enlarged once, on the GPU, when first needed** (`haloCompGlyphFragment`; `glyph.wgsl` on the web), to 768 pixels. At each
   pixel the slope and curve of the colour say how far the nearest edge is, and the colour is read as far from it as if the edge
   were one pixel wide, averaged a little along the edge. Only colours of the artwork are read. Shading that is soft in the artwork is recognised and left soft.
3. **Frames read that picture a level finer than its size asks for**, and the 24 used last are kept (3 MB each).
4. **Full resolution is earned** (`EffectQualityGovernor.sharp`). A show at the top of the ladder whose p95 leaves room for 2.25 times
   the work lets the next show draw at the screen's own 3x, if the thermal state is nominal. An overload takes that back before
   any rung, for at least a minute. Like every step up, it happens only when a show starts.

## Alternatives

- **Rebuild the edges in every frame.** Slightly crisper (27 of 34 at 2x), but 1.4 to 3.7 times the GPU time on a Mac.
- **Sharpen harder.** 28 of 34 at 2x, but faint shading on small faces turned into lines: a moustache on 🕺.
- **Always draw at 3x.** About twice the GPU time on a Mac. In the recorded iPhone 16 runs a third (61 of 183) left room for it.

## Consequences

- Median softness is 1.5 at 2x, where 20 of 34 recipes pass, and 1.0 at 3x, where all do. Drawn perfectly, 2x measures about 1.5.
- GPU time per frame at 2x, on a busy Mac over four recipes: from no change to about a tenth more. **Not measured on a phone:** frame time, the cost of the first
  use of an emoji, memory at 3x, and whether shows reach 3x.
- A thin line that follows an outline, as on 💣, can still show faint beads when magnified.
- Rim light and an emoji's own blur read smaller, softer copies of the picture; from the crisp one the rim broke into dots
  and the blur into stacked outlines.
- Every frame with an emoji changes. No recipe, plan, sound or haptic does.
- The web player matches iOS as before (`packages/web/player/compare`).
- Canvas, the fallback, still draws the old soft picture.
