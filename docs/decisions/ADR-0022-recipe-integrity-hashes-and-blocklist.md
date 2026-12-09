# ADR-0022: Recipe integrity: canonical hashes, lineage hashes and a hash blocklist

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Shared recipes need a stable identity for deduplication, lineage and moderation, and the limits of what that identity
proves must be stated plainly.

## Decision

1. **Canonical serialisation:** RFC 8785 JCS. **Content hash:** SHA-256 of the canonical JSON without `$schema` and the
   top-level `signature`, written `sha256:<hex>`.
2. **Lineage hashes:** `meta.parentHash` (the immediate parent) and `meta.rootHash` (the original at the root), plus a
   hash on every lineage entry, with ancestors' own `parentHash`, `rootHash` and `signature` copied unchanged (S15).
3. **Reporting and blocking:** a report carries the content, parent and root hashes. Halo moderation publishes a
   blocklist (`spec/moderation/blocklist.schema.json`) with `content` and `lineage` scopes; clients check it before
   playing, saving and resharing, and Halo's backend can refuse to relay a blocked hash.
4. **Stated limits:** attribution and remix permissions are enforced by applications and validators, not
   cryptographically. Modified clients can bypass them. Hashes do not prevent attribution stripping and do not
   establish author identity.

## Consequences

- Implemented in the reference tooling now (`integrity.mjs`, `hash.mjs`, tests); runtimes implement the same functions
  and share test vectors (M2–M5).
- Blocking by `lineage` scope only reaches recipes that kept their lineage.

## Alternatives considered

- **Perceptual or fuzzy matching of recipes.** Deferred: useful against trivial edits, but a moderation tool, not part of
  the format.
