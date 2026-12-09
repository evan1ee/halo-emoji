# ADR-0016: Platform minimums and performance targets

- **Status:** Accepted. Point 4 refined by [ADR-0020](ADR-0020-adaptive-frame-rate-and-quality.md)
- **Date:** 2026-12-09

## Context

Halo's Apple packages require iOS 26 and macOS 26 (`ios/Packages/HaloApple/Package.swift`). Frame-rate targets and a
reference device for the lowest tier were open ([audit D7](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#9-technical-debt-and-risks)).

## Decision

1. **Minimum platforms:** iOS 26 and macOS 26 for the Swift package. Lower versions are not supported.
2. **Reference device for the lowest tier:** iPhone 13 (A15, Apple GPU family 8). Every effect must meet the primary
   frame rate on it at the `mobile` tier.
3. **Frame rates:**

   | Role | Rate | Frame time | Effect work budget (p95) |
   |---|---|---|---|
   | Primary | 60 FPS | 16.7 ms | ≤ 8 ms |
   | Optional (ProMotion, when the effect and device sustain it) | 120 FPS | 8.3 ms | ≤ 4 ms |
   | Fallback (sustained overrun, thermal pressure, Low Power Mode) | 30 FPS | 33.3 ms | ≤ 16 ms |

4. The frame rate starts at the primary rate and adapts as defined in
   [ADR-0020](ADR-0020-adaptive-frame-rate-and-quality.md); because frames are
   `f(plan, t)`, a lower rate drops frames without changing timing, sound or haptics.

## Consequences

- Today's tier policy (`EffectTier.tier(for:)`) gives GPU family 8 the `high` tier. The M2 device lab measures iPhone 13
  at both `mobile` and `high`; if `high` misses 60 FPS there, the policy moves family 8 to `mobile`.
- The Web target is 60 FPS primary with the same 30 FPS fallback, measured on a mid-range laptop and a recent iPhone in
  Safari (M3/M6).

## Alternatives considered

- **Support older iOS versions.** Rejected: Halo itself requires 26, and the engine uses current SwiftUI and Metal APIs.
- **120 FPS as primary.** Rejected: costly on battery and not available on every supported device.
