# ADR-0018: Recipe ownership, attribution and sharing permissions

- **Status:** Accepted. Creator identity superseded by [ADR-0021](ADR-0021-pseudonymous-creator-identity.md)
  (pseudonymous Creator IDs, no Matrix ids or display names in recipes); integrity and enforcement limits in
  [ADR-0022](ADR-0022-recipe-integrity-hashes-and-blocklist.md)
- **Date:** 2026-12-09

## Context

[ADR-0013](ADR-0013-custom-recipes-on-the-wire.md) lets recipes travel in Matrix messages. People will save, remix and
reshare them, so creators need durable credit and control over what recipients may do.

## Decision

1. **Actions.** Recipients may preview, save (to their personal library), remix, reshare and report a received
   recipe, as its permission allows.
2. **Mandatory attribution.** Every shared recipe names its `meta.author` (wire rule W2). Attribution is never removed
   or replaced.
3. **Lineage is preserved.** `meta.lineage` lists every ancestor, oldest first, each with its original id, revision,
   author, relation, permission at the time and content hash. A remix gets a **new id** and **its own author**
   (the remixer) and **appends** the recipe it started from; earlier entries are copied unchanged (S15).
4. **Permissions** (`meta.sharing.permission`):

   | Permission | Play | Save | Reshare unchanged | Remix |
   |---|---|---|---|---|
   | `public` | yes | yes | yes | yes |
   | `remix-restricted` | yes | yes | yes | no |
   | `recipient-only` | yes | yes (personal use) | no | no |

   Authors may always remix and reshare their own recipes. A recipe whose lineage shows a remix of someone else's
   non-public recipe is invalid (S17).
5. **No commercial rights.** Saving, remixing or resharing never grants commercial redistribution rights. Schema 4 has
   no field that grants them.
6. **Display.** Attribution is shown in Matrix messages, effect details, personal libraries and remix interfaces:
   "by *Author*", and for remixes "by *Remixer* · remix of *Original* by *Creator*" (full chain in details).
7. **Schema.** `meta.author`, `meta.lineage`, `meta.sharing` and `meta.revision` are part of Recipe schema 4
   (replacing the earlier single `meta.parent` link). They are metadata: the compiler never reads them, so they cannot
   change an execution plan or a random draw ([AGENTS.md](../../AGENTS.md) rule 3).

## Consequences

- Permissions are honoured by Halo clients and checked by validators; they are policy, not copy protection. A modified
  client can strip metadata. Mitigations: content hashes in lineage, the report flow, and Halo moderation that can
  block recipe hashes.
- Author identity is a Matrix user id plus a display-name snapshot, already visible to the people in the room. How a
  user's identity is handled in recipes others saved is governed by Halo's privacy policy.
- Details and flows: [RECIPE_SHARING](../studio/RECIPE_SHARING.md).

## Alternatives considered

- **Only the immediate parent (`meta.parent`).** Rejected: loses the original creator after two remixes.
- **Server-side registry of ownership.** Rejected for now: recipes must play and attribute offline; can be added later
  as a verification service keyed by hash.
