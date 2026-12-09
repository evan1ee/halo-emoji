# Recipe Sharing, Remixing and Attribution

## Purpose

How recipes are shared in Halo messages, saved, remixed, reshared and reported, and how creators are credited.
Decisions: [ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md) (wire, 32 KB, moderation) and
[ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md) (ownership, lineage, permissions).

## Ownership metadata (Recipe schema 4)

| Field | Meaning |
|---|---|
| `id` | The recipe's identity. Kept when its author edits it; a remix gets a new id |
| `meta.revision` | Increases on every saved edit by the author |
| `meta.author` | `{kind: "matrix", id: "@name:server", displayName}` (or `builtin` for presets): who made this revision |
| `meta.lineage[]` | Ancestors, oldest first: `{id, revision, author, relation, permission, hash}` |
| `meta.sharing.permission` | `public`, `remix-restricted` or `recipient-only` |
| `meta.origin` | `human`, `ai`, `builtin`, `migrated`; for `ai` the author is the user who prompted |

Example: [`minimal-snow-remix.v4.json`](../../recipes/examples/minimal-snow-remix.v4.json).

## Lifecycle

```mermaid
flowchart LR
  C["Create in Studio<br/>author = me, lineage = []"] --> Sh["Share<br/>choose permission; W1/W2 checks"]
  Sh --> R["Recipient: preview"]
  R --> Sv["Save to library<br/>(bytes unchanged)"]
  R --> Rp["Report"]
  Sv --> Rs["Reshare unchanged<br/>(public, remix-restricted)"]
  Sv --> Rx["Remix (public only)<br/>new id, author = remixer,<br/>append source to lineage"]
  Rx --> Sh
```

### Rules per action

| Action | Rule | Enforced by |
|---|---|---|
| Share | Valid recipe; canonical JSON ≤ 32 KB (W1); `author` and `sharing` present (W2) | Studio and codec; receivers re-check |
| Save | Stores the received bytes unchanged, with the Matrix event id and sender for provenance | Halo library |
| Reshare | Unchanged bytes only, so the hash and attribution are identical; not offered for `recipient-only` unless you are the author | Studio |
| Remix | Only from `public` recipes (or your own). New id, `author` = you, the source appended to `lineage` with its permission and hash; all earlier entries copied | Studio; validators (S15–S17) |
| Evolve your own | Same id, `revision + 1`; no lineage entry | Studio |
| Report | Sends the recipe hash, id, author, lineage and Matrix event id to Halo moderation | Halo |

On receipt, a Halo client also compares the Matrix sender with `meta.author`: a `recipient-only` recipe resent by
someone other than its author still plays, but is marked as reshared without permission and cannot be saved again.

## Attribution display

| Surface | Shows |
|---|---|
| Matrix message | "Effect by *Author*"; for a remix "by *Remixer* · remix of *Original name* by *Creator*" |
| Effect details | Full lineage chain, permission, revision |
| Personal library | Author on each item; "saved from *Sender*" when sender ≠ author |
| Remix interface | Original creator and every ancestor, fixed and not editable; the remixer is added, never substituted |

Display names are snapshots; tapping a name resolves the Matrix user id.

## Rights

Saving, remixing or resharing grants **no commercial redistribution rights**. Permissions cover playing, personal
libraries and sharing inside Halo.

## Validation summary

| Rule | Checks |
|---|---|
| S15 | Lineage ancestors are distinct and never the recipe itself |
| S16 | A derived or shared recipe has an author; Matrix ids are well-formed |
| S17 | Every ancestor by someone else was `public` when it was remixed |
| W1 | Shared recipes ≤ 32 KB canonical JSON |
| W2 | Shared recipes carry `author` and `sharing` |

Implemented in [`tools/spec-check`](../../tools/spec-check/README.md) (`validate.mjs --share`); runtimes and the Studio
implement the same rules (M2–M5).

## Limits of enforcement

Permissions are honoured by Halo clients, not cryptographically enforced. Lineage hashes, reports and Halo's ability
to block recipe hashes are the remedies for stripped or forged metadata. Signed attribution (an author signature over
the canonical recipe) is an extension point.

## Status

Schema fields and rules S15–S17, W1–W2 **implemented** in the specification and reference validator. Studio flows,
display and moderation **specified** (M5).
