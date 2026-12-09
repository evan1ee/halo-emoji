# AI Architecture — Halo FX AI Authoring Service

## Purpose

The Halo FX AI Authoring Service turns creative intent in natural language into **valid schema 4 recipes**. It never
renders and never generates code ([ADR-0008](../decisions/ADR-0008-ai-generates-recipes-only.md)). It is a single
TypeScript/Node deployable in `services/ai-authoring`.

## Responsibilities

| Capability | Endpoint | Doc |
|---|---|---|
| Generation | `POST /v1/recipes:generate` | [AI_GENERATION](AI_GENERATION.md) |
| Composition | `POST /v1/recipes:compose` | [AI_COMPOSITION](AI_COMPOSITION.md) |
| Evolution | `POST /v1/recipes:evolve` | [AI_EVOLUTION](AI_EVOLUTION.md) |
| Variation | `POST /v1/recipes:vary` | [AI_EVOLUTION](AI_EVOLUTION.md#variation-recipesvary) |
| Optimisation | `POST /v1/recipes:optimize` | [AI_GENERATION](AI_GENERATION.md#optimisation) |
| Validation | `POST /v1/recipes:validate` | [AI_VALIDATION](AI_VALIDATION.md) |
| Capability discovery | `GET /v1/capabilities` | [CAPABILITY_REGISTRY](CAPABILITY_REGISTRY.md) |

The full API contract is in [AI_AUTHORING_SPECIFICATION](AI_AUTHORING_SPECIFICATION.md).

## Architecture

```mermaid
flowchart TB
  Client["Studio (Halo iOS / Web)"] -->|HTTPS + user-scoped token| GW["API layer<br/>auth · rate limit · quotas · request limits"]
  GW --> Orc["Authoring pipeline"]
  subgraph Orc["Authoring pipeline (per request)"]
    direction TB
    Intent["1 Intent understanding<br/>→ effect brief (structured)"]
    Ctx["2 Capability context<br/>registry slice for the targets + relevant presets"]
    Gen["3 Generate / compose / evolve<br/>schema-constrained model call"]
    Val["4 Validate<br/>@halo-fx/core: V0–V4 + budget estimate"]
    Rep["5 Repair loop<br/>≤ 2 rounds with the problems as feedback"]
    Opt["6 Optimise<br/>deterministic passes to fit the budget and targets"]
    Intent --> Ctx --> Gen --> Val
    Val -->|problems| Rep --> Val
    Val -->|ok| Opt
  end
  Orc --> Prov["Model provider abstraction"]
  Prov --> P1["Anthropic Claude (default, ADR-0017)"]
  Prov --> P2["Other providers (pluggable)"]
  Orc --> Core["@halo-fx/core + @halo-fx/spec<br/>(schema, registry, migrator, validator)"]
  Orc --> Lib["Preset index<br/>(metadata + recipes for composition)"]
  GW --> Obs["Telemetry: latency, validity, repairs, tokens<br/>(no prompt storage by default)"]
```

## Key design decisions

1. **The registry is the world model.** The model sees only capabilities that are playable on the requested targets.
   It cannot reference anything else, and the validator rejects it if it tries ([ADR-0005](../decisions/ADR-0005-capability-registry.md)).
2. **Structured output, then validation, then bounded repair.** The model call is constrained by the JSON Schema.
   Semantic problems (S-rules) are fed back with their JSON Pointers. After 2 failed repairs the service returns an
   error, never an invalid recipe.
3. **Deterministic post-processing.** Optimisation (budget fitting, target restriction, `requires` computation) is
   code, not a model call, so it is testable and cheap.
4. **Evolution edits; it does not rewrite.** Evolve returns an RFC 6902 JSON Patch against the given recipe. Unrelated
   parts stay byte-identical ([AI_EVOLUTION](AI_EVOLUTION.md)).
5. **Stateless service, no retention by default.** The client sends the current recipe with each request. The service
   stores no recipes, prompts or outputs; evaluation samples exist only for users who explicitly opt in, are kept
   at most 30 days (proposed, pending Privacy Policy approval) and are never used for training without separate consent
   ([ADR-0017](../decisions/ADR-0017-ai-service-hosting-and-data.md), [ADR-0019](../decisions/ADR-0019-evaluation-data-consent-and-retention.md)).
6. **The server generates; clients play.** Real-time rendering never depends on the service. A generated recipe is
   saved on the device and plays offline.

## Interfaces and dependencies

- Hosting: centrally in Halo's backend infrastructure ([ADR-0017](../decisions/ADR-0017-ai-service-hosting-and-data.md)).
- In: the Studio (Halo app) with a short-lived, user-scoped token from Halo's backend (see [SECURITY_MODEL](../security/SECURITY_MODEL.md#ai-service)).
- Out: model providers over HTTPS. Shared code: `@halo-fx/spec`, `@halo-fx/core`.
- No dependency on Metal, WebGPU or any runtime renderer.

## Status

**Specified.** Implementation is M4 and depends on `@halo-fx/core` (M3) for the validator and migrator. Until then the
reference validator in `tools/spec-check` is the contract the service must match.

## Extension points

New providers (the `ModelProvider` interface); retrieval over a growing library of community recipes; evaluation jobs
(batch prompts → validity and preference metrics); image or audio references as intent input (as descriptions only;
assets remain out of recipes).
