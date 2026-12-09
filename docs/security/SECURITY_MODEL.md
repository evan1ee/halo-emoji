# Security Model

## Purpose

Recipes travel between people (Studio sharing, messages) and come from an AI. This document defines why that is safe
and what each component must enforce.

## Threat model

| Threat | Example | Mitigation |
|---|---|---|
| Code execution through a recipe | Shader source, script or URL in a field | Recipes are data only: no field may carry code, shader source, script, URL or file path ([AGENTS.md](../../AGENTS.md) rule 2). Shaders are compiled into the runtime; recipes select them by capability id |
| Resource exhaustion | 10⁶ particles, 10-minute duration, deep nesting | V0 envelope (≤ 256 KB, depth ≤ 32), schema bounds, duration ≤ 5 s, V5 budget per tier |
| Sensory harm | Strobing light, painful sound, constant vibration | Flicker ceilings, loudness ceilings, haptic comfort budget and spacing; Reduce Motion plays the poster still; reader preferences override recipes |
| Unwanted content via AI | Prompt injection, offensive text in `meta` | Output constrained to the schema and validated; `meta` text is display-only and length-limited; message text passes the app's own moderation |
| Oversized or abusive shared recipes | A 200 KB recipe in a message, offensive names | 32 KB limit for shared recipes, strict validation and budgets on receipt, moderation of display text, fallback when refused ([ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md)) |
| Stripped or forged attribution | A modified client removes the original author when resharing | **Not preventable**: attribution and permissions are enforced by applications and validators, not cryptographically. Mitigations: mandatory author (W2, S16), remix permission (S17), lineage hashes, reports, hash blocking, and Ed25519 signatures that make displayed attribution tamper-evident (M5). Hashes do not establish authorship ([RECIPE_INTEGRITY](../security/RECIPE_INTEGRITY.md)) |
| Personal data in recipes | A Matrix id or email in `meta.author` spreads with every copy | Pseudonymous Creator IDs only; schema and S16 reject identifier-shaped values; names resolved from the creator directory ([CREATOR_IDENTITY](../security/CREATOR_IDENTITY.md)) |
| Signing key exposure | A private key copied into a recipe | Recipes hold only public signatures; private keys stay in the device keystore ([ADR-0023](../decisions/ADR-0023-ed25519-attribution-signatures.md)) |
| Spoofed or altered shared recipes | Recipe swapped in transit | `recipeHash` (the content hash) in the wire form ([ADR-0013](../decisions/ADR-0013-custom-recipes-on-the-wire.md)); transport security is Halo's |
| External assets | Tracking pixels, malicious media | `assets` must be empty (`maxItems: 0`) until a signed asset pipeline exists |
| Supply chain | Copied copyleft code, compromised dependency | Clean-room rule ([AGENTS.md](../../AGENTS.md) rule 9); lockfiles; minimal dependencies; Dependabot (planned) |

## Trust boundaries

```mermaid
flowchart LR
  subgraph Untrusted
    U["User prompt"]
    M["Model output"]
    W["Recipe from the wire"]
    F["Imported file"]
  end
  subgraph Validated["Validated on every boundary"]
    S["AI service validator"]
    C["Studio validator"]
    R["Runtime validator<br/>(before every compile)"]
  end
  U --> S
  M --> S
  S --> C
  W --> R
  F --> C --> R
  R --> P["Compiler → plan → engines"]
```

No component trusts another's validation ([AGENTS.md](../../AGENTS.md) rule 5).

## AI service

Decided in [ADR-0017](../decisions/ADR-0017-ai-service-hosting-and-data.md):

- Hosting: centrally, inside Halo's backend infrastructure.
- Authentication: short-lived, user-scoped tokens issued by Halo's backend for a signed-in user; the service never
  sees Halo account credentials.
- Model provider keys stay server-side in the backend secret store; clients never call providers directly.
- Rate limits and quotas per user ([AI_AUTHORING_SPECIFICATION](../ai/AI_AUTHORING_SPECIFICATION.md#limits-initial)).
- Data ([ADR-0019](../decisions/ADR-0019-evaluation-data-consent-and-retention.md)): Halo's Privacy Policy is authoritative and Halo FX makes no
  independent retention commitments. No raw prompt or output retention by default; logs hold metrics only; evaluation
  logging is disabled unless the user explicitly opts in. Proposed, **pending Privacy Policy approval**: evaluation
  samples (pseudonymous) at most 30 days, aggregated non-identifying analytics at most 12 months. Withdrawal stops
  collection and triggers deletion. No model training on collected content without separate explicit consent.
- Transport: HTTPS only; request size limits before parsing.

## Creator identity and integrity

Recipes carry pseudonymous Creator IDs only ([CREATOR_IDENTITY](CREATOR_IDENTITY.md)). Content hashes, lineage hashes,
the signed hash blocklist (Halo Trust & Safety) and Ed25519 signatures are defined in
[RECIPE_INTEGRITY](RECIPE_INTEGRITY.md), including what they do **not** guarantee. The Creator Directory is run by the
Halo Backend Identity Service ([ADR-0024](../decisions/ADR-0024-identity-and-safety-operations.md)).

## Runtime hardening

- Parsers use bounded depth and size; numbers outside schema ranges are rejected, not clamped silently.
- Compilation is bounded by the budget, so a valid recipe cannot allocate unboundedly.
- Fallback is explicit: an unplayable recipe plays `requires.fallback` (a built-in id) or nothing, and reports why.

## Status

Recipe-level rules **implemented** in the schema and reference validator (`spec/`, `tools/spec-check`). Service and
runtime controls **specified** (M2–M4).
