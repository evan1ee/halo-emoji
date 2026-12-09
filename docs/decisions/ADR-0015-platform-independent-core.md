# ADR-0015: Halo FX Core is platform-independent

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Today the plan type holds `SwiftUI.Color` and `EffectScript.swift` imports SwiftUI (audit D1), so the compiler cannot
build without Apple UI frameworks. The validator, migrator and compiler must also run in CI, in tools, and in the same
form on the web and in the AI service.

## Decision

The core (`HaloFXCore` in Swift, `@halo-fx/core` in TypeScript) is **platform-independent**:

1. **Swift:** imports only `Foundation` APIs available in swift-corelibs-foundation. No SwiftUI, UIKit, AppKit, Metal,
   MetalKit, QuartzCore, CoreGraphics-only types, CoreText, AVFoundation or CoreHaptics. It builds and its tests pass on
   Linux in CI.
2. **TypeScript:** no DOM, Web Audio, WebGPU, `navigator` or Node-only APIs; it runs unchanged in browsers, Node and
   workers.
3. **Contents:** recipe model and codecs, migrator, validator, compiler, execution plan (colours as RGBA values),
   closed-form motion, SplitMix and noise, variation, budget and tier policy (from plain device facts), capability
   export.
4. **Inputs are values.** Platform facts reach the core as values or injected protocols: device facts for the tier,
   a `GlyphOutlineProvider` for text formation (CoreText on Apple platforms, Canvas on the web), never by importing
   the platform.
5. **No clocks, no I/O.** The core does not read the time, files or network; the runtime supplies `t` and data.
6. **Enforced in CI** (from M1): a Linux `swift build`/`swift test` job for `HaloFXCore`, and an import check that
   fails on any forbidden framework; for `@halo-fx/core`, a TypeScript `lib` without DOM and a lint rule on globals.

## Consequences

- D1 (RGBA colours) and the text-formation split are required M1 work.
- The same compiler logic can run server-side (AI service optimisation, golden plans) and in tools.
- Renderers, audio and haptics stay platform-specific in their own modules ([ADR-0002](ADR-0002-ios-first-native-backends.md)).

## Alternatives considered

- **Core with conditional imports (`#if canImport(SwiftUI)`).** Rejected: makes the portable surface unclear and lets
  platform types leak back into the plan.
