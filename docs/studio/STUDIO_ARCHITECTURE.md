# Studio Architecture

## Purpose

The Studio is where people create, refine and save effects. It lives **inside the Halo app**
([ADR-0011](../decisions/ADR-0011-studio-in-halo-app.md)); Halo FX supplies the engine, validation and composition.
Since [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md) the Studio has no AI client: AI
authoring happens in Claude Code ([AI_ARCHITECTURE](../ai/AI_ARCHITECTURE.md)), and its published recipes reach the
Studio like any other recipe. It is not a separate product.

## Responsibilities

| Studio (Halo) | Halo FX |
|---|---|
| Screens: prompt, preview, timeline, layer list, palette, sound and haptic toggles, save and share | `preview`, `validate`, `optimize`, `compose`, migrator, registry |
| Undo stack of JSON Patches | Patch application and validation |
| Personal library storage and sync | Recipe format, ids, revisions ([RECIPE_LIBRARY](RECIPE_LIBRARY.md)) |

## Architecture

```mermaid
flowchart TB
  subgraph Halo["Halo app"]
    UI["Studio screens"]
    Store["Draft store<br/>recipe + patch history"]
    Lib["Personal library"]
  end
  subgraph FX["Halo FX (on device)"]
    Core["Core: validate · optimize · compose · migrate"]
    Prev["Runtime: preview (silent, loop)"]
  end
  UI --> Store
  Store -->|every change| Core
  Core -->|diagnostics| UI
  Store --> Prev
  Store -->|save| Lib
```

## Editing model

1. A draft is a schema 4 recipe plus a list of applied JSON Patches (AI or manual).
2. Every change is validated on device (V0–V5) before preview; problems are shown at the JSON Pointer's control.
3. Preview uses `preview()` (silent by default, looping, fixed seed with a "reshuffle seed" button). Sound and haptics
   can be tried with an explicit toggle, still under the reader's preferences.
4. Save assigns `meta.revision` + 1 and stores the recipe in the personal library.

## Offline behaviour

Editing, validation, preview, composition by hand and optimisation work offline. Sharing needs the network.

## Status

**Specified** (M5). Depends on M2 (iOS API). Natural-language prompting is out of its scope since
ADR-0029; bringing it into the app would need a new ADR.

## Extension points

Timeline scrubbing with the closed-form plan (any `t` renders directly), side-by-side seed comparison, a
"platform badge" per capability from the registry, sharing via [ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md).

Saving, remixing, resharing, reporting and attribution follow [RECIPE_SHARING](RECIPE_SHARING.md).
