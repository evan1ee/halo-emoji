# Recipe Integrity

## Purpose

How Halo FX identifies recipe content, records lineage, supports moderation, and (from M5) carries creator signatures.
Decisions: [ADR-0022](../decisions/ADR-0022-recipe-integrity-hashes-and-blocklist.md) (hashes, lineage, blocklist) and
[ADR-0023](../decisions/ADR-0023-ed25519-attribution-signatures.md) (signatures).

## What this does and does not guarantee

Attribution and remix permissions are enforced **by Halo applications and validators**. They are **not
cryptographically guaranteed**.

- A **modified client can bypass** them: it can strip or rewrite `meta.author`, `meta.lineage`, `parentHash` and
  `rootHash`, ignore permissions, or re-serialise a recipe under a new id.
- A **content hash** identifies exact bytes. It does **not** prevent attribution stripping (a stripped copy simply has
  a different hash) and does **not** establish who made a recipe.
- A **valid signature** (M5) shows that the holder of a registered key signed that manifest. It does **not** prove the
  content is original, that the signer had the right to publish it, or that it is legally authorised.

What they do give: detection of changed bytes, a stable key for deduplication, reports and blocking, a verifiable
lineage for well-behaved clients, and (with signatures) tamper evidence for attribution that clients display.

## Canonical serialisation and content hash *(implemented: `tools/spec-check/src/integrity.mjs`)*

- **Canonical JSON:** RFC 8785 (JCS) as it applies to recipe values: object keys sorted by code unit, no insignificant
  whitespace, ECMAScript number formatting, UTF-8.
- **Content hash:** `sha256:` + hex SHA-256 of the canonical JSON of the recipe **without** `$schema` and **without** the
  top-level `signature`. Everything else, including `meta` and lineage, is covered.
- CLI: `node tools/spec-check/bin/hash.mjs <recipe.json>` prints the hash and the signed manifest.

## Lineage hashes *(schema and rules implemented)*

| Field | Value |
|---|---|
| `meta.parentHash` | Content hash of the immediate parent (the last `meta.lineage` entry) |
| `meta.rootHash` | The parent's `rootHash`, or the parent's own hash when the parent is an original |
| `meta.lineage[i].hash` | Each ancestor's content hash; `parentHash`, `rootHash` and `signature` of the ancestor are copied unchanged |

Originals have neither field. Rule S15 checks the relationships ([RECIPE_VALIDATION](../recipes/RECIPE_VALIDATION.md)).

## Reporting and blocking *(blocklist schema, matcher and verifier implemented; service M5)*

```mermaid
sequenceDiagram
  participant U as Recipient (Halo)
  participant M as Halo Trust & Safety
  participant C as Other clients
  U->>M: report {contentHash, rootHash, parentHash, recipe id, Matrix event id, reason}
  M->>M: review
  M-->>C: blocklist revision N, Ed25519-signed<br/>(launch, every 6 h, critical notification)
  C->>C: verifyBlocklist: pinned key, newer revision
  C->>C: before play / save / reshare: blockedBy(recipe, blocklist)
  C-->>U: blocked recipes show the fallback effect and a notice
```

- Format: [`spec/moderation/blocklist.schema.json`](../../spec/moderation/blocklist.schema.json):
  `{format, revision, entries: [{hash, scope: content | lineage, reason}]}`.
- `content` blocks the exact recipe. `lineage` also blocks recipes that name the hash as parent, root or any ancestor;
  this catches honest remixes, not copies whose lineage was stripped.
- **Owner:** Halo Trust & Safety reviews reports and signs the blocklist ([ADR-0024](../decisions/ADR-0024-identity-and-safety-operations.md)).
- **Refresh:** on app launch, every 6 hours, and immediately on a critical-update notification (which only announces a
  new revision and is not trusted).
- **Verification:** every update must carry an Ed25519 signature by a Trust & Safety key pinned in the app, over the
  canonical JSON without `$schema` and `signature`, and a revision higher than the one held. Otherwise it is discarded
  and the last verified blocklist stays in force (`verifyBlocklist` in `integrity.mjs`, tested).
- Halo FX defines the format, the verifier and the matcher. Clients check it before playing, saving and resharing; the server can also reject sharing of a blocked hash.

## Signatures *(design accepted; implementation M5 or later)*

### Signed manifest

The signed message is the canonical JSON (UTF-8) of:

```json
{
  "format": "halo-fx.recipe-manifest",
  "version": 1,
  "recipeId": "example.minimal_snow_remix",
  "creatorId": "cr_exampleremixer000000000000",
  "revision": 1,
  "contentHash": "sha256:…",
  "parentHash": "sha256:…",
  "rootHash": "sha256:…"
}
```

`contentHash` covers all content and lineage metadata, so the signature covers them too. Builders exist now
(`signedManifest`, `ancestorManifest` in `integrity.mjs`).

### Signatures in recipes

- Top-level `signature: {alg: "Ed25519", keyId, value}` is the current author's signature (base64url, 64 bytes).
- Remixing copies each ancestor's `signature` into its lineage entry unchanged, so **original creator signatures
  survive remixes**; the remix author **signs their own** manifest independently.
- **Private keys never appear in recipes.** They are generated on the creator's device and kept in the platform
  keystore (iOS Keychain; Ed25519 keys cannot live in the Secure Enclave, which supports only P-256).

### Keys: directory, rotation, revocation

| Concern | Design |
|---|---|
| Publication | The Creator Directory (Halo Backend Identity Service) maps `keyId → {creatorId, publicKey, createdAt, status}` |
| Rotation | A creator registers a new key; the old key becomes `retired` and stays valid for signatures it already made |
| Revocation | `revoked` with `revokedAt`; signatures are then shown as unverified. A `compromisedSince` time marks signatures after it invalid |
| Deleted creators | Keys are revoked; signatures become unverifiable and attribution shows as deleted ([CREATOR_IDENTITY](CREATOR_IDENTITY.md)) |
| Offline | Clients verify against a cached directory; unknown keys show as unverified, never as invalid |

### Verification states shown to people

| State | Meaning |
|---|---|
| Verified | Signature valid for the manifest, key active or retired, creator not deleted |
| Unverified | No signature (including all imports and recipes made before M5), unknown key, revoked key, or offline |
| Invalid | Signature does not match the manifest: the content or attribution was changed after signing |

Unsigned recipes are accepted as **unverified imports**. "Verified" is worded as "signed by this creator's key", never
as "original" or "authorised".

## Status

Canonical JSON, content hashes, manifests, lineage rules, the blocklist matcher and blocklist signature verification:
**implemented** in the reference
tooling with tests. Trust & Safety service, blocklist distribution, Creator Directory keys, recipe signing and verification: **specified**
(M5 or later).
