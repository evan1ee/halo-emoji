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
| Tooling | [`tools/spec-check`](../tools/spec-check/README.md): Ajv strict structural validation, semantic rules, V0 envelope, docs/link/anchor gate, Mermaid parser check, 17 tests |
| Recipes | Three schema 4 examples, validated in CI |
| Documentation | [Index](README.md): vision, architecture, rendering, simulation, multimodal, recipes, AI, Studio, integration, performance, security, quality |
| Decisions | [ADR-0001 to ADR-0013](decisions/README.md) |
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
| AI generates recipes only; TypeScript/Node service | [ADR-0008](decisions/ADR-0008-ai-generates-recipes-only.md) |
| SwiftPM plain SemVer tags; npm `@halo-fx/*` on GitHub Packages | [ADR-0009](decisions/ADR-0009-distribution-and-versioning.md) |
| Proprietary licence | [ADR-0010](decisions/ADR-0010-proprietary-license.md) |
| Studio inside the Halo app | [ADR-0011](decisions/ADR-0011-studio-in-halo-app.md) |
| Simulation tiers T0/T1/T2 | [ADR-0012](decisions/ADR-0012-simulation-tiers.md) |
| Custom recipes on the wire (Proposed) | [ADR-0013](decisions/ADR-0013-custom-recipes-on-the-wire.md) |

## Reused, not redesigned

The execution model, SplitMix64 and named streams with their conformance vectors, the recipe vocabulary and draw-order
contract, capability modules with declared cost, separate modality engines on one clock with reader-first preferences,
and the budgets and tiers. See [audit §10](audit/HALO_APP_ARCHITECTURE_AUDIT.md#10-reused-unchanged-by-halo-fx).

## Open questions

| # | Question | Needed by |
|---|---|---|
| Q1 | Can the package support iOS/macOS versions lower than Halo's current 26, for other consumers? | M1 |
| Q2 | Which recipe text sizes and moderation rules does Halo want for custom recipes in messages (ADR-0013 is Proposed)? | M5 |
| Q3 | Confirm the default model provider (ADR-0008 proposes Anthropic Claude behind a provider abstraction), the data-retention policy, and whether opt-in prompt logging is acceptable | M4 |
| Q4 | Where does the AI service run (Halo's backend infrastructure or separate) and who issues its service tokens? | M4 |
| Q5 | Device lab: which devices define the `mobile` tier and the frame targets? | M2 |
| Q6 | Should the 128 handwritten choreographies all become recipes, or stay as legacy presets on iOS only? | M3 |

## Technical risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Swift/JS floating-point differences break plan equality (R1) | High | Medium | Quantised canonical plans and tolerant diffs ([CROSS_PLATFORM_VALIDATION](quality/CROSS_PLATFORM_VALIDATION.md)) |
| Extraction churn while Halo keeps shipping (R2) | Medium | Medium | Freeze, history-preserving extraction, plan-hash gate ([MIGRATION_PLAN](integration/MIGRATION_PLAN.md)) |
| Migrator not exact for all 55 legacy recipes | Medium | High | Proof obligation `plan(legacy) == plan(migrate(legacy))` at the M2 gate |
| No physical-device validation yet (D7) | High | Medium | Device gate in M2 before Metal defaults on |
| Web renderer parity costs more than estimated | Medium | Medium | Canvas 2D fallback stays; level-2 (plan) parity is the contract, pixels within tolerance |
| AI produces valid but poor effects | Medium | Medium | Evaluation sets and preference gating ([PROMPT_ENGINEERING](ai/PROMPT_ENGINEERING.md)) |
| Registry curated by hand drifts from code until M1 | Medium | Low | Generated from runtimes in M1; evidence paths per entry |

## First milestone: M1 — Extract the iOS engine

Goal: Halo consumes the engine from this repository with no visible change. Steps and gate are in
[ROADMAP](../ROADMAP.md#m1--extract-the-ios-engine) and [MIGRATION_PLAN §4](integration/MIGRATION_PLAN.md#4-extraction-sequence):
history-preserving extraction, a UI-free core (D1), an instance library (D2), renderer configuration (D5), the registry
generated from Swift, conformance vectors in `spec/conformance`, and identical plan hashes for all 183 effects.
