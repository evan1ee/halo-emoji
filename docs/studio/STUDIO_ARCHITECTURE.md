# Studio Architecture

## Purpose

The Studio is where people create, refine and save effects. It lives **inside the Halo app**
([ADR-0011](../decisions/ADR-0011-studio-in-halo-app.md)); Halo FX supplies the engine, validation, composition and
the AI client contract. It is not a separate product.

## Responsibilities

| Studio (Halo) | Halo FX |
|---|---|
| Screens: prompt, preview, timeline, layer list, palette, sound and haptic toggles, save and share | `preview`, `validate`, `optimize`, `compose`, migrator, registry |
| Undo stack of JSON Patches | Patch application and validation |
| Calls to the AI service with the user's session | API contract and diagnostics ([AI_AUTHORING_SPECIFICATION](../ai/AI_AUTHORING_SPECIFICATION.md)) |
| Personal library storage and sync | Recipe format, ids, revisions ([RECIPE_LIBRARY](RECIPE_LIBRARY.md)) |

## Architecture

```mermaid
flowchart TB
  subgraph Halo["Halo app"]
    UI["Studio screens"]
    Store["Draft store<br/>recipe + patch history"]
    Lib["Personal library"]
    AIC["AI client"]
  end
  subgraph FX["Halo FX (on device)"]
    Core["Core: validate · optimize · compose · migrate"]
    Prev["Runtime: preview (silent, loop)"]
  end
  Svc["AI Authoring Service"]
  UI --> Store
  Store -->|every change| Core
  Core -->|diagnostics| UI
  Store --> Prev
  UI --> AIC --> Svc
  Svc -->|recipe / patch| Store
  Store -->|save| Lib
```

## Editing model

1. A draft is a schema 4 recipe plus a list of applied JSON Patches (AI or manual).
2. Every change is validated on device (V0–V5) before preview; problems are shown at the JSON Pointer's control.
3. Preview uses `preview()` (silent by default, looping, fixed seed with a "reshuffle seed" button). Sound and haptics
   can be tried with an explicit toggle, still under the reader's preferences.
4. Save assigns `meta.revision` + 1 and stores the recipe in the personal library.

## Offline behaviour

Editing, validation, preview, composition by hand and optimisation work offline. Only prompting (generate, evolve,
vary, AI compose) needs the network.

## Status

**Specified** (M5). Depends on M2 (iOS API) and M4 (AI service).

## Extension points

Timeline scrubbing with the closed-form plan (any `t` renders directly), side-by-side seed comparison, a
"platform badge" per capability from the registry, sharing via [ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md).

Saving, remixing, resharing, reporting and attribution follow [RECIPE_SHARING](RECIPE_SHARING.md).
