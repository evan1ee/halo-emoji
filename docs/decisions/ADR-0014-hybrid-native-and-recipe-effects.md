# ADR-0014: Hybrid effects: native presets and portable recipes

- **Status:** Accepted; point 1's catalogue role ("first-class, not legacy") superseded by
  [ADR-0025](ADR-0025-curated-first-release-catalogue.md)
- **Date:** 2026-12-09

## Context

Halo ships 128 hand-written choreographies (Swift closures on `EffectStage`, `Library/**`) and 55 JSON recipes
([audit §3.7](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#37-library-v)). Halo web hand-ports 119 of the 128. Converting
every hand-written effect to a recipe would cost a lot, risk visible changes to effects people know, and some effects use
code paths the recipe vocabulary does not express yet.

## Decision

Halo FX is **hybrid**:

1. **Native presets are preserved.** All 128 hand-written effects stay as native code presets in `HaloFXLibrary`,
   with the same ids and identical plans (the M1 gate). They are first-class, not "legacy", and are not deleted or
   rewritten to reach recipe parity.
2. **Recipes are introduced gradually.** New effects are recipes by default. A native preset is converted only when
   the conversion is exact (`plan(native) == plan(recipe)` for the conformance seed set) and there is a reason: the
   web needs it, the Studio should be able to remix it, or the code is a maintenance burden.
3. **One id space.** `play(id)` resolves registered recipes, then recipe presets, then native presets. A preset id
   is either native or recipe on a given platform, never both; the Capability Registry lists preset ids with a
   per-platform `native` / `recipe` / `unavailable` source (added to the registry in M1).
4. **Web keeps its hand-ported presets** as native web presets in `@halo-fx/library` until each one has an exact
   recipe. The 9 effects missing on the web arrive as recipes.
5. Recipes may name a native preset only as `requires.fallback`. They cannot embed or call native code.

## Consequences

- No visible change for Halo users from the hybrid model itself.
- Cross-platform parity for native presets still relies on the hand ports on the web; drift is checked by plan
  hashes where both platforms have the preset (level 2, [CROSS_PLATFORM_VALIDATION](../quality/CROSS_PLATFORM_VALIDATION.md)).
- The AI and the Studio work only with recipes; native presets are playable and can be composed by reference only as a
  fallback.

## Alternatives considered

- **Convert all 128 to recipes before M3.** Rejected: high cost, risk of visible change, and the vocabulary would have
  to grow to cover one-off code.
- **Freeze native presets as legacy and deprecate them.** Rejected: they are Halo's catalogue and work well.
