# Cross-Platform Architecture

## Purpose

This document defines what is shared between iOS and Web, what is native, and how the two stay behaviorally identical.

## The shared/native split

```mermaid
flowchart TB
  subgraph Shared["Shared (specification, in spec/)"]
    Schema["Recipe schema 4"]
    Reg["Capability Registry + limits"]
    Sem["Composition semantics<br/>draw order · module order · units"]
    RNG["SplitMix64 · value noise · derive · streams · variation"]
    Vec["Conformance vectors<br/>RNG, noise, variation, plan hashes"]
  end
  subgraph iOS["iOS (Swift)"]
    IC["HaloFXCore: parser, migrator,<br/>validator, compiler"]
    IR["Canvas + Metal + SwiftUI shader passes"]
    IA["AVAudioEngine"]
    IH["Core Haptics"]
  end
  subgraph Web["Web (TypeScript)"]
    WC["@halo-fx/core: parser, migrator,<br/>validator, compiler"]
    WR["WebGPU → WebGL 2 → Canvas 2D"]
    WA["Web Audio"]
    WH["Vibration API (where available)"]
  end
  Shared --> IC
  Shared --> WC
  IC --> IR & IA & IH
  WC --> WR & WA & WH
```

| Layer | Shared? | Equality target |
|---|---|---|
| Recipe structure and validation rules | Shared spec, two implementations | Same accept/reject decision and the same rule ids |
| Compilation to an execution plan | Shared semantics, two implementations | Same plan (exact integers, floats within 1e-9 relative) |
| Variation and noise | Shared spec, two implementations | Bit-exact on the vectors |
| Rendering | Native | Behavioral: same layers, blend modes and shapes; pixels may differ |
| Audio synthesis | Native, the same algorithms | Same cue schedule; waveform within tolerance (it is synthesised from the same formulas, but float paths differ) |
| Haptics | Native, very different capabilities | Same event schedule; fidelity per the capability matrix |

## Platform capability differences

The authoritative per-capability status is in the registry. The summary is in
[PLATFORM_CAPABILITY_MATRIX](../platforms/PLATFORM_CAPABILITY_MATRIX.md). The main differences:

- **Haptics.** iOS Core Haptics has intensity, sharpness, continuous curves and host-time start. The web has only
  `navigator.vibrate` (on/off durations) on some Android browsers; iOS Safari has no vibration. Recipes therefore
  declare haptics only as `optional`/`preferred`, never required.
- **Audio.** Both synthesise from the cue list. The web must resume `AudioContext` after a user gesture (autoplay
  policy), so the first effect of a page may be silent unless a gesture started it.
- **GPU.** Metal is everywhere on supported iOS. WebGPU is missing on some browsers, so WebGL 2 is the fallback and
  Canvas 2D the floor. Shader passes need a GPU backend; on Canvas 2D they use their `substitute`.
- **Text formation** rasterises the message with CoreText on iOS and Canvas text on the web. Glyph shapes may differ
  slightly, so the particle targets differ. This is accepted, and text particles are excluded from plan-hash equality.

## Design decisions

- **The plan is the equality point** ([ADR-0002](../decisions/ADR-0002-ios-first-native-backends.md)).
- **Platform-specific behavior must be declared** in the registry with a status and a note, never discovered at run time
  by users.
- **Fallback over approximation** for identity-bearing capabilities (passes marked `identity: true`): play the declared
  substitute or the fallback effect rather than a guess.

## Interfaces and dependencies

Both cores read the same `spec/` files. iOS bundles them as package resources; Web imports them as JSON modules. A CI
job runs both cores on the conformance vectors ([CROSS_PLATFORM_VALIDATION](../quality/CROSS_PLATFORM_VALIDATION.md)).

## Status

RNG, noise and variation conformance: **implemented in Halo** (shared vector file, Swift and Vitest tests). Plan
conformance: **planned (M3)**. Web recipe compiler: **planned (M3)**.

## Extension points

A third platform (Android: Kotlin + Vulkan/AGSL + VibrationEffect) adds a third core against the same vectors. If that
happens, revisit a shared core compiled from one source ([ADR-0002](../decisions/ADR-0002-ios-first-native-backends.md), alternatives).
