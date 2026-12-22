# ADR-0002: iOS first; a shared specification with native rendering backends

- **Status:** Accepted; decision 2 (rendering code is not shared) and the separate web compiler superseded by
  [ADR-0040](ADR-0040-web-shares-the-swift-core-and-drawing-rules.md)
- **Date:** 2026-12-09

## Context

iOS has the complete engine: recipes, modules, passes, Metal, Core Haptics. The web has a Canvas 2D port of the
closed-form core ([audit §5](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#5-web-implementation-v)). Metal and WebGPU differ
in shading languages, resource models and capabilities. A shared low-level renderer, such as a C++ core through
WASM, would add a toolchain and a binary boundary to both platforms.

## Decision

1. **iOS is the reference implementation.** Features land on iOS first.
2. **Platforms share the specification, not the rendering code.** What is shared: the Recipe schema, the Capability
   Registry, the composition semantics (draw order and module order), SplitMix64, the noise, stream derivation and the
   variation rules, all proven by conformance vectors.
3. **Each platform has native backends.** iOS: SwiftUI Canvas, Metal and SwiftUI shader passes. Web: WebGPU first,
   WebGL 2 as the fallback, and the current Canvas 2D as the floor.
4. **The goal is behavioral equivalence.** The same recipe and seed give the same execution plan, so particles,
   timings, sounds and haptics are the same, within float tolerance. Pixels may differ (antialiasing, blending precision).

## Consequences

- The execution plan (compiler output) is the cross-platform equality point, not the frame buffer
  (`CROSS_PLATFORM_VALIDATION`).
- Each platform implements the compiler. It is small: the interpreter is about 770 lines of Swift today. The spec and
  the vectors keep the implementations honest.
- A platform may report a capability as `planned`, and recipes that need it fall back there ([ADR-0004](ADR-0004-recipe-v4-with-legacy-migrator.md)).

## Alternatives considered

- **Shared C++/Rust core compiled to WASM and linked into iOS.** One implementation, but a heavy toolchain, a difficult
  Swift concurrency boundary, and no benefit to the GPU backends, which are native anyway. Revisit if a third platform
  (Android) arrives.
- **Web renders by playing back iOS-generated video.** Not interactive, not offline, and the bandwidth is too high.
