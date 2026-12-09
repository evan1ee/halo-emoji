# packages/ios — Swift package `HaloFX`

**Status: extracted (M1, in progress).** Minimum platforms iOS 26 and macOS 26 ([ADR-0016](../../docs/decisions/ADR-0016-platform-minimums-and-performance-targets.md)).
Extracted from Halo (`evan1ee/halo@feat/effect-modules`, commit `7404580`) with history
([MIGRATION_PLAN §4](../../docs/integration/MIGRATION_PLAN.md#4-extraction-sequence)). [`Package.swift`](../../Package.swift)
sits at the repository root, because SwiftPM resolves a package from the root of a Git repository.

Current layout (implemented): one library target holding the engine as it was in Halo.

```text
packages/ios/
  Sources/HaloFX/       Engine, Experience, GPU, Library (+ Express), Modules, Shaders, Resources/EffectRecipes.json
  Tests/HaloFXTests/    the 13 effect test files moved from HaloDesignSystemTests
```

Changes from the Halo sources: tests import `HaloFX` instead of `HaloDesignSystem`, and
`EffectVariationTests.conformanceURL` points at [`spec/conformance`](../../spec/conformance/experience_core_v1.json).
Everything else is byte-identical. Tests run on the iOS Simulator in [CI](../../.github/workflows/ios.yml).

Run locally (macOS with Xcode 26):

```bash
swift build
```

```bash
xcodebuild -scheme HaloFX -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Planned layout (the split comes after the plan-hash baseline, in separate commits):

```text
packages/ios/
  Sources/
    HaloFXCore/       plan, stage, SplitMix, variation, modules, budget, recipe migrator + compiler
                      (platform-independent: portable Foundation only, builds on Linux; ADR-0015)
    HaloFXLibrary/    release catalogue: the 30 v1.0 recipes (ADR-0027), EffectLibrary.standard
    HaloFXArchive/    archived effects, opt-in product: 128 choreographies + 53 recipes,
                      EffectLibrary.complete / .archive (no compatibility guarantee, ADR-0026)
    HaloFXVisual/     Canvas and Metal backends, passes, materials, shaders
    HaloFXAudio/      offline synthesis, AVAudioEngine playback
    HaloFXHaptics/    Core Haptics patterns
    HaloFXRuntime/    ExperienceSession, clock, probes, interaction, configuration, HaloFXEngine API
    HaloFXUI/         HaloFXView (successor of EffectPlayer)
  Tests/
    HaloFXTests/      the effect tests moved from Halo, plus golden plan hashes
```

Dependency rule: `Core` ← `Library`, `Visual`, `Audio`, `Haptics` ← `Runtime` ← `UI`
([MODULE_ARCHITECTURE](../../docs/architecture/MODULE_ARCHITECTURE.md)).
