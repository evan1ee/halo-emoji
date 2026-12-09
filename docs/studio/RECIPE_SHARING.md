# Recipe Sharing, Remixing and Attribution

## Purpose

How recipes are shared in Halo messages, saved, remixed, reshared and reported, and how creators are credited.
Decisions: [ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md) (wire, 32 KB, moderation),
[ADR-0018](../decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md) (ownership, lineage, permissions),
[ADR-0021](../decisions/ADR-0021-pseudonymous-creator-identity.md) (pseudonymous creators),
[ADR-0022](../decisions/ADR-0022-recipe-integrity-hashes-and-blocklist.md) (hashes, blocking) and
[ADR-0023](../decisions/ADR-0023-ed25519-attribution-signatures.md) (signatures, M5).

**Enforcement:** attribution and remix permissions are enforced by Halo applications and validators, **not
cryptographically guaranteed**. Modified clients can bypass them. See [Limits of enforcement](#limits-of-enforcement).

## Ownership metadata (Recipe schema 4)

| Field | Meaning |
|---|---|
| `id` | The recipe's identity. Kept when its author edits it; a remix gets a new id |
| `meta.revision` | Increases on every saved edit by the author |
| `meta.author` | `{kind: "creator", id: "cr_…"}`, `builtin` for presets, or `anonymous`: who made this revision. A pseudonymous Creator ID, never an account identifier ([CREATOR_IDENTITY](../security/CREATOR_IDENTITY.md)) |
| `meta.parentHash`, `meta.rootHash` | Content hashes of the immediate parent and of the original ([RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md)) |
| `meta.lineage[]` | Ancestors, oldest first: `{id, revision, author, relation, permission, hash, parentHash?, rootHash?, signature?}` |
| `signature` | The author's Ed25519 signature over the signed manifest (optional; M5) |
| `meta.sharing.permission` | `public`, `remix-restricted` or `recipient-only` |
| `meta.origin` | `human`, `ai`, `builtin`, `migrated`; for `ai` the author is the Creator ID of the user who prompted |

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
| Save | Stores the received bytes unchanged; the Matrix event id and sender are kept as private library metadata, never written into the recipe | Halo library |
| Reshare | Unchanged bytes only, so the hash and attribution are identical; not offered for `recipient-only` unless you are the author | Studio |
| Remix | Only from `public` recipes (or your own). New id, `author` = your Creator ID, the source appended to `lineage` with its permission, hash and signature; all earlier entries copied; `parentHash` and `rootHash` set; you sign your own manifest (M5) | Studio; validators (S15–S17) |
| Evolve your own | Same id, `revision + 1`; no lineage entry | Studio |
| Report | Sends the content, parent and root hashes, the recipe id and the Matrix event id to Halo moderation; blocked hashes reach clients through the blocklist | Halo ([RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md#reporting-and-blocking-blocklist-schema-matcher-and-verifier-implemented-service-m5)) |

`recipient-only` is enforced by the sender's Halo client, which does not offer reshare. Receivers cannot tell a
legitimate share from a reshare by someone else without linking Matrix accounts to Creator IDs, which recipes
deliberately avoid.

## Attribution display

| Surface | Shows |
|---|---|
| Matrix message | "Effect by *Creator name*"; for a remix "by *Remixer* · remix of *Original name* by *Creator*" |
| Effect details | Full lineage chain, permission, revision |
| Personal library | Creator on each item; where it was saved from (private to the user) |
| Remix interface | Original creator and every ancestor, fixed and not editable; the remixer is added, never substituted |

Creator names are resolved from Halo's creator directory by Creator ID and cached; deleted creators show as "Deleted
creator" and anonymous attribution as "Anonymous creator". With signatures (M5), a badge shows verified, unverified or
invalid; verified means "signed by this creator's key", never "original" or "authorised".

## Rights

Saving, remixing or resharing grants **no commercial redistribution rights**. Permissions cover playing, personal
libraries and sharing inside Halo.

## Validation summary

| Rule | Checks |
|---|---|
| S15 | Lineage ancestors are distinct and never the recipe itself; `parentHash` and `rootHash` agree with the lineage |
| S16 | A derived or shared recipe has an author; creator ids are pseudonymous Creator IDs (no Matrix ids, emails or phone numbers); anonymous has no id |
| S17 | Every ancestor by someone else was `public` when it was remixed |
| W1 | Shared recipes ≤ 32 KB canonical JSON |
| W2 | Shared recipes carry `author` and `sharing` |

Implemented in [`tools/spec-check`](../../tools/spec-check/README.md) (`validate.mjs --share`); runtimes and the Studio
implement the same rules (M2–M5).

## Limits of enforcement

- Attribution and permissions are honoured by Halo clients and checked by validators. They are **not
  cryptographically guaranteed**, and **modified clients can bypass** them: strip or rewrite authors and lineage, ignore
  permissions, or re-publish under a new id.
- Content hashes identify exact bytes. They **do not prevent attribution stripping** and **do not establish who made a
  recipe**.
- Signatures (M5) make attribution shown by Halo clients tamper-evident; they do not prove originality or rights.
- Remedies: reports, hash blocking (including lineage scope for recipes that kept their lineage), and Halo moderation.

## Status

Schema fields, rules S15–S17, W1–W2, content hashes and the blocklist matcher **implemented** in the specification and
reference tooling. Studio flows, display, creator directory, moderation and signatures **specified** (M5).
