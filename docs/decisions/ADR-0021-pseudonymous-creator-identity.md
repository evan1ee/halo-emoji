# ADR-0021: Pseudonymous creator identity and account erasure

- **Status:** Accepted. Supersedes the creator-identity form in [ADR-0018](ADR-0018-recipe-ownership-attribution-and-sharing.md)
  (Matrix id plus display-name snapshot). Post-deletion attribution retention is **pending Halo Privacy Policy approval**.
- **Date:** 2026-12-09

## Context

ADR-0018 put the author's Matrix id and display name in recipes. Recipes are copied, saved and reshared beyond the room
they were sent in, and cannot be recalled, so any direct identifier inside them spreads and survives account deletion.

## Decision

1. **Creator IDs.** Recipes identify creators by a pseudonymous Creator ID (`cr_` + 26 random base32 characters), not
   derived from account data.
2. **No direct identifiers in recipes.** No email address, Matrix id, phone number, credential, real name or display
   name in any recipe field. The schema and rule S16 reject identifier-shaped values.
3. **Separate identities.** A public creator profile (chosen creator name, later public keys) in Halo's creator
   directory, distinct from the Halo account. The account ↔ Creator ID mapping is private to Halo's backend.
4. **Attribution states:** active, deleted creator, anonymous (`{kind: "anonymous"}`, no id), built-in.
5. **Account deletion (proposed):** delete the mapping and the public profile, revoke keys, show "Deleted creator".
   Keep the pseudonymous Creator ID and lineage in already-shared recipes **only where the approved Privacy Policy and
   applicable law permit**; otherwise anonymise saved copies. Personal identity information is removed or anonymised
   according to the approved deletion policy.
6. **No exemption assumed.** Pseudonymous identifiers are treated as personal data where the law treats them so.

## Consequences

- Display names need the directory (cached for offline use).
- Recipients can no longer compare a Matrix sender with the recipe's author without the directory; reshare
  restrictions are enforced by the sender's client ([RECIPE_SHARING](../studio/RECIPE_SHARING.md)).
- Details: [CREATOR_IDENTITY](../security/CREATOR_IDENTITY.md).

## Alternatives considered

- **Hash of the Matrix id.** Rejected: guessable and linkable by anyone who knows the id.
- **Matrix id in recipes.** Rejected: spreads a direct identifier that cannot be erased.
