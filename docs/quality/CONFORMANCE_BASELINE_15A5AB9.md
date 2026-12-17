# Swift conformance baseline after `15a5ab9`: root cause

**Date:** 2026-12-17 · **Base:** `3145fef` (main) · **Follows:** `HALO_EMOJI_V1_ACCEPTANCE_REPORT.md` §4, §10.

Statuses follow AGENTS.md: **implemented** (with path), **specified**, **planned**.

## 1. Summary

| Suite | At `3145fef` | Cause | After the fix |
|---|---|---|---|
| `GoldenPlanTests` (iOS, 15 configs) | 3,135 plans changed | Hash artefact: six new `nil` optional fields | 0, committed file unchanged |
| `PortableGoldenPlanTests` (14 configs) | 2,926 plans changed | Same | 0, committed file unchanged |
| `PlanVectorTests` | 3,984 vectors changed | Same, in `CanonicalPlan` | 0, committed file unchanged |
| `V1CatalogueTests` | 4 tests, 36 issues | The test reads the legacy Schema 3 book; `spec/catalogue/v1.json` now describes Schema 5 | Retargeted to Schema 5 (§5); the 9 bright-flash recipes were then brought to ≤ 0.2 |

**No golden plan or plan vector needs regenerating.** `15a5ab9` changed no plan of any effect in
`EffectLibrary.complete` or in the recipe books, in any configuration. The earlier report's "266 real plan changes"
was the same artefact one level deeper (§3).

## 2. How the hashers broke

`PlanHash` (`packages/ios/Tests/HaloFXTestSupport/PlanHash.swift`) and `CanonicalPlan` (`CanonicalPlan.swift`, same
folder) walk every stored field by reflection. That is by design, so a new field cannot slip past them. The flip side
is that a new optional field holding `nil` still feeds its label (`nil` / `"field":null`) into every plan that
contains it. `15a5ab9` added six such fields:

| Field | Type | In which plans | Effect when `nil` |
|---|---|---|---|
| `customTextProfile` | `EffectScript` | every plan | none. It is a compile-time input for text formation, whose output is hashed as `textParticles` |
| `homing`, `bounce`, `figureEight`, `bezier`, `gust` | `EffectRecipe.Layer` | plans with a recipe layer in `interactions[].layer` (19 effects) | none. The layer keeps the motion it had before these fields existed (`EffectRecipe.swift`, `perform(layer:)`) |

## 3. Evidence that no plan changed

1. **Canonical plan diff.** A temporary probe (not committed) wrote `CanonicalPlan.text` for all 209
   `EffectLibrary.complete` effects at `seed1-normal`, at `f48a134` (the last recorded baseline) and at `3145fef`.
   With `customTextProfile` omitted, exactly 19 differ: `celebration_burst`, `diamond_glory`, `energy_shield`,
   `firecracker_burst`, `firework_burst`, `grand_finale`, `heart_explosion`, `impact_explosion`, `kiss_burst`,
   `laugh_explosion`, `love_support`, `money_rain`, `red_envelope_rain`, `rift`, `rose_gift`, `royal_crown`,
   `tidal_wave`, `victory_burst`, `warm_hug`. In every one, the only differences are the five keys
   `interactions[].layer.{homing,bounce,figureEight,bezier,gust}` added as `null`: 5 per interaction layer
   (10 for `energy_shield` and `grand_finale`, which have two). No particle, time, colour, cue or haptic value differs.
2. **Full suites.** With all six fields omitted while `nil`, the golden plans (all 15 configurations, including
   CoreText `seed7-message`), the portable golden plans and the plan vectors (48 configurations × every shipped recipe)
   all match the files committed at `f48a134`.
3. **Why the engine edits did not move these plans.** The directional flame and smoke branches in `FXLibrary.swift` run
   only when `cue.direction` is set, and `FXLibrary` is reached only from Schema 5 `fx` cues. The new motions in
   `EffectRecipe.swift` apply only when a layer sets them. The clamps added in `EffectTextFormation.swift` and its
   sampler are a no-op at the golden configuration's defaults (`anchorY` 0.43, `startDelay` 0) for these effects.
   Point 2 confirms this in practice.

## 4. The fix (implemented, approved 2026-12-17)

- `PlanHash.omittedWhenNil` lists the six labels. A field with one of these labels is skipped only while it is `nil`;
  a value that is set is still hashed. `CanonicalPlan` applies the same rule, so `@halo-fx/core` (planned) never has to
  emit Swift-only `null` keys. Files: `PlanHash.swift`, `CanonicalPlan.swift`.
- New test `PlanVectorTests.omittedWhenNil` checks both hashers: an omitted field left `nil` hashes like the type
  without it, and a set value changes the hash.
- Rule for the future: an optional plan field added without changing existing plans goes into this list in the same
  commit. A field that does change plans gets a reviewed `HALO_GOLDEN_MERGE` / `HALO_WRITE_*` instead.

## 5. `V1CatalogueTests` (decided 2026-12-17: Option A, flash as a known issue)

`15a5ab9` deliberately rewrote `spec/catalogue/v1.json` to describe the Schema 5 recipes: top-level
`"recipeSchema": 5`, plus `recipePath: recipes/library/<id>.v5.json` and `decision: "redesigned"` on every entry.
It also dropped `emblem`, `physics` and `volumetric` from every `engines` list. All 30 names and categories match the
v5 `meta`. The test (`packages/ios/Tests/HaloFXTests/V1CatalogueTests.swift`) still checks that catalogue against the
legacy Schema 3 `EffectRecipeBook`, so:

- 18 `emblem` mismatches: the legacy recipes have emblem layers, and the catalogue no longer claims them.
- `emoji_fight`, `fire_and_ice_fight`: no Schema 3 recipe, so 6 checks each fail.
- `frost_explosion`: the legacy name and category differ from the catalogue.

The catalogue is right and the test is stale.

**Option A (recommended): retarget the test to Schema 5.** For each entry, check that:
- `recipePath` exists;
- the recipe is in `EffectLibrary.haloEmoji`;
- `meta.name` and `meta.category` match the catalogue;
- `requires.registry` is ≤ the current registry revision.

Keep the behavioural checks (tier budgets, sound and touch, determinism, bounded variation, subtle < epic) and run
them on `.haloEmoji`. Drop the Schema 3-only contract checks: `schema == 3`, three-act timeline,
`requires.audio == "optional"` (v5 uses `"preferred"`), and a poster on every recipe. Reduce Motion is covered by
`HaloEmojiReduceMotionTests`, and most of the rest already by `HaloEmojiCatalogueV1Tests`.

A probe of those behavioural checks on `.haloEmoji` shows they all pass except the **flash-comfort ceiling**
(`flash.strength ≤ 0.2`, a test-local rule since `6e152d0`, not documented elsewhere). Nine v5 recipes exceed it:

| Recipe | Peak flash |
|---|---|
| `bomb_explosion` | 0.65 |
| `emoji_fight` | 0.62 |
| `lightning_strike` | 0.55 |
| `fire_and_ice_fight` | 0.49 |
| `meteor_impact` | 0.39 |
| `mind_blown` | 0.36 |
| `rocket_launch` | 0.36 |
| `diamond_glory` | 0.29 |
| `frost_explosion` | 0.29 |

This is a real accessibility finding, not an artefact. To keep the suite green it would need one of these: recipe
changes, a documented and higher ceiling, or a known-issue list for that check.

**Implemented:** `packages/ios/Tests/HaloFXTests/V1CatalogueTests.swift` now checks each entry against its v5 recipe
and runs the behavioural checks on `.haloEmoji`. `knownBrightFlashes` holds each of the nine recipes at its recorded
peak, so it cannot get brighter, and `knownFlashes` fails when an entry no longer exceeds 0.2, so the list only
shrinks.

**Implemented (follow-up): all nine recipes are now at or below 0.2, and `knownBrightFlashes` is empty.** Every one of
the nine peaks came from a single `fx.impact.flash` cue. That cue draws a flash of `0.65 × intensity` and, when
`intensity ≥ 0.5`, a shake of `11 × intensity × scale` (`FXLibrary.swift`, `.impactFlash`). That engine code is shared,
so it was not changed. Each recipe instead sets its flash cue to `intensity: 0.3` (peak 0.195). Where the old cue also
shook the screen, the recipe now declares that same shake (time, amplitude, life) under `visual.washes.shakes` and
requires `wash.shake`. The impact keeps its weight in motion, not in brightness. Each recipe's `meta.revision` and
catalogue `recipeVersion` went from 1 to 2:

| Recipe | Flash before → after | Shake kept as a wash (t s, amplitude, life s) |
|---|---|---|
| `bomb_explosion` | 0.65 → 0.195 | 0.88, 11, 0.4 |
| `emoji_fight` | 0.62 → 0.195 | 1.19 (`counter_hit`), 10.45, 0.37 |
| `lightning_strike` | 0.55 → 0.195 | 0.35, 9.35, 0.35 |
| `fire_and_ice_fight` | 0.49 → 0.195 | 1.15 (`elemental_clash`), 8.25, 0.4 |
| `meteor_impact` | 0.39 → 0.195 | 0.74, 6.6, 0.4 |
| `mind_blown` | 0.36 → 0.195 | 0.78, 6.05, 0.4 |
| `rocket_launch` | 0.36 → 0.195 | 0.6, 6.05, 0.43 (beside its existing 8-point shake) |
| `diamond_glory` | 0.29 → 0.195 | none (the old cue was below the shake threshold) |
| `frost_explosion` | 0.29 → 0.195 | none (the old cue was below the shake threshold) |

Washes take a time in seconds, not an event. The two fights therefore state their event's resolved time. That time does
not depend on the seed: it was the same at seeds 1, 7 and 99. If those action timings change, the shake has to move
with them. The flash strengths and event times above were measured at seed 7, 390x844, default tier and intensity. The
recipes are still awaiting blind human review (planned).

**Option B (rejected): fix the catalogue claims.** Put `emblem` back and restore the legacy `frost_explosion` name. This would
contradict ADR-0030 and the v5 recipes, and it cannot fix `emoji_fight` / `fire_and_ice_fight`, which have no Schema 3
recipe. Not recommended.

## 6. Coverage gap (closed)

At `3145fef`, neither golden file covered `EffectLibrary.haloEmoji`, the 30 shipped Schema 5 recipes. Golden plans cover
`EffectLibrary.complete`, and plan vectors cover the Schema 3 release and archive books. Plan changes to the actual
v1.0 catalogue were therefore not gated.

**Implemented:** `spec/conformance/plan_vectors_halo_emoji_v1.json`, checked by
`packages/ios/Tests/HaloFXCoreTests/HaloEmojiPlanVectorTests.swift` (macOS and Linux). It is a new file, not a section,
so the `plan_vectors_v1.json` and `golden_plans_v2.json` contracts (ids, configuration names) are unchanged. It uses the
canonical SHA-256 form, the cross-platform contract `@halo-fx/core` (planned) will check, with the 48 `PlanVectors`
configurations compiled `in: .haloEmoji` (`HaloEmojiPlanVectors` in `CanonicalPlan.swift`). Every v5 plan sets
`customTextProfile` from `visual.text`, and `PlanHash.omittedWhenNil` drops it only while `nil`, so it is hashed here.
Recorded once from the plans at `52f3c17`; an edit to only `visual.text.anchorY` (`rocket_launch`) or to one `fx`
cue's `duration` (`bomb_explosion`) fails all 48 vectors of that recipe. The `seed7-message` text formation (CoreText)
is not covered.
