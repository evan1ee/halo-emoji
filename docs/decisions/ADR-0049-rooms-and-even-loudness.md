# ADR-0049: Real rooms, and shows about equally loud

- **Status:** Proposed
- **Date:** 2026-12-24
- **Amends:** [ADR-0037](ADR-0037-scenes-that-cut-collide-flow-and-change.md) (sounds that change while they last)

## Context

A room was two to four echoes a side, `cathedral` included. The sound was cut 0.45 s after the show. Nothing compared one show's loudness with
another's: measured with ITU-R BS.1770, the 34 catalogue recipes went from -29.8 to -14.4 LUFS, 15.4 dB apart.

## Decision

1. **A dense tail per room**, from a feedback delay network of eight lines (`EffectSynth+Room.swift`), after two or three early reflections. High
   tones die first and low tones are thinned before they enter. `outdoor` has no walls: far, separate answers over a faint wash. Written from the
   published principle; no code or recorded room was used.
2. **The sound rings out** after the picture, fading to nothing: 0.45 s in `intimate`, 0.6 in `studio`, 0.9 `outdoor`, 1.8 in `cathedral`. Cancelling a show
   still silences it at once.
3. **Even loudness.** The finished mix is measured, and taken three quarters of the way to -18 LUFS, by at most 12 dB (`EffectSynth+Loudness.swift`). A
   quarter of the difference stays, so a bomb is still louder than a rose. A limiter that sees 4 ms ahead holds the peaks.
4. **Live sounds** take the gain of the show they belong to. An app's own cues (`EffectCuePlayer`) are not evened: they stay as loud as the app asks.
5. No recipe field and no random numbers. The reader's volume and the silent switch come after all of this, unchanged.

## Alternatives

- **All shows at exactly one level.** A wilting rose as loud as a rocket reads as a mistake.
- **Levelling by peak.** A click and a choir with the same peak are far from equally loud.
- **Recorded rooms.** Bundled audio, and recipes and the engine carry none (AGENTS.md, principle 2).

## Consequences

- Catalogue recipes now lie between -22.4 and -18.0 LUFS, 4.4 dB apart. Every show sounds different; no plan changes.
- `HaloFXRender sound <recipe.json> --out <dir>` writes `sound.wav` and its loudness, so sound can be heard and checked without a phone.
- Tests check decay, density and width of the tails, and the loudness of all shows. **Digital output measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json)):** all 34 catalogue recipes left `AVAudioEngine` with **0 gaps**, worst `|lagMs| = 0.042 ms`, and waveform correlation **0.959–1.000**. Tests cannot say whether it sounds good: **nobody has listened to the catalogue yet** (an accelerometer-only speaker check at `volume: 0.20` stayed below baseline noise).
