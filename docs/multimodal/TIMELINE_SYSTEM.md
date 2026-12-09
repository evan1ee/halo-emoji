# Timeline System

## Purpose

The timeline gives a show named structure (acts and beats), parameter curves over time, and time remapping. Authors,
the AI and people then write "on the drop" rather than "at 1.37 s".

## Model [implemented: `EffectChoreography.swift`]

| Element | Recipe | Meaning |
|---|---|---|
| Act | `timeline.acts[] {id, start, end}` | A named span, for example `charge`, `release` |
| Beat | `timeline.beats[] {id, t}` | A named instant, for example `pop` |
| TimeRef | `1.2` · `{ "at": "pop", "offset": 0.1 }` · `{ "act": "release", "u": 0.5 }` | Resolves to seconds. A beat ref may also name an act (its start) |
| Curve | `{ "curve": [[t, v, ease?], …] }` | Keyframes; eases: linear, easeIn, easeOut, easeInOut, outBack, hold |
| Curve ref | `{ "ref": "shell", "scale": 1.2 }` | Reuses a curve registered by a named shape or pass |
| Remap | `timeline.remap: [[show, script], …]` | Piecewise-linear show time → script time (slow motion, freeze, reverse) |

Two clocks exist. **Show time** is the experience clock (what audio and haptics follow). **Script time** is
`remap(showTime)`, which is what the picture draws. Without a remap they are equal.

## Rules (validated)

- Every label a recipe references must be defined (S3). Acts and beats share one namespace (S4).
- A remap cannot be combined with audio or haptic tracks (S10), because sound and touch are scheduled in show time and
  would drift off the picture.
- The show length is `min(max end of all content, 5 s)`, or the remap's last show time if remapped.

## Design decisions

- Labels are resolved at compile time. The plan holds seconds and resolved curves only, so frames never look up names.
- An unknown label resolves to 0 at run time, but the validator rejects it first, so this never happens in a valid recipe.

## Interfaces and dependencies

Used by every block that takes a TimeRef or a param (layers' `timing.start` from schema 4, shapes, environment,
passes, audio and haptic events, `quality.poster`).

## Status

**Implemented (iOS)** for schema 2 and 3 blocks; `timing.start` on layers is **new in schema 4** (M2). Web: planned (M3).

## Extension points

Tempo-based time (`{bar, beat}` against a BPM) for music-synced effects; act-level looping for windowed plans.
