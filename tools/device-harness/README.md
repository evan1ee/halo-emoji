# iOS Halo Emoji App & Device Harness

Minimal XcodeGen iOS host app (`HaloFXDeviceHarness.xcodeproj`) that:
- Launches an interactive **Halo Emoji Playground** by default, bundling all Schema 5 recipes from `recipes/library/` and `recipes/examples/` and playing them live via `HaloFXEngine` + `HaloFXSurfaceView`.
- Runs `HaloFXProfiler` benchmarks on a physical iPhone when launched with benchmark flags (`-probe-only`, `-release-sweep`, `-governor`, `-governor-effect <id>`, `-governor-canvas`).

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

## Acceptance and review

`-acceptance <suite>` records the phone itself: accelerometer (how much touch really moves it, 100 Hz), display frame gaps, CPU, memory and heat. Leave the phone still. Raw data goes to `Documents/acceptance`; pull it with `devicectl device copy from --domain-type appDataContainer`. The folder survives a reinstall, so check dates before reading it.
- `sweep` with `-mode both|sound|haptics|none`, `toggle` (one sense off mid-show), `replay` (three plays), `frames` (the same frames in order and shuffled), `swell` (what a swell does to the touches after it), `gpu` (what each part of the most expensive frame costs), `output` (each recipe's sound as it
leaves the engine, against its plan), `speaker` (when a scheduled tone really moves the phone; valid only at a volume where the tones stand
out from the silent control). `-mic-timing` instead of `-acceptance` measures the speaker with the phone's microphone: it waits for Start and
permission, keeps audio in memory only, erases it after each batch and saves timings. `-only <ids>` restricts recipes.

`-acceptance anchors` times layers attached to a character against the same layers at fixed places, and checks their frames in both orders of time. `-rounds 20` runs about six minutes, for memory and heat.

`-acceptance touches` plays every kind, style and curve of touch from the executed probes, and silence, six times each (about six
minutes). `tools/spec-check/bin/record-touch.mjs` turns the recording into the evidence the capability catalog grades touch from.

`-acceptance v070` measures P4–P6 features on a physical phone: the earned 3× resolution governor sequence (ADR-0043), peak-frame Metal GPU cost across 2× full, 2× simplified (`optionalPasses: false`, ADR-0048/0045), and 3× full (ADR-0043), the live Canvas fallback sweep (ADR-0045), focus-pull comparisons (`showcase.lantern_focus_loop` and `lagoon_focus` vs sharp controls, ADR-0050), and a 120 s back-to-back looped-show endurance run (ADR-0051).

`-review`, or the hand button in the playground, opens the person's review, in five parts and any order: ten effects identified by touch alone, the six
interactions without names (`interactions.json`), a card per recipe, the P2 and P3 scenes, and proposed changes side by side. Every answer
is saved at once to `Documents/acceptance/review.json`. `-part touch|interactions|recipes|scenes|proposals` opens one part. Installing over the
app keeps the answers; deleting the app deletes them.
