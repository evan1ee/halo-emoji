# ADR-0024: Identity and Trust & Safety operations

- **Status:** Accepted. Items marked *pending* need Halo Privacy Policy approval before implementation.
- **Date:** 2026-12-09

## Context

[ADR-0021](ADR-0021-pseudonymous-creator-identity.md) and [ADR-0022](ADR-0022-recipe-integrity-hashes-and-blocklist.md)
left open who runs the creator directory and the blocklist, how often clients refresh the blocklist, and which
account-deletion option is preferred.

## Decision

1. **Ownership.**
   - The **Halo Backend Identity Service** manages the Creator Directory: Creator IDs, public creator profiles, the
     private account ↔ Creator ID mapping, and (M5) creator public keys with rotation and revocation.
   - **Halo Trust & Safety** manages the Recipe Blocklist: reports, review, entries and signing.
   - Halo FX defines the formats and client logic; it runs neither service.
2. **Blocklist refresh.** Clients fetch the blocklist on app launch, every 6 hours while running, and immediately on a
   critical-update notification. A notification only says that a new revision exists; it carries no entries and is not
   trusted.
3. **Blocklist verification.** Every update is verified before use:
   - an Ed25519 signature by a Trust & Safety key pinned in the app, over the canonical JSON without `$schema` and
     `signature` (`spec/moderation/blocklist.schema.json`);
   - a revision strictly greater than the one held (no rollback);
   - on any failure the update is discarded and the last verified blocklist stays in force.
   Pinned keys ship with app releases; adding or retiring a Trust & Safety key needs an app update listing both keys
   during the overlap.
4. **Account deletion** *(pending Privacy Policy approval)*: the preferred option is **anonymous attribution in saved
   recipes, where legally permitted**: Halo clients rewrite the deleted creator's entries to `{kind: "anonymous"}`
   when the directory reports the deletion. Retaining the pseudonymous Creator ID is the fallback only if anonymisation
   is not permitted or not required.
5. **Data retention** *(pending Privacy Policy approval)*: unchanged from [ADR-0019](ADR-0019-evaluation-data-consent-and-retention.md):
   proposed 30 days for opt-in evaluation data and 12 months for aggregated analytics.

## Consequences

- Anonymising a saved copy changes its content hash and makes the deleted creator's signatures unverifiable; other
  creators' attribution and the lineage structure are kept. Blocklist matching still works through the ancestors'
  unchanged hashes in lineage, because lineage entries store hashes, not the authors' identities.
- Blocklist verification is implemented in the reference tooling (`verifyBlocklist` in
  `tools/spec-check/src/integrity.mjs`, with tests for valid, tampered, foreign-key, unknown-key, unsigned and rollback
  cases); the runtimes implement the same checks.

## Alternatives considered

- **Unsigned blocklist over TLS only.** Rejected: a compromised CDN or proxy could remove entries.
- **Push the full blocklist in notifications.** Rejected: notifications are not an integrity-protected channel.
