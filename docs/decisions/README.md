# Architecture Decision Records

Each ADR records one decision: its context, the decision, its consequences and the alternatives rejected. An ADR is
never edited to change its decision. It is superseded by a new ADR.

Status values: **Proposed** (not yet agreed; work may not depend on it), **Accepted**, **Superseded by ADR-NNNN**.

| ADR | Title | Status |
|---|---|---|
| [0001](ADR-0001-independent-repository.md) | Independent repository with spec, packages and service in one monorepo | Accepted |
| [0002](ADR-0002-ios-first-native-backends.md) | iOS first; a shared specification with native rendering backends | Accepted |
| [0003](ADR-0003-precomposed-deterministic-execution-plan.md) | Precomposed, deterministic execution plan (`frame = f(plan, t)`) | Accepted |
| [0004](ADR-0004-recipe-v4-with-legacy-migrator.md) | Recipe schema 4, plus a migrator for legacy schemas 1–3 | Accepted |
| [0005](ADR-0005-capability-registry.md) | Machine-readable Capability Registry as the single source of capabilities | Accepted |
| [0006](ADR-0006-seeded-stream-variation.md) | Seeded, named-stream variation with conformance vectors | Accepted |
| [0007](ADR-0007-independent-modality-engines-one-clock.md) | Independent visual, audio and haptic engines on one clock | Accepted |
| [0008](ADR-0008-ai-generates-recipes-only.md) | The AI service generates validated recipes only, in TypeScript | Accepted |
| [0009](ADR-0009-distribution-and-versioning.md) | Distribution through SwiftPM and npm, with independent version lines | Accepted |
| [0010](ADR-0010-proprietary-license.md) | Proprietary license | Accepted |
| [0011](ADR-0011-studio-in-halo-app.md) | Studio lives in the Halo app and previews through the runtime | Accepted |
| [0012](ADR-0012-simulation-tiers.md) | Three simulation tiers: closed-form, baked, live | Accepted |
| [0013](ADR-0013-custom-recipes-on-the-wire.md) | Custom recipes on the Matrix wire | Proposed |

Template: copy any ADR and keep its headings (Status, Date, Context, Decision, Consequences, Alternatives considered).
