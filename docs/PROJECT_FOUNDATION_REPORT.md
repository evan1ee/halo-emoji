# Project Foundation Report — Milestone 0

## Summary

Halo FX now exists as an independent repository with an evidence-based audit of the Halo effects engine, an
architecture for a cross-platform multimodal effects platform, a machine-checked specification (Recipe schema 4 and
Capability Registry revision 1), a reference validator, 60+ documents with 13 ADRs, and a migration plan. **No engine
code has been copied yet**: by decision, extraction is Milestone 1.

## What was inspected

Source: `evan1ee/halo`, branch `feat/effect-modules`, commit `7404580`.

| Area | Scope read |
|---|---|
| iOS engine | `HaloDesignSystem/Components/Effects`: Engine (12 files, 5,855 lines), Experience (6, 785), GPU (5, 969), Library (25, 6,764), Modules (9, 1,153), Shaders (1, 113) |
| Recipes | `Resources/EffectRecipes.json`: 55 recipes (47 schema 1, 8 schema 3) |
| Web | `web/src/features/effects`: 24 files, 20,072 lines; 119 hand-ported choreographies |
| App seams | `EffectModule`, `EffectCatalog`, `EffectPlaybackCoordinator`, picker and views, `PreferencesPort` |
| Tests and evidence | About 110 Swift effect tests, 34 Vitest tests, conformance vectors, the iPhone 16 benchmark snapshot |
| Existing design docs | `docs/effects/**` in Halo, used as context and checked against code |

Every claim in the [audit](audit/HALO_APP_ARCHITECTURE_AUDIT.md) is marked verified in source, observation or
recommendation.

## What was created

| Area | Artefacts |
|---|---|
| Root | README, LICENSE (proprietary), CHANGELOG, ROADMAP (M0–M7), CONTRIBUTING, AGENTS (invariants) |
| Specification | [`spec/recipe/v4/recipe.schema.json`](../spec/recipe/v4/recipe.schema.json), [`spec/capabilities/`](../spec/README.md) (schema + registry: 178 capabilities with per-platform status and shared limits) |
| Tooling | [`tools/spec-check`](../tools/spec-check/README.md): Ajv strict structural validation, semantic rules, V0 envelope, docs/link/anchor gate, Mermaid parser check, ownership and wire rules, content hashes, blocklist matching and signature verification, 36 tests |
| Recipes | Four schema 4 examples (one a shared remix), validated in CI |
| Documentation | [Index](README.md): vision, architecture, rendering, simulation, multimodal, recipes, AI, Studio, integration, performance, security, quality |
| Decisions | [ADR-0001 to ADR-0024](decisions/README.md) |
| CI and templates | `.github/workflows/spec.yml`, pull-request and issue templates |

## Key decisions

| Decision | Record |
|---|---|
| Independent repository; Halo is the first consumer | [ADR-0001](decisions/ADR-0001-independent-repository.md) |
| iOS first; native backends per platform (Metal; WebGPU/WebGL 2/Canvas), no shared low-level renderer | [ADR-0002](decisions/ADR-0002-ios-first-native-backends.md) |
| Precomposed, deterministic execution plan; `frame = f(plan, t)` | [ADR-0003](decisions/ADR-0003-precomposed-deterministic-execution-plan.md) |
| Recipe schema 4 plus a migrator for schemas 1–3 | [ADR-0004](decisions/ADR-0004-recipe-v4-with-legacy-migrator.md) |
| Capability Registry as the shared world model | [ADR-0005](decisions/ADR-0005-capability-registry.md) |
| Seeded named streams for all variation | [ADR-0006](decisions/ADR-0006-seeded-stream-variation.md) |
| Independent modality engines on one clock | [ADR-0007](decisions/ADR-0007-independent-modality-engines-one-clock.md) |
| AI generates recipes only; TypeScript/Node service (service superseded 2026-12-10: AI authoring in Claude Code with a Skill and a local MCP server) | [ADR-0008](decisions/ADR-0008-ai-generates-recipes-only.md), [ADR-0029](decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md) |
| SwiftPM plain SemVer tags; npm `@halo-fx/*` on GitHub Packages | [ADR-0009](decisions/ADR-0009-distribution-and-versioning.md) |
| Proprietary licence | [ADR-0010](decisions/ADR-0010-proprietary-license.md) |
| Studio inside the Halo app | [ADR-0011](decisions/ADR-0011-studio-in-halo-app.md) |
| Simulation tiers T0/T1/T2 | [ADR-0012](decisions/ADR-0012-simulation-tiers.md) |
| Custom recipes on the wire, 32 KB inline | [ADR-0013](decisions/ADR-0013-custom-recipes-on-the-wire.md) |
| Hybrid native presets and recipes | [ADR-0014](decisions/ADR-0014-hybrid-native-and-recipe-effects.md) |
| Platform-independent core | [ADR-0015](decisions/ADR-0015-platform-independent-core.md) |
| iOS/macOS 26 minimum; iPhone 13 reference; 60/30/120 FPS | [ADR-0016](decisions/ADR-0016-platform-minimums-and-performance-targets.md) |
| AI service in Halo's backend; user-scoped tokens; no retention by default (superseded: no AI service) | [ADR-0017](decisions/ADR-0017-ai-service-hosting-and-data.md), [ADR-0029](decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md) |
| Recipe ownership, attribution, lineage and sharing permissions | [ADR-0018](decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md) |
| Evaluation data consent and retention | [ADR-0019](decisions/ADR-0019-evaluation-data-consent-and-retention.md) |
| Adaptive frame rate and quality | [ADR-0020](decisions/ADR-0020-adaptive-frame-rate-and-quality.md) |
| Pseudonymous creator identity and erasure | [ADR-0021](decisions/ADR-0021-pseudonymous-creator-identity.md) |
| Recipe integrity: hashes, lineage hashes, blocklist | [ADR-0022](decisions/ADR-0022-recipe-integrity-hashes-and-blocklist.md) |
| Ed25519 attribution signatures (design) | [ADR-0023](decisions/ADR-0023-ed25519-attribution-signatures.md) |
| Identity and Trust & Safety operations | [ADR-0024](decisions/ADR-0024-identity-and-safety-operations.md) |

## Reused, not redesigned

The execution model, SplitMix64 and named streams with their conformance vectors, the recipe vocabulary and draw-order
contract, capability modules with declared cost, separate modality engines on one clock with reader-first preferences,
and the budgets and tiers. See [audit §10](audit/HALO_APP_ARCHITECTURE_AUDIT.md#10-reused-unchanged-by-halo-fx).

## Approved decisions (2026-12-09)

The six open questions of the first M0 report were answered by the product owner and recorded as ADRs.

| # | Question | Decision | Record |
|---|---|---|---|
| 1 | Platform compatibility | iOS 26 / macOS 26 minimum | [ADR-0016](decisions/ADR-0016-platform-minimums-and-performance-targets.md) |
| 2 | AI provider and privacy | Claude by default behind a provider abstraction; no prompt retention by default; explicit opt-in logging. Superseded 2026-12-10: Claude Code is the author; no provider integration | [ADR-0017](decisions/ADR-0017-ai-service-hosting-and-data.md), [ADR-0029](decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md) |
| 3 | AI infrastructure | Centralised in Halo's backend; short-lived user-scoped tokens; provider keys server-side. Superseded 2026-12-10: local MCP server, no AI infrastructure | [ADR-0017](decisions/ADR-0017-ai-service-hosting-and-data.md), [ADR-0029](decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md) |
| 4 | Performance | iPhone 13 is the low-tier reference; 60 FPS primary, 30 FPS fallback, 120 FPS optional | [ADR-0016](decisions/ADR-0016-platform-minimums-and-performance-targets.md) |
| 5 | Effect architecture | Hybrid native + recipe: all 128 hand-written effects preserved; portable recipes introduced gradually | [ADR-0014](decisions/ADR-0014-hybrid-native-and-recipe-effects.md) |
| 6 | Recipe sharing | 32 KB initial limit; strict schema validation, resource budgets, moderation, sandboxed declarative execution | [ADR-0013](decisions/ADR-0013-custom-recipes-on-the-wire.md) (now Accepted) |
| — | Core portability | Halo FX Core is platform-independent | [ADR-0015](decisions/ADR-0015-platform-independent-core.md) |

### Follow-up decisions (2026-12-09)

| Topic | Decision | Record |
|---|---|---|
| Saving, remixing and attribution (M5) | Save, remix, reshare and report received recipes; mandatory creator attribution; original id, author and lineage preserved; remixers attributed separately; permissions `public`, `recipient-only`, `remix-restricted`; no commercial rights implied; ownership metadata in schema 4 | [ADR-0018](decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md), [RECIPE_SHARING](studio/RECIPE_SHARING.md) |
| Evaluation data (M4) | Privacy Policy authoritative; no raw prompts by default; opt-in samples ≤ 30 days, aggregates ≤ 12 months (pending Privacy Policy approval); withdrawal deletes; no training without separate consent | [ADR-0019](decisions/ADR-0019-evaluation-data-consent-and-retention.md) |
| Adaptive frame rate (M2) | 2 s rolling overload → 30 FPS, then non-essential reductions; serious thermal immediate; 10 s recovery with hysteresis; tuned on devices | [ADR-0020](decisions/ADR-0020-adaptive-frame-rate-and-quality.md) |
| Creator identity and erasure | Pseudonymous Creator IDs; no direct identifiers in recipes; public creator profile separate from the account; anonymous and deleted-creator states; post-deletion retention pending Privacy Policy approval | [ADR-0021](decisions/ADR-0021-pseudonymous-creator-identity.md), [CREATOR_IDENTITY](security/CREATOR_IDENTITY.md) |
| Recipe integrity | Canonical serialisation, SHA-256 content hashes, `parentHash`/`rootHash` lineage, reports and hash blocklist; enforcement is application-level, not cryptographic | [ADR-0022](decisions/ADR-0022-recipe-integrity-hashes-and-blocklist.md), [RECIPE_INTEGRITY](security/RECIPE_INTEGRITY.md) |
| Operations | Identity Service runs the Creator Directory; Trust & Safety runs the blocklist; refresh on launch, every 6 h and on critical notifications; signed updates with pinned keys and rollback protection | [ADR-0024](decisions/ADR-0024-identity-and-safety-operations.md) |
| Attribution signatures | Ed25519 over a canonical signed manifest; ancestor signatures preserved; remixers sign independently; key rotation and revocation; unsigned = unverified; implementation M5 or later | [ADR-0023](decisions/ADR-0023-ed25519-attribution-signatures.md) |

## Open questions

| # | Question | Status |
|---|---|---|
| Q1 | Account deletion: anonymous attribution in saved recipes preferred where legally permitted ([ADR-0024](decisions/ADR-0024-identity-and-safety-operations.md)) | Pending Halo Privacy Policy approval |
| Q2 | Retention: 30 days for opt-in evaluation data, 12 months for aggregated analytics (proposed) | Pending Halo Privacy Policy approval |

## Technical risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Swift/JS floating-point differences break plan equality (R1) | High | Medium | Quantised canonical plans and tolerant diffs ([CROSS_PLATFORM_VALIDATION](quality/CROSS_PLATFORM_VALIDATION.md)) |
| Extraction churn while Halo keeps shipping (R2) | Medium | Medium | Freeze, history-preserving extraction, plan-hash gate ([MIGRATION_PLAN](integration/MIGRATION_PLAN.md)) |
| Migrator not exact for all 55 legacy recipes | Medium | High | Proof obligation `plan(legacy) == plan(migrate(legacy))` at the M2 gate |
| No physical-device validation yet (D7) | High | Medium | Device gate in M2 on the iPhone 13 reference before Metal defaults on |
| Hand-ported web presets drift from iOS (hybrid model keeps them) | Medium | Medium | Plan-hash conformance for presets present on both platforms; new effects as recipes |
| Core refactor to platform independence touches text formation and colours | Medium | Medium | Small commits gated by identical plan hashes; Linux CI job from M1 |
| Web renderer parity costs more than estimated | Medium | Medium | Canvas 2D fallback stays; level-2 (plan) parity is the contract, pixels within tolerance |
| AI produces valid but poor effects | Medium | Medium | Evaluation sets and preference gating ([PROMPT_ENGINEERING](ai/PROMPT_ENGINEERING.md)) |
| Registry curated by hand drifts from code until M1 | Medium | Low | Generated from runtimes in M1; evidence paths per entry |

## First milestone: M1 — Extract the iOS engine

Goal: Halo consumes the engine from this repository with no visible change. Steps and gate are in
[ROADMAP](../ROADMAP.md#m1--extract-the-ios-engine) and [MIGRATION_PLAN §4](integration/MIGRATION_PLAN.md#4-extraction-sequence):
history-preserving extraction, a platform-independent core that builds on Linux (D1, ADR-0015), the 128 native
effects preserved (ADR-0014), an instance library (D2), renderer configuration (D5), the registry
generated from Swift, conformance vectors in `spec/conformance`, and identical plan hashes for all 183 effects.
