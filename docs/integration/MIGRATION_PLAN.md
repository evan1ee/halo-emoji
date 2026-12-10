# Migration Plan — Halo → Halo FX

## 1. Purpose

How the effects engine moves from the Halo app (`evan1ee/halo`, branch `feat/effect-modules`, commit `7404580`) into
this repository without stopping Halo from shipping. Evidence for every item is in the
[audit](../audit/HALO_APP_ARCHITECTURE_AUDIT.md). In M0 **no engine code has been copied**; this plan is executed in M1–M3.

## 2. Principles

1. **Move, then change.** Extract with history first; refactor in this repository in separate, reviewed commits.
2. **No visible change.** The gate for each step is identical plan hashes for all 183 effects (fixed seed set) and the
   existing tests passing.
3. **One source.** During M1 `Components/Effects` is frozen in Halo; changes land only in `halo-fx`.
4. **Consumers pin versions.** Halo moves from a local path dependency to a tag only after the gate passes.

## 3. Classification

Paths are relative to `ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/` unless stated.

| Source | Class | Target | Notes |
|---|---|---|---|
| `Engine/EffectScript.swift` | Extract + Refactor | `HaloFXCore` | Execution plan and closed-form motion. Replace `SwiftUI.Color` with RGBA (D1); name `trail` variants (D3) |
| `Engine/EffectStage.swift` | Extract | `HaloFXCore` | Stage, scale, intensity, SplitMix entry |
| `Engine/EffectRecipe.swift`, `EffectRecipe+Experience.swift` | Extract + Refactor | `HaloFXCore` | Interpreter for schemas 1–3; becomes migrator + schema 4 compiler (M2) |
| `Engine/EffectRegistry.swift` | Extract + Refactor | `HaloFXLibrary` | Static registry → instance `EffectLibrary` (D2) |
| `Engine/EffectAdvanced.swift` | Extract | `HaloFXVisual` | Materials and soft shapes |
| `Engine/EffectTextFormation.swift` | Extract + Refactor | `HaloFXCore` + `HaloFXVisual` | Formation logic in the core; glyph outlines through an injected `GlyphOutlineProvider` (CoreText lives in Visual) ([ADR-0015](../decisions/ADR-0015-platform-independent-core.md)) |
| `Engine/EffectRenderer.swift` | Extract | `HaloFXVisual` | Canvas backend |
| `Engine/EffectPassLayer.swift` | Extract | `HaloFXVisual` | Metal stitchable pass layer |
| `Engine/EffectAudioEngine.swift` | Extract | `HaloFXAudio` | |
| `Engine/EffectHapticsEngine.swift` | Extract | `HaloFXHaptics` | |
| `Engine/EffectPlayer.swift` | Extract + Refactor | `HaloFXUI` | Becomes `HaloFXView`; `maximumDuration` moves to the core limits |
| `Experience/ExperienceSession.swift`, `ExperienceClock.swift`, `ExperienceProbes.swift` | Extract | `HaloFXRuntime` | |
| `Experience/ExperiencePreferences.swift` | Extract | `HaloFXRuntime` | `EffectSensoryPreferences` → `SensoryPreferences` |
| `Experience/EffectInteraction.swift` | Extract | `HaloFXRuntime` (responses), `HaloFXCore` (plan entries) | |
| `Experience/EffectVariation.swift` | Extract + Refactor | `HaloFXCore` | Profile from recipe metadata, not id substrings (D6) |
| `Modules/*.swift` (9 files) | Extract | `HaloFXCore` | Modules, budget, quality, noise, choreography |
| `GPU/EffectGPU.swift`, `EffectSoftShape.swift`, `EffectFrameStats.swift` | Extract | `HaloFXVisual` | |
| `GPU/EffectMetalRenderer.swift`, `EffectMetalSurface.swift` | Extract + Refactor | `HaloFXVisual` | Launch flag → `HaloFXConfiguration.renderer` (D5) |
| `Shaders/EffectPasses.metal` | Extract | `HaloFXVisual` resources | |
| `Library/*.swift`, `Library/Express/*.swift` (25 files, 128 choreographies) | Extract | `HaloFXLibrary` | All moved with identical plans (golden plans); after R1 only release effects stay in the build ([ADR-0026](../decisions/ADR-0026-archive-without-compatibility.md)); converted to a recipe only when exact ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)). Release or archive is decided by the [audit](../audit/EFFECT_QUALITY_AUDIT.md) ([ADR-0025](../decisions/ADR-0025-curated-first-release-catalogue.md)) |
| `../../Resources/EffectRecipes.json` (55 recipes) | Extract | `recipes/legacy/` + `HaloFXLibrary` | Migrated to schema 4 by the migrator; originals kept for migrator tests |
| `Tests/HaloDesignSystemTests/Effect*Tests.swift`, `ExperienceEngineTests.swift`, `ExperienceBook.swift` | Extract | `packages/ios/Tests` | |
| `docs/effects/experience/conformance/experience_core_v1.json` (repo root) | Extract | `spec/conformance/` | |
| `HaloDomain/Interactive/EffectModule.swift`, `EffectCatalog.swift` | Retain | Halo | Wire and catalog |
| `FeatureTimeline/EffectPlaybackCoordinator.swift`, `EffectPicker.swift`, `ExpressTab.swift`, `EffectViews.swift` | Retain | Halo | |
| `HaloDomain/Ports/PreferencesPort.swift` | Retain | Halo | |
| `web/src/features/effects/splitMix.ts`, `experienceCore.ts` (+ tests) | Extract | `@halo-fx/core` | Already conformance-tested |
| `web/src/features/effects/effectScript.ts`, `buildScript.ts`, `effectAdvanced.ts`, `effectTextFormation.ts` (+ tests) | Extract + Refactor | `@halo-fx/core` | Basis of the TS compiler; recipe interpreter added (M3) |
| `web/src/features/effects/effectRenderer.ts` | Replace | `@halo-fx/runtime-web` | Canvas 2D stays as the last fallback behind a backend interface; WebGL 2 / WebGPU added (M6) |
| `web/src/features/effects/effectAudio.ts` | Extract | `@halo-fx/runtime-web` | |
| `web/src/features/effects/effectHaptics.ts` | Replace | `@halo-fx/runtime-web` | Capability-reported haptics |
| `web/src/features/effects/library/*.ts` (119) | Extract | `@halo-fx/library` | Kept as native web presets; an effect moves to a recipe only when the recipe is exact; the 9 missing effects arrive as recipes ([ADR-0014](../decisions/ADR-0014-hybrid-native-and-recipe-effects.md)) |
| `web/src/features/effects/EffectPlayer.tsx`, `EffectCard.tsx`, `playbackCoordinator.ts` | Retain (card, coordinator) / Replace (player → `@halo-fx/react`) | Halo / `@halo-fx/react` | |
| Metal renderer on by default; live GPU simulation; 3D; external assets; Web passes | Defer | M6–M7 | ([ADR-0012](../decisions/ADR-0012-simulation-tiers.md)) |

## 4. Extraction sequence

```mermaid
flowchart TB
  A["1 Freeze Components/Effects in Halo<br/>(CODEOWNERS + CI check)"] --> B["2 git filter-repo in a scratch clone<br/>keep only effect paths, rename into packages/ios"]
  B --> C["3 Merge into halo-fx with --allow-unrelated-histories"]
  C --> D["4 Package.swift: HaloFX products<br/>tests compile unchanged"]
  D --> E["5 Baseline: record plan hashes (183 effects × seed set)"]
  E --> F["6 Refactors D1, D2, D5 in small commits<br/>hashes identical after each"]
  F --> G["7 Halo depends on packages/ios by path"]
  G --> H["8 Gate passes → tag 0.1.0<br/>Halo pins the tag, deletes Components/Effects"]
```

Status (M1): steps 2–4 are done; the workflow for the step 4 gate is [`.github/workflows/ios.yml`](../../.github/workflows/ios.yml). Steps 7
and 8 are implemented on Halo branch `feat/halo-fx-link` (not yet merged in Halo): Halo's `Components/Effects` is
deleted and `ios/Packages/HaloApple/Package.swift` pins `halo-fx` `exact: "0.1.0"`. Step 1 is moot once that branch
merges, as the engine no longer exists in Halo.

Commands for step 2 as run (in a scratch clone, never in the working Halo checkout). Compared with the first draft they
also keep `EffectPlayer.swift` from its earlier path (`Components/EffectPlayer.swift`, so its first commits survive) and
move `EffectRecipes.json` into the target's `Resources/`:

```bash
git clone --branch feat/effect-modules https://github.com/evan1ee/halo.git halo-extract
```

```bash
cd halo-extract && git filter-repo \
  --path ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects \
  --path ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/EffectPlayer.swift \
  --path ios/Packages/HaloApple/Sources/HaloDesignSystem/Resources/EffectRecipes.json \
  --path-glob 'ios/Packages/HaloApple/Tests/HaloDesignSystemTests/Effect*' \
  --path-glob 'ios/Packages/HaloApple/Tests/HaloDesignSystemTests/Experience*' \
  --path docs/effects/experience/conformance \
  --path-rename ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/Effects/:packages/ios/Sources/HaloFX/ \
  --path-rename ios/Packages/HaloApple/Sources/HaloDesignSystem/Components/EffectPlayer.swift:packages/ios/Sources/HaloFX/EffectPlayer.swift \
  --path-rename ios/Packages/HaloApple/Sources/HaloDesignSystem/Resources/EffectRecipes.json:packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json \
  --path-rename ios/Packages/HaloApple/Tests/HaloDesignSystemTests/:packages/ios/Tests/HaloFXTests/ \
  --path-rename docs/effects/experience/conformance/:spec/conformance/
```

The web extraction (M3) follows the same pattern for `web/src/features/effects` into `packages/web/core/src/legacy/`.

### 4.1 The core boundary, measured (M1)

Typechecking the plan, stage, registry, recipe interpreter, variation, interaction, modules and all of `Library/` on
Linux (Swift 6.2.3, `SwiftUI` replaced by Foundation and a colour stub) leaves exactly these platform dependencies. Each
is a refactor gated by identical golden plans (`spec/conformance/golden_plans_v1.json`, recorded
on the iOS Simulator from the unrefactored engine; `golden_plans_v2.json` from D1 on, see below):

| # | Dependency | Where | Refactor |
|---|---|---|---|
| 1 | `SwiftUI.Color` in the plan (D1) | `EffectScript`, `Library/**` (≈ 680 literals, ≈ 70 system colours) | Portable RGBA type; system colours stay named (they resolve per platform and theme) |
| 2 | Plan decisions read resolved colours (`isMetallic`, `isWarmEmber` through `EffectAdvanced.components`; variation `tint` through `Color.Resolved`) | `EffectAdvanced.swift`, `EffectVariation.swift` | The RGBA type reproduces Apple's resolution bit for bit (`Color.Resolved` is `Float`); reference: `spec/conformance/apple_color_resolution.json` |
| 3 | `EffectPlayer.Intensity` lives in the SwiftUI view | `EffectStage`, `EffectTextFormation` | Move to the core; the view keeps a typealias for source compatibility |
| 4 | `CGVector` (absent from swift-corelibs-foundation) | `EffectScript.Particle.velocity`, modules | Portable vector type with `dx`, `dy` |
| 5 | `EffectDeviceFacts.current` reads `ProcessInfo` and Metal | `EffectQuality.swift` | Facts and tier policy stay in the core; `current` moves to the runtime |
| 6 | `fitPasses` reads whether the metallib ships (a default argument) | `LightSurfaceModule.swift` | An explicit input of the plan, like the tier; the runtime passes the real value |
| 7 | Glyph rasterising with CoreText / CoreGraphics | `EffectTextFormation.samplePoints` | Injected `GlyphRasterizer` (message → 8-bit grey bitmap); sampling, stride and the seeded shuffle stay in the core |
| 8 | Drawing code mixed with plan helpers | `EffectAdvanced.swift` | Split: plan helpers (`assignSheetMaterials`, `fallingPlate`, ember tests) to the core, drawing to `HaloFXVisual` |
| 9 | The recipe book loads `EffectRecipes.json` through `Bundle.module` | `EffectRecipe.swift` (`EffectRecipeBook`) | None expected: SwiftPM resources and `Bundle.module` work in swift-corelibs-foundation, so the JSON moves with the core target |

Nothing else in those files, or in the 128 choreographies, depends on an Apple framework.

Status (each gated by the golden plans on macOS CI):

- **Implemented:**
  - 3: `EffectIntensity` in `packages/ios/Sources/HaloFXCore/EffectValues.swift`; `EffectPlayer.Intensity` is a typealias.
  - 4: `EffectVector` in the same file; the renderer and GPU code keep `CGVector`.
  - 5: `current` in `packages/ios/Sources/HaloFXRuntime/EffectDeviceFacts+Current.swift`.
  - 6: `EffectScript(shadersAvailable:)`, default `true`; `ExperienceSession` passes `EffectShaders.isAvailable`.
  - 7: `GlyphRasterizer` in `packages/ios/Sources/HaloFXCore/GlyphRasterizer.swift`; the CoreText implementation is
    `CoreTextGlyphRasterizer.swift` beside it. `EffectScript(glyphs:)` without a rasterizer forms no message.
  - 1, 2 (D1): `EffectColor` in `packages/ios/Sources/HaloFXCore/EffectColor.swift`: sRGB components as written, and
    a name for system colours, which each runtime draws as its own (`GPU/EffectColor+SwiftUI.swift`). Plan decisions
    (`isMetallic`, `isWarmEmber`, the variation tint) read the components as written, on every platform.
  - 8: the plan helpers moved to `Engine/EffectMaterials.swift`; `EffectAdvanced` keeps the drawing.
  - The core file set (Engine plan files, Experience plan files, Modules, Library) typechecks and runs on Linux
    (Swift 6.2.3) with no stubs except `Bundle.module`, which SwiftPM generates for a package target (9).
- **The one re-pin (D1).** Apple resolves colours in Float32, so the old plans' decisions saw values such as
  0.6000000238 for 0.6. Reproducing that portably was not possible (24 probes; a Linux libm differs), so by decision
  the plan reads colours as written and the golden plans were recorded once more as `golden_plans_v2.json`. Evidence
  that nothing visible changed: running all 183 effects × 3 seeds × 3 intensities × 3 tiers on Linux, deciding
  materials with exact values against Apple's Float32 values (equal to Apple's recorded components at every threshold
  value, `spec/conformance/apple_color_resolution.json`), changed one particle class: `celebration`'s gold confetti
  `(0.95, 0.6, 0.2)` turned from foil to paper. The thresholds are now inclusive where Float32 rounds the threshold
  value up (0.6, 0.72, 0.85) or down (0.65), and the same run then changes no material. What remains is colour values
  moved by about 1e-7, far below one step of 8- or 10-bit colour output. The ids stay (ADR-0026: an implementation-level change).
- **Implemented (D3, D6, 2026-12-10):** shape variants are typed enums in `HaloFXCore/EffectShapeVariants.swift` that the
  renderer switches on (registry revision 5 names all 31); variation families are declared by recipes and definitions,
  with the archive's guesses frozen in `EffectArchive.families` ([VARIATION_SYSTEM](../multimodal/VARIATION_SYSTEM.md#design-decisions)).
  Golden plans and Canvas pixels unchanged.
- **Implemented (D2, D5):** `EffectLibrary` (instance registry, `Engine/EffectLibrary.swift`) and `HaloFXConfiguration`
  (`Experience/HaloFXConfiguration.swift`, replacing `-HaloEffectsMetal`); golden plans unchanged.
- **Implemented (target split):** `HaloFXCore`, `HaloFXLibrary`, `HaloFXVisual`, `HaloFXAudio`, `HaloFXHaptics`,
  `HaloFXRuntime`, `HaloFXUI` and the `HaloFX` umbrella ([MODULE_ARCHITECTURE](../architecture/MODULE_ARCHITECTURE.md#status));
  the Linux CI job for the core (`.github/workflows/core-linux.yml`) checks item 9. Golden plans are unchanged: 137 + 3 tests
  pass on the iOS Simulator; the portable suite passes on macOS (bit-exact goldens) and on Linux (golden comparison
  skipped: libm differs, ADR-0015 amendment).

## 5. Package layout and consumption

| Ecosystem | Layout | Versioning | Consumer |
|---|---|---|---|
| SPM | `Package.swift` at the repository root, sources in `packages/ios/` (SPM resolves a package from the root of a Git repository) | Plain SemVer tags `X.Y.Z` | Halo `HaloApple/Package.swift` |
| npm | Workspaces `packages/web/*` | Same version as the Swift train; tags `web-vX.Y.Z` | Halo `web/package.json` |
| Spec | `spec/` versioned by recipe schema and registry revision | `recipeSchema`, `registry` integers | Everything |

Details: [ADR-0009](../decisions/ADR-0009-distribution-and-versioning.md), [RELEASE_PROCESS](../quality/RELEASE_PROCESS.md).

## 6. First modules

In order: `HaloFXCore` (plan, stage, SplitMix, variation, modules, budget: the deterministic heart, platform-independent
after D1, [ADR-0015](../decisions/ADR-0015-platform-independent-core.md)), then `HaloFXLibrary`, `HaloFXVisual`, `HaloFXAudio`, `HaloFXHaptics`, `HaloFXRuntime`, `HaloFXUI`. On the web:
`@halo-fx/spec`, then `@halo-fx/core`.

## 7. Rollback

Until step 8 Halo still contains the frozen engine; reverting the dependency switch restores it. After step 8 Halo
pins a tag, so a bad release is rolled back by pinning the previous tag.
