# Device harness (M6 Metal timing)

SwiftPM test bundles are tool-hosted, and Xcode cannot run them on a physical iPhone. This tiny app hosts
`HaloFXProfiler.metalTiming` (`packages/ios/Sources/HaloFXUI/HaloFXProfiler.swift`) instead: at launch it measures the
Metal soft-fill path against Canvas on the 20 heaviest soft-fill effects, prints one `HALO_METAL_TIMING {json}` line,
and saves the same JSON as `Documents/metal_timing.json`.

## Run on an iPhone

Needs Xcode, a connected and unlocked iPhone with Developer Mode on, and an Apple development team. Automatic signing
registers the app id `dev.halofx.deviceharness` in that team the first time (change `PRODUCT_BUNDLE_IDENTIFIER` in
`project.yml` if you prefer another).

```bash
cd tools/device-harness && xcodegen generate
```

```bash
xcodebuild build -project HaloFXDeviceHarness.xcodeproj -scheme HaloFXDeviceHarness -destination 'platform=iOS,id=<device UDID>' -derivedDataPath build -allowProvisioningUpdates DEVELOPMENT_TEAM=<team id>
```

```bash
xcrun devicectl device install app --device <device UDID> build/Build/Products/Debug-iphoneos/HaloFXDeviceHarness.app
```

```bash
xcrun devicectl device process launch --console --device <device UDID> dev.halofx.deviceharness | tee metal_run.log
```

Keep the screen on until the app says "Done" (a few minutes). Then add the JSON after `HALO_METAL_TIMING ` to `runs` in
`docs/performance/evidence/metal_timing.json`, with `date` and `chip`, and run:

```bash
node tools/spec-check/bin/metal-gate.mjs
```

Record the run in `docs/performance/PERFORMANCE_BUDGETS.md`. The runs are a record for tuning: since
[ADR-0028](../../docs/decisions/ADR-0028-metal-soft-fill-on-by-default.md), Metal is the default and a show over the GPU
budget falls back to Canvas at run time.

## Fallback probe (ADR-0028)

After the timing, the app plays a few heavy effects on-screen through the real Metal surface under the default policy and
prints one `HALO_METAL_FALLBACK {json}` line per show (kept Metal, or the reason and show time it fell back to Canvas).
To run only that, pass `-probe-only`:

```bash
xcrun devicectl device process launch --console --device <device UDID> dev.halofx.deviceharness -- -probe-only
```

Record the lines in `docs/performance/evidence/metal_fallback.json`.

The reference device for the 60 FPS budget is an iPhone 13 (GPU family 8); run it there too
([ADR-0016](../../docs/decisions/ADR-0016-platform-minimums-and-performance-targets.md)).

## Release sweep

`-release-sweep` plays each of the 30 release effects once through `EffectPlayer` under the default configuration, each
with a fresh governor, and prints `HALO_SWEEP {json}` per effect (renderer, frames, duration, peak p95, rung), then
`HALO_SWEEP_DONE`. iPhone 16, 2026-12-10: all at L0, highest p95 5.95 ms
([evidence](../../docs/performance/evidence/release_sweep.json)).

## Quality governor run

`-governor` plays `tornado_chaos` (or `-governor-effect <id>`) four times through `EffectPlayer` on Metal
(`-governor-canvas`: Canvas; no budget fallback) with its own
`HaloFXQualityGovernor` (ADR-0020) and prints `HALO_GOVERNOR {json}` after each show (rung, frame rate, render scale,
density, steps, thermal), then `HALO_GOVERNOR_DONE`. Each line also has `frames` and `peakP95` (the highest rolling p95 of frame work, ms). iPhone 16, 2026-12-10:
`tornado_chaos` L0 throughout (peak 4.2 ms); `-governor-effect waterfall` stepped to L1 in its first show (peak 16.4 ms).
