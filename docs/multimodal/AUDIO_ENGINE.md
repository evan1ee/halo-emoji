# Audio Engine

## Purpose

The audio engine plays the plan's cues as sound that is synthesised, spatialised by pan, placed in a room, and started
on the shared clock.

## Architecture [implemented: `EffectSynth.swift` (synthesis, portable, tested on Linux), `EffectAudioEngine.swift` (iOS playback), `effectAudio.ts`]

```mermaid
flowchart LR
  Cues["plan.cues (sorted)<br/>kind · time · intensity · pan · pitch · variation · shape"] --> Synth["Offline synthesis<br/>52 voices, seeded per cue"]
  Synth --> Mix["Stereo mix, 44.1 kHz<br/>pan, envelope, loop crossfade"]
  Mix --> Room["Room echo by acoustic space<br/>intimate · studio · outdoor · cathedral"]
  Room --> Buf["One PCM buffer"]
  Buf --> Player["iOS: AVAudioPlayerNode<br/>Web: AudioBufferSourceNode"]
  Clock["start(atHost t0)"] --> Player
  Live["Interaction voices"] --> LiveNode["Second node, attached on first use"]
```

- **No bundled audio.** Every voice is a formula (noise bursts, filtered thumps, FM bells, plucks). The audio has no
  assets to license, download or validate, and it is the same on both platforms.
- **Rendered before the start.** The whole show is synthesised off the main thread during `preparing`, so playback
  is one buffer and cannot glitch from synthesis load.
- **Per-cue variation.** Each cue carries a `variation` number from its stream, which seeds its noise, so two booms are
  never identical but are reproducible.

## Platform policy

| | iOS | Web |
|---|---|---|
| Session | `.ambient` + `.mixWithOthers`: follows the Ring/Silent switch and never interrupts the reader's music | A shared `AudioContext`, resumed on a user gesture |
| When it stays silent | Other audio playing, category not ambient or soloAmbient, interruption mid-show (it stops quietly and the show continues) | Context suspended by autoplay policy |
| Gain | Resolved gain (reader volume × restrictions × recipe `audio.gain`) on the mixer | The same on a GainNode |

## Design decisions

- Synthesis over samples (above). The trade-off: realism is bounded by the synth voices. New voices are new capabilities
  (`audio.sound.*`).
- **Acoustic space** is set per recipe (`stage.space`). Intimate shows feel close; cosmic shows feel vast.
- Loudness: epic is *bigger, not louder*. The limiter is near full scale (`intensity.loudness` epic = normal = 1, subtle 0.7).

## Interfaces and dependencies

Input: `plan.cues`, `plan.acousticSpace`, `plan.duration`, the resolved gain. Commands: `prepare`, `play(atHost:)`,
`pause`, `resume`, `playLive(cue)`, `stop`. Signal: `onStopped`.

## Status

**Implemented** on iOS and Web (52 voices on both). Schema 3 envelopes and loops: iOS only. Rendering cost on device:
**not measured** (risk for long, dense shows; the bound is 5 s × 44.1 kHz × 2 channels = 441,000 samples).

## Extension points

Spatial audio from 3D positions; asset-based voices once a signed asset pipeline exists; streaming synthesis
(AudioWorklet / AVAudioSourceNode) for windowed plans longer than 5 s.
