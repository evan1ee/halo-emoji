# Device harness (M6 Metal timing gate)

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

If a pair now passes (for example `ios-9`), add it to `EffectMetalGate.passed` in
`packages/ios/Sources/HaloFXRuntime/HaloFXConfiguration.swift`; `npm run check` fails until the two agree. Record the run
in `docs/performance/PERFORMANCE_BUDGETS.md`.

The reference device for the 60 FPS budget is an iPhone 13 (GPU family 8); run it there too
([ADR-0016](../../docs/decisions/ADR-0016-platform-minimums-and-performance-targets.md)).
