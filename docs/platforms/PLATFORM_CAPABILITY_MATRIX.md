# Platform Capability Matrix

A human summary of `spec/capabilities/registry.json` (revision 3, generated). **The registry is authoritative.** This
table groups its entries.

Status: **recipe** = playable from a schema 4 recipe; **engine** = implemented, but not yet reachable from a recipe on
that platform; **planned**; **unsupported**.

| Family | Count | iOS | Web | Notes |
|---|---:|---|---|---|
| Shapes (`shape.*`) | 29 | recipe | engine | Web has every kind but no recipe interpreter (M3) |
| Shape variants (`shape.<kind>.<variant>`) | 31 | recipe | engine | confetti 15, orb 7, butterfly 4, pixel 2, flake 3 (`HaloFXCore/EffectShapeVariants.swift`, registry revision 5); emblems are listed separately |
| Materials | 7 | recipe | engine | |
| Motions: ballistic, wave, orbit, spring | 4 | recipe | engine | |
| Motions: homing, bounce, figureEight, bezier, gust | 5 | engine | engine | Not exposed to recipes yet |
| Modifiers | 11 | recipe | engine | |
| Washes (backdrop, vignette, flash, shake) | 4 | recipe | engine | |
| Modules: field, shapes ×5, environment ×3 | 9 | recipe | planned | T1 bakes; Web at M3 |
| Passes | 10 | recipe | planned | Need a GPU backend on the web (M6) |
| Timeline: acts, beats, remap, curves | 4 | recipe | planned | |
| Sounds | 52 | recipe | engine | Synthesised; no audio files |
| Acoustic spaces | 4 | recipe | engine | |
| Audio tracks (variants, jitter, envelope, loop) | 1 | recipe | planned | |
| Haptics: tap, thud, swell, flutter, pulse | 5 | recipe | engine | Web: `navigator.vibrate` on/off only; nothing on iOS Safari |
| Haptics: impact, rumble, ramp, pattern, plus 5 impact styles | 9 | recipe | planned | |
| Interaction: tap, longPress, drag | 3 | recipe | planned | |
| Variation profiles | 8 | recipe | engine | The conformance-tested core exists on both |
| Text formation | 1 | recipe | engine | Glyph rasterisation differs per platform |
| Quality tiers | 3 | recipe | planned | |
| Metal soft-fill renderer | 1 | engine | unsupported | Off until device timing passes |
| WebGPU renderer, live GPU simulation, 3D | 3 | planned / unsupported | planned | |

## Haptics in detail

| Ability | iOS (Core Haptics) | Android Chrome (Vibration API) | iOS Safari | Desktop |
|---|---|---|---|---|
| Transient with intensity and sharpness | yes | on/off only | no | no |
| Continuous with parameter curves | yes | fixed-strength duration | no | no |
| Start at an exact host time | yes | approximately (main thread) | — | — |
| Requires a user gesture | no | yes (sticky activation) | — | — |

The Web haptic engine therefore reports `degraded` once recipes play on the web. Recipes never require haptics.
