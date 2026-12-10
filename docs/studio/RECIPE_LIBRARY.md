# Recipe Library

## Purpose

How recipes are organised: built-in presets shipped with Halo FX, recipes in this repository, and personal recipes
created in the Studio.

## Kinds of presets and recipes

| Kind | Where | Origin (`meta.origin`) | Mutable |
|---|---|---|---|
| Native presets (not recipes) | `HaloFXLibrary`: the hand-written effects in the release catalogue (about 30 across native and recipe presets, [ADR-0025](../decisions/ADR-0025-curated-first-release-catalogue.md)) / `@halo-fx/library` (web ports of release effects) | — | No; release effects keep identical plans ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md), [ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)) |
| Recipe presets | `HaloFXLibrary` / `@halo-fx/library` (from M1/M3) | `builtin` or `migrated` | No; new revision per release |
| Examples | [`recipes/examples/`](../../recipes/examples) | `human` | Repo-reviewed |
| AI-authored library (planned, [ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | `recipes/library/<id>.v4.json` with `recipes/library/reports/<id>.report.json`, written only by the MCP tool [`publish_recipe`](../ai/MCP_SERVER.md#publish_recipe) after validation, rendering, gates, profiling and a human approval | `ai` | Repo-reviewed; new revision per change. Not the release catalogue: release still needs the audit and acceptance |
| Legacy sources | `recipes/legacy/` (M1: the 55 schema 1–3 recipes, unchanged) | — | No; migrator test inputs |
| Personal | The user's device, synced by Halo | `human` or `ai` | Yes |

Today (M0) only the four examples exist here. The 128 native effects and 55 JSON recipes remain in Halo
until M1 ([MIGRATION_PLAN](../integration/MIGRATION_PLAN.md#3-classification)).

## Identity

- `id`: `^[a-z0-9][a-z0-9_.-]{0,95}$`. Presets keep their legacy ids (`fireworks`, `heart_rain`). Personal recipes use
  `user.<uuid>`, AI-generated ones `ai.<uuid>` and examples `example.<name>`
  ([CONTRIBUTING](../../CONTRIBUTING.md#naming-conventions)), so they never collide with presets.
- `meta.revision`: increases on every save. `meta.author`, `meta.lineage` and `meta.sharing` record ownership and
  derivation ([RECIPE_SHARING](RECIPE_SHARING.md)).
- Saved recipes from messages keep their received bytes, plus the Matrix event id and sender as library metadata.
- Content address: the content hash ([RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md)), used for deduplication,
  lineage, blocking and the wire `recipeHash`.

## Lookup order

`play(id)` resolves registered recipes first, then presets. Registering an id that is a preset is rejected, so a preset
cannot be shadowed by accident.

## Metadata for browsing

`meta.name`, `meta.summary`, `meta.category`, `meta.tags`, `meta.locale` and `quality.poster` (the Reduce Motion still, also
used for thumbnails). The Halo catalog adds emoji and fallback sentences for messaging.

## Status

Examples **implemented** and validated in CI; presets and personal library **specified** (M1–M5).
