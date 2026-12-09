# Web Integration

## Purpose

How a web app (first, Halo web) consumes Halo FX from npm. Today Halo web has its own hand-ported engine in
`web/src/features/effects` (Canvas 2D, 119 choreographies, no recipe interpreter; see the
[audit §5](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#5-web-implementation-v)). The API below is **specified** for M3.

## Packages (planned)

| Package | Contents | Depends on |
|---|---|---|
| `@halo-fx/spec` | Recipe schema, capability registry, conformance vectors (data only) | — |
| `@halo-fx/core` | Parser, migrator, validator, compiler → execution plan, SplitMix and streams, optimiser | spec |
| `@halo-fx/library` | Native web presets (the hand-ported effects) and recipe presets ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) | spec |
| `@halo-fx/runtime-web` | Renderer backends (Canvas 2D, WebGL 2, WebGPU), Web Audio, haptics, orchestrator, `HaloFX` API | core, library |
| `@halo-fx/react` | `<HaloFXPlayer>` and `useHaloFX()` | runtime-web |

Published to GitHub Packages under the `@halo-fx` scope ([ADR-0009](../decisions/ADR-0009-distribution-and-versioning.md)):

```bash
npm install @halo-fx/react @halo-fx/runtime-web
```

## API (specified)

```ts
import { createHaloFX } from "@halo-fx/runtime-web";

const fx = await createHaloFX({ renderer: "auto" /* "webgpu" | "webgl2" | "canvas2d" */ });

const handle = fx.play("fireworks", { seed: 42, intensity: "normal", message: "Happy birthday", target: canvas });
await handle.finished;

fx.playRecipe(recipeJson, { target: canvas, preferences });   // validated first; fallback or nothing if not playable
fx.register(recipeJson, "my.confetti");                        // throws RecipeProblemsError if invalid
fx.preview({ recipe: recipeJson }, { loop: true, target: canvas }); // silent, for editors
fx.stop(handle);                                               // or fx.stop() for all
const report = fx.validate(recipeJson);                        // { valid, problems, playable, estimatedEnd }
```

React:

```tsx
<HaloFXPlayer effect="fireworks" seed={seed} message={text} preferences={prefs} onFinished={done} />
```

## Platform behaviour

| Concern | Behaviour |
|---|---|
| Renderer choice | `auto` picks WebGPU, then WebGL 2, then Canvas 2D, by capability probe ([WEBGPU_RENDERING](../rendering/WEBGPU_RENDERING.md)) |
| Audio | Web Audio; starts only after a user gesture (browser autoplay rules); silent otherwise |
| Haptics | `navigator.vibrate` where available; reported per platform in the registry; never required |
| Reduced motion | `prefers-reduced-motion` maps to the reader's reduce-motion preference unless the app overrides |
| Hidden tab | Pauses on `visibilitychange`; resumes with a shifted clock origin |

## Status

**Specified** (M3). Halo web keeps its current engine until `@halo-fx/runtime-web` plays every preset that Halo uses.
