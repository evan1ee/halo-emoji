# packages/ios — Swift package `HaloFX`

**Status: planned (M1).** Populated by extraction from Halo with history
([MIGRATION_PLAN §4](../../docs/integration/MIGRATION_PLAN.md#4-extraction-sequence)). `Package.swift` will sit at the
repository root, because SwiftPM resolves a package from the root of a Git repository.

Planned layout:

```text
packages/ios/
  Sources/
    HaloFXCore/       plan, stage, SplitMix, variation, modules, budget, recipe migrator + compiler (Foundation only)
    HaloFXLibrary/    presets: legacy choreographies and recipes; instance EffectLibrary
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
