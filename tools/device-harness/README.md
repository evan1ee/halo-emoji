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

## Halo Emoji sweep

`-halo-emoji-sweep` plays the Schema 5 catalogue (`EffectLibrary.haloEmoji`) through `EffectPlayer`, seed 42 (sound and haptics off by default; add `-audio-haptics` to enable both, `-120fps` to opt in to ProMotion). `-halo-emoji-only <id,id,…>` restricts it to those IDs. The first ID is played once as a warm-up (`HALO_EMOJI_WARMUP`), then every ID prints `HALO_EMOJI_SWEEP {json}`: `frames`, `peakP95` (highest rolling p95 of frame work), `worstFrameMs` (slowest single frame), `hitches` (frames over 16.7 ms), `rung`, `thermal`, `memoryMB`. Frame work is Canvas CPU plus Metal GPU time; SwiftUI layout and compositing are not in it.

Additional Phase 5 stress modes:
- `-concurrent` (optionally with `-audio-haptics`): plays 3 pairs of heavy effects simultaneously (`HALO_CONCURRENT {json}`, `HALO_CONCURRENT_DONE`).
- `-endurance <seconds>` (default `300`, optionally with `-audio-haptics`): loops heavy cinematic effects continuously for `<seconds>` seconds (`HALO_ENDURANCE {json}`, `HALO_ENDURANCE_DONE`).

A cold first play is the warm-up of a fresh process: `-halo-emoji-sweep -halo-emoji-only <id>` and read `HALO_EMOJI_WARMUP`.
