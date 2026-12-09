# Recipe Versioning

## Purpose

This document defines how the recipe format, the Capability Registry and the runtimes are versioned, so that recipes
written today keep playing, and new recipes fail safely on old runtimes.

## Version lines ([ADR-0009](../decisions/ADR-0009-distribution-and-versioning.md))

| Line | Where it appears | Example | Changes when |
|---|---|---|---|
| **Schema major** | `recipe.schema` | `4` | The structure changes incompatibly. A migrator from the previous major is required |
| **Schema minor** | changelog plus the runtime's `supportedSchema` (for example `4.1`) | `4.1` adds `visual.scene3d` | Optional keys are added |
| **Registry revision** | `registry.registry`; `recipe.requires.registry` | `1` | Capabilities or limits change |
| **Runtime** | SemVer; `recipe.requires.runtime` (`>=0.4`) | `0.4.2` | Packages change |
| **Recipe revision** | `meta.revision` | `7` | The author saves an edit |
| **Variation version** | `EffectVariation.version` | `1` | The variation derivation changes (stored variations are re-derived) |

## Rules

1. **Never play half a recipe.** A runtime that does not support the recipe's schema minor (detected by unknown keys
   failing V2), its `requires.runtime`, its registry revision or any capability plays `requires.fallback`, or nothing,
   and reports why.
2. **Old recipes always play.** Each runtime ships migrators from every earlier schema major: 1, 2 and 3 → 4 now.
   Migration is in memory and lossless (identical plans).
3. **Capabilities are permanent.** A capability may be marked deprecated (with `replacedBy`) but stays playable until
   the next schema major. Its id is never reused.
4. **Authors write the newest schema.** The AI service and the Studio emit only the current major, and set
   `requires.runtime` to the lowest runtime that supports every key and capability used. The service computes this
   from the registry (each capability will carry a `since` runtime version from M2).
5. **Determinism is versioned with the runtime major.** A change that alters the plan for an unchanged recipe and seed
   (for example a bug fix in a motion formula) is a **runtime major** bump and is listed in the changelog under
   "Plan changes".

## Lifecycle of a schema minor

1. ADR (if architectural) → 2. schema + registry + validator rules + tests → 3. iOS runtime → 4. Web runtime (or
registry status `planned` on web) → 5. AI prompt context regenerated → 6. Studio controls.

## Status

**Specified.** Halo's interpreter already implements rule 1 for schemas (`schema > supportedSchema` → refused) and
rule 2 for schemas 1–3 (it reads them natively).
