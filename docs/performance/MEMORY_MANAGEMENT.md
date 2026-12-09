# Memory Management

## Purpose

How Halo FX keeps memory small and predictable inside a chat app.

## Principles

1. **Plans are small values.** An execution plan is an immutable array of particle descriptions (≤ 500 live within
   the budget; a few thousand entries over a show). Frames are computed from it; no per-frame allocation of particles.
2. **No assets.** Recipes carry no images, audio files or models (`assets` is always empty), so there is nothing to
   download or cache per effect.
3. **Synthesised audio is bounded.** Each show's cues are synthesised off the main thread into one PCM buffer
   (44.1 kHz, at most 5 s of stereo, about 1.7 MB as Float32) that lives only as long as the show
   (`EffectAudioEngine.render`). Nothing is cached between shows today.
4. **GPU resources are pooled and lazy.** The GPU context is created on first use; buffers and textures come from
   pools sized by the budget and are trimmed on memory warning or background.
5. **Sessions end.** Every show ends within 5 s; the session releases its renderer state, audio player node and haptic
   player when it finishes or is cancelled.

## Lifecycle hooks

| Event | Action | Status |
|---|---|---|
| Show finished / cancelled | Release session state | implemented (`ExperienceSession`) |
| App background | Pause sessions; trim pools | partial: pools exist; trimming hook specified |
| Memory warning | Trim GPU pools; keep the registry and presets | specified (M1) |
| `HaloFXEngine` released | Release everything | specified (M1) |

## Limits (specified)

| Item | Ceiling |
|---|---|
| Recipe size | 256 KB (V0) |
| Registered recipes per engine | 512 (configurable) |
| Concurrent shows | 3 (the app's queue already limits this; the engine refuses more) |

## Web

The same rules apply. WebGPU/WebGL buffers are pooled per `HaloFX` instance and trimmed when the tab is hidden; each
show's `AudioBuffer` is released when the show ends.

## Status

Partially implemented in Halo (pooling, lazy GPU context, session cleanup). Trimming hooks and ceilings are specified
for M1–M3.
