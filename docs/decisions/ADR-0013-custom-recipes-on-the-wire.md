# ADR-0013: Custom recipes on the Matrix wire

- **Status:** Proposed. The Halo app owns this decision; Halo FX provides the codec.
- **Date:** 2026-12-09

## Context

Halo's `express.effect` v1 root carries `{effect, text, seed, intensity}`, and `effect` must be a catalog id
([audit §6](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#6-app-integration-points-v)). Effects made in the Studio have no
catalog id. Recipients may run older clients, other platforms, or non-Halo Matrix clients.

## Proposal

- A new root version, `express.effect` **v2**: `{ recipe: <schema 4 recipe, canonical JSON>, recipeHash, fallback: <catalog id>, text?, seed, intensity? }`.
- `recipeHash` = SHA-256 of the recipe's canonical JSON (RFC 8785 JCS). It identifies the recipe for caching and for
  "save this effect".
- Size: a hard limit of 32 KB of canonical JSON inline. Larger recipes are uploaded as encrypted media (`mxc://`) and
  referenced, with the hash verified after download.
- Clients that cannot play the recipe (older runtime, failed validation, missing capability) play `fallback`. Non-Halo
  clients show the fallback text, as for v1.
- Recipients validate the recipe like any untrusted input ([SECURITY_MODEL](../security/SECURITY_MODEL.md)).

## Consequences

Halo FX provides `RecipeCodec.canonicalJSON`, `RecipeCodec.hash` and size checks in both runtimes (M5).

## Open questions

Moderation of shared custom effects. Whether recipients can save others' recipes, and the attribution rules for that.
