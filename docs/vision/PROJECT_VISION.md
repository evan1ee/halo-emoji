# Project Vision

## Purpose

Halo FX lets anyone send a moment that is felt, not just seen: a short experience of light, motion, sound and touch.
Each one is natural and slightly different every time it plays, and identical for everyone who receives it.

## The vision in one paragraph

Today Halo users pick an effect from a catalog of 183. With Halo FX, they **describe** one ("a quiet lantern drifting
up, with a single bell when it fades"), see it at once, refine it in words or with controls, save it, and send it. The
same recipe plays natively on iPhone and in the browser, offline, inside the device's budgets. Recipes are data, so AI
can write them safely, people can read and diff them, and the engine can validate every one.

## Goals

1. **An independent engine.** A versioned product with its own releases; Halo is its first consumer.
2. **One specification, native performance.** A shared recipe format and capability model, with Metal on iOS and
   WebGPU/WebGL 2 on the web ([ADR-0002](../decisions/ADR-0002-ios-first-native-backends.md)).
3. **Multimodal by design.** Picture, sound and touch are composed together and scheduled on one clock, and each stays
   optional for the reader.
4. **Organic but reproducible.** Seeded variation at five levels, with hard limits that keep each effect recognisable.
5. **AI-native authoring.** A Capability Registry and validation make AI output safe to play.
6. **Creation for everyone.** The Studio turns description, preview and refinement into one loop.

## Non-goals

- A general game engine or a timeline video editor.
- Arbitrary user code or shaders.
- Server-side rendering or streaming of shows.
- Pixel-identical output across platforms. Behavioral identity is the target.

## Measures of success

| Measure | Target |
|---|---|
| Halo effects served by Halo FX | 100% by end of M1 |
| Recipes that play identically on iOS and web (plan equality) | 100% of presets by end of M3 |
| AI recipes that reach clients valid | 100% (server and client validation) |
| First-response validity from the AI service after repair | ≥ 98% (M4 evaluation set) |
| p95 frame time on reference devices | within [PERFORMANCE_BUDGETS](../performance/PERFORMANCE_BUDGETS.md) |
| Time from prompt to first preview in the Studio | ≤ 6 s p50 (network and model dependent) |

## Status

Foundation (M0). See [ROADMAP](../../ROADMAP.md) and the [foundation report](../PROJECT_FOUNDATION_REPORT.md).
