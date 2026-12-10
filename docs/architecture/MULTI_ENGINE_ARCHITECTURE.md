# Multi-Engine Architecture

## Purpose

"Multi-engine" means two things in Halo FX:

1. **Modality engines.** Visual, audio and haptic engines are separate and coordinated by the orchestrator
   ([ADR-0007](../decisions/ADR-0007-independent-modality-engines-one-clock.md)).
2. **Capability modules inside the visual composition.** These are independent composers (particles, fields, shapes,
   environment, passes) that all write into one execution plan.

Both exist in Halo today ([audit §3](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#3-ios-engine)). This document formalises
them as the extension model.

## Architecture

```mermaid
flowchart TB
  Recipe[Validated recipe] --> Compiler
  subgraph Compiler["Recipe Compiler (deterministic)"]
    direction TB
    Stage["Stage<br/>visual stream · scale · intensity · tier"]
    L["Particle layers (T0)"] --> Stage
    F["Field & Flow (T1)"] --> Stage
    S["Shape & Growth (T1)"] --> Stage
    E["Environment (T1)"] --> Stage
    P["Light & Surface passes"] --> Stage
    W["Washes"] --> Stage
    X["Experience: audio and haptic tracks,<br/>interaction, poster, variation"] --> Stage
  end
  Stage --> Plan[(Execution Plan)]
  Plan --> V["Visual engine"]
  Plan --> A["Audio engine"]
  Plan --> H["Haptic engine"]
  Clock["Experience clock"] --> V & A & H
```

### The capability module contract (implemented)

From `Effects/Modules/EffectCapabilityModule.swift`:

```swift
protocol EffectCapabilityModule {
    associatedtype Block: Sendable, Decodable   // the recipe block
    static var name: String { get }             // recipe-addressable
    static var schemaVersion: Int { get }       // bumps when Block's meaning changes
    static func cost(_ block: Block, on stage: EffectStage) -> EffectCost
    static func compose(_ block: Block, on stage: inout EffectStage)
}
```

Rules that every module follows:

- **Composition order is fixed.** Layers, then fields, shapes, environment, passes, shakes, legacy cues, motifs and
  haptics, then the experience layer. A new module is appended to the end of the visual modules, so existing recipes keep
  their random draws.
- **Budget before composition.** `cost` is an upper bound. The stage refuses a block over the tier budget.
- **Only the stage's streams.** A module never uses its own RNG or the clock. Per-block sub-streams come from
  `derive(seed, salt)`.
- **The output is plan data.** Particles (possibly with `track` motion), passes, curves or cues. No per-frame callbacks,
  except for tier 2 live modules ([ADR-0012](../decisions/ADR-0012-simulation-tiers.md)).

### Modality engine contract (specified; mirrors the existing engines)

| Operation | Visual | Audio | Haptic |
|---|---|---|---|
| `prepare(plan, resolved)` | build GPU resources and the frame plan | render the cue buffer offline | build the pattern |
| `start(atHost:)` | begin drawing on the next frame ≥ t0 | schedule the player at host time | start the pattern at host time |
| `pause/resume(atHost:)` | stop or resume the clock | pause or resume the node | pause or resume the player |
| `respond(response)` | draw the response plan | play the live voice | play a transient |
| `stop()` / release | release resources | stop and detach | stop the engine |
| failure signal | — | `onStopped` (interruption) | `onStopped` (server reset) |

## Design decisions

- Modules compose at **compile time**, never per frame. Frames stay pure and scrubbable.
- Engines share only the plan and the clock. Cross-modal coupling (for example "the boom lands on the flash") is
  authored as shared beats and a shared energy latent.
- One shared GPU context per process (`EffectGPU`) across all visual work.

## Interfaces and dependencies

Modules depend on the stage API (`HaloFXCore`). Engines depend on the plan type (`HaloFXCore`) and their platform
framework. The orchestrator depends on engine protocols, not on concrete engines. Implemented (2026-12-10,
`HaloFXRuntime/ExperienceOutputs.swift`): `ExperienceSession` and `EffectCuePlayer` drive sound and touch through
`ExperienceSoundOutput` and `ExperienceTouchOutput`; `ExperienceOutputs.Engines.system` makes `EffectAudioEngine` and
`EffectHapticsEngine` on iOS and none elsewhere, and tests inject fakes (`ExperienceEngineTests.sessionOutputs`).

## Status

Module contract, four module families, three engines and the session: **implemented (iOS)**. Engine protocols: **refactor at M1**.
On the web: closed-form layers and the three engines exist; modules are **planned (M3)**.

## Extension points

New T1 modules (grid fluid, 2D rigid bodies); T2 live modules with a GPU stage; new modality engines (for example a
spatial-audio engine or a connected-lights engine) registered with the orchestrator.
