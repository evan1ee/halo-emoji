# Plan: a web renderer that draws the Swift plan

- **Status:** Steps 1, 2, 4, 5 and 8 implemented; step 3 built and awaiting a person's review; step 6 runs locally, not in CI; step 7 built, not yet judged by ear; step 0 not yet measured on a phone. Items marked *spike* are
  experiments, not the web player.
- **Date:** 2026-12-22

## Goal

A web player that shows the 34 catalogue recipes as iOS shows them, by running the same Swift code rather than a
second TypeScript copy of it.

## What the spike showed

- *Spike:* the Swift core builds to WebAssembly and matches all 1,632 catalogue plan hashes under Node.
- *Spike:* it runs in the desktop app's built-in browser; one plan hash (`lightning_strike`) was checked there.
- *Spike:* 14.6 MB raw, 4.3 MB gzip, 2.9 MB Brotli; recipe JSON is about 0.7 MB more.
- *Spike:* about 0.7 to 0.8 s under Node to go from loaded files to one plan in a fresh instance.
- *Spike:* a throwaway Canvas drawing of `lightning_strike` looked close to iOS in three stills.

Not checked: motion, sound, drawing frame rate, a real phone.

## Step 0 result: per-frame calls (*spike*)

One Wasm instance stays alive and returns a frame's shapes on request. All 34 recipes, seed 42, epic intensity,
390×844, high tier, every frame at 60 fps (8,153 frames), including copying the buffer out. All on one Mac.

| Engine | Mean frame, worst recipe | Worst single frame | First compile (loads all recipes) | Later compiles |
|---|---|---|---|---|
| Node | 0.20 ms | 0.72 ms | 566 ms | at most 1.7 ms |
| Desktop app's browser | 0.09 ms | 1.8 ms | 334 ms | at most 1.6 ms |
| Safari, iOS Simulator | 0.08 ms | 1 ms (timer steps are 1 ms) | 487 ms | at most 3 ms |

Copying the buffer took under 0.01 ms on average; the largest frame was 96 KB.

**Limit of this test:** the table comes from a stand-in that emitted roughly as many shapes as iOS.

**With the real drawing module** (the speed test `tools/wasm-frames`, since replaced by `packages/web/player`, calling `HaloFXDraw`, Node on the same Mac, two runs): mean frame
0.10 ms, mean of the worst recipe 0.48 to 0.51 ms, worst single frame 0.8 to 2.3 ms, largest buffer 100 KB. Camera
shake, masks, characters, screen passes and drawing on the GPU are not included, and no phone has been measured, so the
4 ms target is still **not shown**.

## Approach

Share the geometry, port only the GPU layer.

```
recipe → [Swift/Wasm: plan] → [Swift/Wasm: shapes for time t] → [TypeScript + WGSL: draw]
          implemented core      implemented (HaloFXDraw)         planned (ported from Metal)
```

*Implemented:* `packages/ios/Sources/HaloFXDraw` turns a plan and a time into one `FrameList` (shapes, emoji quads,
lights, screen passes, bloom, camera, masks, depth and liquids), and both the Metal compositor and
`packages/web/player` draw from it. `packages/web/player/src/sdk.ts` (`src/index.ts`) provides the programmatic
`HaloEmojiPlayer` lifecycle API with explicit GPU `dispose()` and WebGPU/WebGL 2 context-loss handling.

**Alternative:** send the plan to TypeScript and rewrite the drawing rules there. It avoids touching iOS code, but
keeps two copies of the rules, which is how the current web player drifted.

## What has to be drawn

From the 34 plans at seed 42, normal intensity, 390×844, high tier. Other configurations may use more.

| Group | Contents (recipes using it) |
|---|---|
| Emoji characters | keyframes (34), wobbles (28), shadow (16), ghost (8), glyph blends (7), smooth path (4) |
| Emoji looks | glow (30), tint (15), wave (7), blur (2), skew (2), melt (1) |
| Common particles | glow (21), spark (14), smoke (13), billow smoke (11), confetti (10), ring (10), glyph (8), star (7) |
| Less common | drop, shard, stroke, volumetric flame (5 each), foil confetti, orb (4 each), and 21 more variants (1 to 3 each) |
| Motion | evaluated in Swift, so no separate web work |
| Screen effects | bloom (32), shockwave (4), grade (3), shimmer (3), ripple (2), ring, swirl (1 each) |
| Lights and camera | point lights (34), flashes (6), shake (14), zoom (24), roll, pan, colour fringe (2 to 3 each) |

## Size

Line counts are from the current tree. New-code figures are rough estimates.

| Piece | Source today | Work |
|---|---|---|
| Move shape building into a portable module | about 2,500 lines of Swift | refactor; iOS output must not change |
| Wasm interface: load once, plan, frame buffer | none (*spike* runs as a command) | about 300 to 500 new lines |
| Shaders, Metal to WGSL | 1,275 lines | port |
| Web GPU host: buffers, sprites, passes | about 1,100 lines of Metal host code | about 1,500 lines of TypeScript |
| Emoji and puff/flame textures | iOS caches | about 200 to 400 lines |
| Player, preferences, sound | existing `player.ts` and `audio/` | adapt |
| Retired afterwards | TypeScript compiler, engine and renderer (about 4,000 lines) | delete |

## Order of work

Each step ends with a check that can fail. Stop and rethink if it does.

0. **Feasibility of per-frame calls.** Keep one Wasm instance alive and produce the shape list for one recipe at each
   frame. *Pass:* under 4 ms per frame on a mid-range phone, and the buffer copy is not the main cost.
   *Run on a Mac only; see the result above.*
1. **Decision record (ADR-0040, accepted) and gate change.** *Implemented* (`tools/spec-check/src/portability.mjs`). Wasm as the web core; allow `FoundationEssentials` and `WASILibc` behind
   `#if os(WASI)` in the portability gate; where the shared drawing module lives. *Pass:* `npm run check` passes.
2. **Portable drawing module.** *Implemented.* Move shape building out of `HaloFXVisual`. *Pass:* all Swift tests pass and iOS
   keyframes for all 34 recipes match the ones rendered before the move.
   Result: all tests pass on macOS and the iOS Simulator. Of 408 compositor keyframes (dark and light), 30 differ, by
   at most 3 pixels each at 1/255. Of 408 Canvas keyframes, 28 differ, by at most 2/255.
3. **First full path: `lightning_strike`.** Shapes, sprites, emoji, bloom, camera. *Pass:* side-by-side frames and
   motion reviewed by a person.
   *Built* (`packages/web/player`); **the review by a person is open**. At 36 times across the show, at 2×, against the
   iOS compositor on the same Mac: worst mean difference 0.03 of 255, no pixel more than 24 levels off. A frame took
   3.4 ms on average and 8.7 ms at worst from call to GPU done, in the desktop app's browser on that Mac. This is not
   the phone measurement of step 0. All 408 iOS keyframes are byte-identical after moving the rules into `FrameList`.
4. **Accessibility and safety.** Reduce Motion (a still at the plan's `posterTime`, no flashes or shakes), sound off
   by default until a user gesture, density preference. *Pass:* tests for each. No public demo before this step.
   *Implemented* for Reduce Motion and density: the engine's own `ExperiencePreferenceResolver` and
   `HaloFXDraw/StillPicture.swift`, tested in `StillPictureTests` and `packages/web/player/test`. The player makes no
   sound until its Sound box is ticked (step 7).
5. **Cover the rest in groups:** common particles, then emoji looks, then less common particles, then screen effects.
   A recipe is enabled only when everything it needs is drawn; otherwise it plays its fallback or nothing.
   *Implemented* (`packages/web/player`): all 34 draw, as do masks, depth, liquids, blades, chains and elemental
   materials, which only other recipes use. Per-send variation, pointer gestures (`tap`, `longPress`, `drag`), and
   optional message-formed text (`?message=...`) are wired; `compare/capabilities.mjs` now proves 305 of 305 tested
   capabilities against iOS. Still unmeasured: touch (no browser haptics), deprecated emblems, and quality tiers. Still refused:
   passes that move a host app's content, emblems and lettering glyphs. The slowest of the 34 averaged 4.8 ms a frame at 780×1688 and the worst
   single frame took 20 ms, in the desktop app's browser on a Mac.
6. **Image comparison gate.** Render fixed times for all 34 on both platforms and compare with a tolerance set from
   the reviewed frames. *Pass:* runs in CI.
   *Implemented* as a local check (`packages/web/player/compare`), **not in CI** (decided 2026-12-23): hosted macOS
   runners were often not assigned, and the one CI run that compared differed on all 34 recipes while the same recipes
   match on a developer's Mac; the cause was not found. `.github/workflows/web.yml` only builds the engine. The limits
   were set from measured differences, since no frames have been reviewed. Results are in the player's README.
7. **Sound.** Either compile `HaloFXAudio`'s synthesis to Wasm or keep the web synth; decide by listening.
   *Built:* `HaloFXAudio` is compiled in, so iOS and web share one synthesiser. All 34 render, the slowest in 79 ms, peak
   0.79. **Nobody has listened to it.**
8. **Retire the TypeScript path** and update capability statuses and docs.
   *Implemented:* there is nothing to delete, because the TypeScript compiler and renderer were never merged. Web
   capability statuses stay `planned` until the reviews above are done.

## Risks

| Risk | Effect | Response |
|---|---|---|
| Per-frame Wasm work is too slow | approach fails | low after step 0; recheck on a phone after step 2 |
| Download size on mobile | slow first effect | preload, cache, serve Brotli; consider splitting later |
| Browsers without WebGPU | nothing plays | *Implemented* WebGL 2 fallback (`packages/web/player/src/renderer-webgl2.ts` + `shaders/webgl2/*.glsl`, requiring `EXT_color_buffer_float` and `OES_texture_float_linear`); otherwise play the fallback or nothing |
| Refactor changes iOS output | regression in the shipping platform | step 2's before-and-after frames |
| Emoji differ between operating systems | frames never match exactly off Apple devices | expected; compare on macOS |
| Swift Wasm toolchain changes | build breaks | pin the Swift and SDK versions |

## Decisions (2026-12-22)

Recorded in [ADR-0040](../decisions/ADR-0040-web-shares-the-swift-core-and-drawing-rules.md), Accepted.

1. Share the drawing rules; do not rewrite them in TypeScript.
2. WebGPU first, then the fallback order of ADR-0002 decision 3.
3. A one-time download of about 3 to 4 MB, compressed, is acceptable.
