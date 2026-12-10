# Roadmap

Milestones are ordered by dependency. Each one ends with a gate that must pass before the next starts. Every milestone
keeps the Halo app shipping: the app keeps playing the same shows, sounds and haptics throughout.

```mermaid
flowchart LR
  M0[M0 Foundation] --> M1[M1 Extract iOS engine]
  M1 --> M2[M2 Recipe v4 + public API on iOS]
  M2 --> M3[M3 Web core + recipe parity]
  M2 --> M4[M4 AI authoring with Claude Code]
  M3 --> M5[M5 Studio in Halo]
  M2 --> M6[M6 GPU backends]
  M2 --> E1[E1 Engine completion on iOS]
  E1 --> R1[R1 Curated release catalogue]
  E1 --> M4
  M6 --> R1
  M3 --> M6
  M6 --> M7[M7 Simulation expansion and 3D]
  E1 --> M7
```

## M0 — Foundation *(this milestone, done)*

Audit, architecture, specification artifacts (Recipe schema 4, Capability Registry rev 1), reference validator,
repository layout, ADRs. Gate: `npm run check` passes in CI.

## M1 — Extract the iOS engine

Goal: Halo consumes the engine from this repository with no visible change.

**Done in this repository (2026-12-10); two steps outside it remain.** Items 1–5 are implemented:
- the extraction with history;
- the refactors:
  - the platform-independent core, built and tested on Linux in `core-linux.yml`;
  - the seven-module split;
  - D2 (`EffectLibrary`) and D5 (`HaloFXConfiguration`);
- the generated registry;
- the conformance vectors;
- the `0.1.0` pin in Halo.

Gate evidence, observed locally:
- all 137 tests that moved from Halo pass on the iOS Simulator (iPhone 17, iOS 26, `xcodebuild` as `ios.yml` runs it),
  with every golden plan identical;
- the 6 portable tests pass on macOS and Linux.

Not done here:
- **A green hosted run of `ios.yml`.** GitHub has not assigned a `macos-26` runner to this repository, and both
  attempts were cancelled unassigned; rerun it once a runner is available.
- **Freezing `Components/Effects` in Halo (migration step 1).** This is a change in the Halo repository, to make once
  Halo builds from a tag that carries the split.

1. Move `HaloDesignSystem/Components/Effects/**`, `Resources/EffectRecipes.json` and the effect tests into
   `packages/ios` with history (`git filter-repo`), as the Swift package `HaloFX`
   ([MIGRATION_PLAN §4](docs/integration/MIGRATION_PLAN.md#4-extraction-sequence)).
2. Refactors that extraction needs: a platform-independent core that builds and tests on Linux
   ([ADR-0015](docs/decisions/ADR-0015-platform-independent-core.md)) (replace `SwiftUI.Color` in the plan with RGBA), an instance-based
   registry instead of static globals, configuration instead of launch arguments
   ([MIGRATION_PLAN §3](docs/integration/MIGRATION_PLAN.md#3-classification)).
3. Generate the Capability Registry from the Swift runtime. Retire `tools/spec-check/registry-bootstrap.py`.
   **Implemented** (registry revision 3): `EffectCapabilities` export, `CapabilityRegistryTests`; the bootstrap is deleted.
4. Move the conformance vectors (`experience_core_v1.json`) into `spec/conformance`.
5. Halo depends on `HaloFX` (a local path first, then a tag). Implemented on Halo branch `feat/halo-fx-link`:
   pinned to `0.1.0`.

Gate: every test that existed before the move passes on macOS CI. Plan hashes of all 183 effects are identical before
and after the move (seed set fixed). All 183 move, including those that will be archived: the audit and the redesigns
start from what Halo shipped ([ADR-0026](docs/decisions/ADR-0026-archive-without-compatibility.md)).

## M2 — Recipe schema 4 and the public API on iOS

- Swift parser for schema 4, and a migrator from schemas 1–3 to 4. The 55 shipped recipes compile to identical plans
  before and after migration.
- Public API: `play`, `playRecipe`, `register`, `preview`, `stop` ([IOS_INTEGRATION](docs/integration/IOS_INTEGRATION.md)).
- Shape variants named in the registry (removes the numeric `trail` overloading).
- First physical-device validation: frame time, audio and haptic sync on the iPhone 13 reference (60 FPS at the
  `mobile` tier) and on a ProMotion device (120 FPS opt-in), plus the 30 FPS fallback
  ([ADR-0016](docs/decisions/ADR-0016-platform-minimums-and-performance-targets.md)).

Gate: migration goldens are equal; device numbers are recorded in [PERFORMANCE_BUDGETS](docs/performance/PERFORMANCE_BUDGETS.md).

**Status (in-repo work done; device validation open).**
- Schema 4 reader and migrator: `packages/ios/Sources/HaloFXCore/EffectRecipeMigration.swift` (migrate, lower),
  `EffectRecipeReader.swift` (size, JSON, version, structure against the embedded schema, `requires`, semantics),
  `RecipeSchemaValidator.swift`. The bundle now holds 83 recipes (the 55 of the plan plus the v1 catalogue's 28); all 83
  compile to identical plans read directly and through migrate → validate → lower, for seeds {0, 1, 42, 2^63} × 3
  intensities × 3 stage sizes (`Tests/HaloFXCoreTests/RecipeMigrationTests.swift`, passing on macOS, Linux and the iOS
  Simulator). The migrated recipes are pinned in `spec/conformance/migration_v4.json` and pass the reference validator,
  except 35 pinned legacy findings (S4 shared beat/act labels, S12 over 5 s) that fixing would change release plans.
- Public API: `HaloFXEngine` with `play`, `playRecipe`, `register`, `preview`, `stop`, `validate`, and `HaloFXSurface`
  / `HaloFXSurfaceView` (`packages/ios/Sources/HaloFXUI/HaloFXEngine.swift`; `Tests/HaloFXTests/HaloFXEngineTests.swift`).
- Shape variants named: `shape.orb.*`, `shape.butterfly.*`, `shape.pixel.*` join `shape.confetti.*` in registry
  revision 4 (`HaloFXCore/EffectShapeVariants.swift`); schema 4 recipes name them, schema 1–3 keep the numeric `trail`.
- Open (external): the first physical-device validation on an iPhone 13 and a ProMotion device. Steps are in
  [PERFORMANCE_BUDGETS](docs/performance/PERFORMANCE_BUDGETS.md); no device numbers are recorded yet.

## E1 — Engine completion on iOS

Complete the multi-engine architecture on iOS without duplicating anything that exists. The audit and the reasons for
each item are in [MULTI_ENGINE_ARCHITECTURE](docs/architecture/MULTI_ENGINE_ARCHITECTURE.md) (§4, §9). It also builds
the engine capabilities the v1.0 redesign briefs need
([V1_REDESIGN_BRIEFS](docs/catalogue/V1_REDESIGN_BRIEFS.md#2-capabilities-the-briefs-need), C1–C12). No new modality
engine is needed.

**P1: complete the contract and remove forced fallbacks**
1. A visual engine protocol, so all three engines meet the modality contract (sound and touch already do).
2. The Metal layer draws bloom, so shows with bloom are no longer kept on Canvas.
3. One offline renderer (Canvas, Metal soft fill, passes, offline-mixed sound) at a fixed frame rate. It serves the
   review kit (today Canvas only, silent), M4's render host and any later video export.
4. Scene light: one key light, ambient level and flash fill that every renderer follows. Needs approval: a new recipe
   block.
5. Depth (C6), in progress.

**P2: the remaining redesign capabilities, and the base for GPU simulation**
1. Physics: 2D rigid bodies, collision, constraints, as a T1 composition module baked at compile time. Moved here from
   M7; needs an ADR on the solver and its determinism first.
2. Procedural geometry in Shape & Growth: parametric paths, recursive growth, tile fields, filled water bodies
   (C10–C12).
3. Colour grade (C7) as a colour-stage pass; squash and stretch (C8) in the renderer; camera punch (C9); finish
   tapered glowing strokes and beams with haze (C3).
4. A GPU compute layer in `EffectGPU` (pipelines, per-show buffers, fencing), needed before any T2 module.

Gate: every P1 and P2 item is built with tests on macOS, the iOS Simulator and (for the portable core) Linux. Golden
plans and plan vectors change only where a change is intended, and are re-recorded in that change. The
[architecture document](docs/architecture/MULTI_ENGINE_ARCHITECTURE.md) shows every item BUILT. Device cost of the new
renderer work is measured on the iPhone 16 and recorded.

**Status (2026-12-10): started.** Built (renderer only, golden plans unchanged):
- C1 lit emblems;
- C2 bloom (Canvas; Metal is P1);
- part of C3: tapered strokes and bolts;
- C4 textured smoke and sprite fire.

In progress: C6 depth. Decisions open: the five in the architecture document (§10).

## R1 — Curated release catalogue

Quality first ([ADR-0025](docs/decisions/ADR-0025-curated-first-release-catalogue.md)): the first release offers about
30 exceptional effects. The rest are archived with no playback or compatibility guarantee
([ADR-0026](docs/decisions/ADR-0026-archive-without-compatibility.md)).

1. **Audit** (done): all 175 measured effects scored on visual quality, originality, performance and technical
   potential; 30 candidates selected under diversity rules ([EFFECT_QUALITY_AUDIT](docs/audit/EFFECT_QUALITY_AUDIT.md)).
2. Measure and audit the 8 showcase recipes; they may displace the lowest-ranked candidates.
3. Human review on video (Gate D) of every candidate, Dark and Light.
4. Modernise: GPU path for `aurora` and `lighthouse` (over the 60 FPS budget) and for 120 FPS where it pays; sensory
   design pass for the 10 thin candidates; new `fun` effects to fill that category.
5. Split the library: `HaloFXLibrary` holds the release effects; archived effects leave the build.

Gate: every release effect passes [EFFECT_ACCEPTANCE](docs/quality/EFFECT_ACCEPTANCE.md) on the iPhone 13 reference.

**Status (2026-12-10).** ADR-0027 made the release the 30 v1.0 recipes, which supersedes items 2 and 4 as written
(their effects are archived; `fun` is not a v1.0 category). Done in-repo:
- Item 2: the 8 showcase recipes and the 30 measured as plan features and rendered similarity
  ([audit §6.1](docs/audit/EFFECT_QUALITY_AUDIT.md#61-update-2026-12-10-r1-measured-in-this-repository-and-superseded-as-a-selection)).
  Findings: 12 release effects below the sensory threshold and 5 release pairs at ≥ 0.85 similarity, both open product
  decisions (changing a release effect needs a new id).
- Item 5: the split. `HaloFXLibrary` holds exactly the 30 (`EffectLibrary.standard`, catalogue order, checked by
  `npm run check`); the 128 choreographies and 53 archived recipes moved to the opt-in `HaloFXArchive` module and product
  (`EffectLibrary.complete`, `.archive`). Every golden plan is unchanged, and each release effect plays the identical plan
  from the release and the complete library (`EffectLibraryTests`).

Open (external): Gate D human video review (item 3) and the iPhone 13 on-screen acceptance run.
Halo adopting the release catalogue in its picker is a Halo product decision, taken after this gate.

**Redesign (2026-12-10).** The 30 shipped in 0.2.0 without a visual review, and the rendered evidence shows they fall
short. 5 of 30 pass the automated visual gates; the eight best archived effects, all native choreographies, pass every
gate. The work:
- They are redesigned under the same ids (ADR-0027 amendment: an effect is fixed from its acceptance).
- The process: [EFFECT_QUALITY_PROCESS](docs/quality/EFFECT_QUALITY_PROCESS.md). Each effect needs a brief, a review
  loop, automated frame gates (Q1, Q2 and Q4 implemented), a blind human review (the kit is implemented) and a device
  run.
- The briefs: [V1_REDESIGN_BRIEFS](docs/catalogue/V1_REDESIGN_BRIEFS.md). The capabilities they need are built in E1.

The redesign waves start once the E1 P1 items that the briefs rely on are built.

## M3 — Web core and recipe parity

- Extract `web/src/features/effects` into `@halo-fx/core`, `@halo-fx/library` (the hand-ported effects kept as native
  web presets, [ADR-0014](docs/decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) and `@halo-fx/runtime-web`.
- The 9 effects missing on the web arrive as recipes.
- TypeScript recipe interpreter and migrator; capability modules (field, shapes, environment) on the web.
- Cross-platform plan-hash conformance for every preset recipe, and for native presets present on both platforms.

Gate: [CROSS_PLATFORM_VALIDATION](docs/quality/CROSS_PLATFORM_VALIDATION.md) level 1 and 2 pass for every recipe.

**Status (2026-12-10): started.** `@halo-fx/core` holds SplitMix and the Experience Core, conformance-tested against the
iOS vectors in CI, without Halo's id-guessed variation family (D6). The composition core, the library and the runtime are
next ([WEB_INTEGRATION](docs/integration/WEB_INTEGRATION.md#status)).

## M4 — AI authoring with Claude Code

No AI service ([ADR-0029](docs/decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md), superseding the hosted
service of ADR-0017). Claude Code authors with the `halo-fx-author` Skill and a local Halo FX MCP server that drives
the real engine. Steps: render host, MCP tools, Skill, `sky_lanterns` benchmark, library publishing, then the
capability extensions the benchmark finds ([AUTHORING_MIGRATION_PLAN](docs/ai/AUTHORING_MIGRATION_PLAN.md#6-increments)).
Gate: the tornado brief runs end to end (brief, design, recipe, validation, render, inspection, refinement, profile,
approved publication) ([definition of done](docs/ai/AUTHORING_MIGRATION_PLAN.md#7-definition-of-done)), and every
library recipe carries a report that matches its content hash.

**Status (2026-12-10):** plan and specifications written; implementation not started. The render host is E1's offline
renderer, not a second renderer.

## M5 — Studio in Halo

Live preview, parameter editing, save, export/import, and sharing over Matrix with the
custom-recipe wire format: 32 KB inline, strict validation, budgets and moderation
([ADR-0013](docs/decisions/ADR-0013-custom-recipes-on-the-wire.md)).

## M6 — GPU backends

The Metal soft-fill renderer on by default (done on iOS/macOS, [ADR-0028](docs/decisions/ADR-0028-metal-soft-fill-on-by-default.md)). WebGPU backend with a WebGL 2 fallback.

**iOS/macOS part, status (2026-12-10).** Implemented ([METAL_RENDERING](docs/rendering/METAL_RENDERING.md#status)):
Metal is the default (`.automatic`) wherever it covers the show, with the clean fallback to Canvas for the whole show on
GPU errors, stalls, or 20 frames in a row over the 8 ms GPU budget; the macOS surface; the timing harness
(`HaloFXProfiler`, `tools/device-harness`). Measured (a record since ADR-0028): an Apple M2 Mac (9 of 20 effects pass the
strict per-effect criterion) and an iPhone 16 (12 of 20; only `tornado_chaos` is over the GPU budget, and it falls back
at run time). Fallback verified on-screen on the iPhone 16 (`tornado_chaos` and `waterfall` fall back; three
heavy effects keep Metal at about 60 FPS, measured through the probe). Corrected 2026-12-10: until then the player itself
never drew the Metal layers (ADR-0028 correction); it does now for shows without colour or distortion passes, and the
ADR-0020 quality governor is built and stepped down on the iPhone 16 (`waterfall`, L1). Open (external): the iPhone 13
reference run.
The WebGPU part waits for M3. Metal drawing bloom, and a GPU compute layer, are part of E1.

## M7 — Simulation expansion and 3D

Baked grid fluids, then T2 live GPU modules (high-resolution fluid, large particle counts), then a 3D scene plan
([3D_ARCHITECTURE](docs/rendering/3D_ARCHITECTURE.md), [ADR-0012](docs/decisions/ADR-0012-simulation-tiers.md)).
2D rigid-body physics moved to E1. Polish that waits for this milestone or a decision: tone mapping (with the
extended-range rendering decision), distance attenuation of sound from depth, and morphing of filled shapes. 3D
readiness and its dependencies: [MULTI_ENGINE_ARCHITECTURE §7](docs/architecture/MULTI_ENGINE_ARCHITECTURE.md#7-3d-readiness).

## Not planned

Arbitrary user shaders or scripts in recipes. External asset URLs in recipes (until a signed asset pipeline exists).
Server-side rendering of shows. AR. Full-frame motion blur, cast shadows, mesh deformation in 2D, positional (HRTF)
audio before 3D, and a shared Metal/WebGPU wrapper layer
([MULTI_ENGINE_ARCHITECTURE §5](docs/architecture/MULTI_ENGINE_ARCHITECTURE.md#5-recommended-additions-by-kind)).
