# ADR-0013: Custom recipes on the Matrix wire

- **Status:** Accepted (2026-12-09). The Halo app owns the wire; Halo FX provides the codec and validation.
  The size limit is now 128 KB: [ADR-0041](ADR-0041-shared-recipe-limit-128-kb.md).
- **Date:** 2026-12-09

## Context

Halo's `express.effect` v1 root carries `{effect, text, seed, intensity}`, and `effect` must be a catalog id
([audit §6](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#6-app-integration-points-v)). Effects made in the Studio have no
catalog id. Recipients may run older clients, other platforms, or non-Halo Matrix clients.

## Decision

- A new root version, `express.effect` **v2**: `{ recipe: <schema 4 recipe, canonical JSON>, recipeHash, fallback: <catalog id>, text?, seed, intensity? }`.
- `recipeHash` = the recipe's content hash ([ADR-0022](ADR-0022-recipe-integrity-hashes-and-blocklist.md): SHA-256 of its
  RFC 8785 canonical JSON without `$schema` and `signature`). It identifies the recipe for caching and for
  "save this effect".
- Size: an initial hard limit of **32 KB** of canonical JSON, inline. Recipes over the limit cannot be shared until the
  limit is revisited (a media-reference form is a possible later extension, with the hash verified after download).
- Clients that cannot play the recipe (older runtime, failed validation, missing capability) play `fallback`. Non-Halo
  clients show the fallback text, as for v1.
- Recipients validate the recipe like any untrusted input ([SECURITY_MODEL](../security/SECURITY_MODEL.md)): strict
  schema validation (no unknown fields), the semantic rules, and the resource budgets for the recipient's tier.
- **Moderation:** the message `text` and the recipe's display text (`meta.name`, `meta.summary`, `meta.tags`) pass Halo's message moderation; a recipe that fails
  moderation is not played and the fallback is shown.
- **Sandboxed declarative execution:** a shared recipe is data interpreted by the runtime's fixed vocabulary; it cannot
  carry or trigger code, shaders, URLs or assets, and it cannot exceed the 5 s duration or the tier budget.

## Consequences

Halo FX provides `RecipeCodec.canonicalJSON`, `RecipeCodec.hash` and size checks in both runtimes (M5).

## Follow-up

Saving, remixing, resharing, reporting, mandatory attribution and sharing permissions are decided in
[ADR-0018](ADR-0018-recipe-ownership-attribution-and-sharing.md). Shared recipes must carry `meta.author` and `meta.sharing` (wire rule W2).
