# ADR-0023: Ed25519 attribution signatures

- **Status:** Accepted (design). Implementation reserved for M5 or later.
- **Date:** 2026-12-09

## Context

Hashes detect changed bytes but say nothing about who attributed a recipe ([ADR-0022](ADR-0022-recipe-integrity-hashes-and-blocklist.md)).
Signatures make attribution shown by honest clients tamper-evident.

## Decision

1. **Algorithm:** Ed25519.
2. **Signed manifest:** canonical JSON of `{format: "halo-fx.recipe-manifest", version: 1, recipeId, creatorId,
   revision, contentHash, parentHash, rootHash}`. The content hash covers lineage metadata.
3. **Placement:** the author's `signature {alg, keyId, value}` at the top level (excluded from the content hash). Remixes
   copy each ancestor's signature into its lineage entry unchanged and the remix author signs their own manifest.
4. **Keys:** private keys stay on the creator's device in the platform keystore, never in recipes. Public keys are
   published in Halo's creator directory by `keyId`, with rotation (old keys retired, still valid for earlier
   signatures) and revocation (`revokedAt`, optional `compromisedSince`).
5. **Unsigned recipes** are accepted as unverified imports.
6. **Claims:** a valid signature means "signed by this creator's registered key", never "original" or "legally
   authorised".

## Consequences

- The schema already defines `signature` and lineage `signature` fields, and the manifest builders exist, so the format
  is stable before signing ships.
- Verification depends on the directory; offline clients use a cache and show unknown keys as unverified.
- Details: [RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md#signatures-design-accepted-implementation-m5-or-later).

## Alternatives considered

- **P-256 ECDSA (Secure Enclave keys).** Rejected for now: hardware-bound keys complicate multi-device creators and the
  Web; can be added later as a second `alg`.
- **Halo signs on the creator's behalf.** Rejected: attests the server, not the creator.
