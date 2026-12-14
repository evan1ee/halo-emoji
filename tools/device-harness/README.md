# iOS Physical Device Harness

SwiftPM test bundles cannot launch on a physical iPhone; this minimal XcodeGen host app runs `HaloFXProfiler` on device and writes JSON evidence to `docs/performance/evidence/`.

```bash
cd tools/device-harness
xcodegen generate
xcodebuild -project HaloFXHarness.xcodeproj -scheme HaloFXHarness -destination 'id=<UDID>' build
xcrun devicectl device process launch --device <UDID> <bundle-id> -release-sweep
```

Flags: `-probe-only`, `-release-sweep`, `-governor`, `-governor-effect <id>`, `-governor-canvas`.
