# iOS Halo Emoji App & Device Harness

Minimal XcodeGen iOS host app (`HaloFXDeviceHarness.xcodeproj`) that:
- Launches an interactive **Halo Emoji Playground** by default, bundling all Schema 5 recipes from `recipes/library/` and `recipes/examples/` and playing them live via `HaloFXEngine` + `HaloFXSurfaceView`.
- Runs `HaloFXProfiler` benchmarks on a physical iPhone when launched with benchmark flags (`-metal-timing`, `-probe-only`, `-release-sweep`, `-governor`, `-governor-effect <id>`, `-governor-canvas`).

```bash
cd tools/device-harness
xcodegen generate
open HaloFXDeviceHarness.xcodeproj
```

Or build from CLI:

```bash
xcodebuild -project HaloFXDeviceHarness.xcodeproj -scheme HaloFXDeviceHarness -destination 'generic/platform=iOS Simulator' build
```
