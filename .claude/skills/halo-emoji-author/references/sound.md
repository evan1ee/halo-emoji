# Sound: score the show

A show with one sound per hit is a picture with noises on it. Score it: someone who hears it with the screen off should know
what happened and how it felt. Everything here is played by the engine today (`packages/ios/Sources/HaloFXAudio`); there are
no recordings, only the synthesised voices.

## Five layers

Write them in this order. A small show needs three; most good ones have all five.

| Layer | Track `role` | What it does | Typical `gain` |
| --- | --- | --- | --- |
| **Hit** | `impact` | The climax, on the frame it happens. One attack voice plus one body voice (`corkPop`, `boom` + `bassDrop`) | 0.8–1, body 0.4–0.6 |
| **Tell** | `buildup` | Makes the hit expected: a fuse, a breath in, a strain, a climbing note | 0.2–0.5, rising |
| **Bed** | `ambient` | Where we are and how it feels: rain, crowd, a held chord | 0.1–0.35 |
| **Detail** | `detail` | What the characters do: teeth chatter, tail thumps, shards land | 0.1–0.3 |
| **Ending** | `detail` or `ambient` | How it settles: a last note home, embers, a slower heartbeat | 0.15–0.35 |

The usual faults, measured on this catalogue before it was scored: a quarter of the running time silent, the ending mostly;
nothing under the hit; everything in the middle.

## Make it move

- **A tell climbs.** On a looped event, curve `gain` and `pitch` up to the hit and end the loop just before it:
  `{"t": 0.7, "sound": "padSwell", "gain": 0.4, "loop": {"until": 1.7}, "envelope": {"attack": 0.4, "release": 0.02}, "curves": {"gain": {"curve": [[0.7, 0.3], [1.7, 1.3]]}, "pitch": {"curve": [[0.7, 0.6], [1.7, 1.2, "easeIn"]]}}}`
- **Leave a hole before the hit.** 0.1–0.2 s with nothing new makes it land harder than more gain does.
- **Far is dull and quiet.** A rocket leaving: `gain` 1 → 0.4 and `cutoff` 12000 → 700.
- **The hit clears the room.** `audio.duck` lowers every other track while an `impact` track sounds: `amount` 0.2–0.35 for tender
  shows, 0.4–0.6 for blasts. Put only real hits on the `impact` track; a sparkle there ducks the bed for nothing.

## Place it

- `at: {"character": "lips"}` keeps the sound on a moving character. Use it for whatever a character does.
- `x` is a fraction of the screen: 0 is the left edge, 0.5 the middle, 1 the right. **It is not −1 to 1**: `-0.4` is hard left and
  `0.4` is a little left, not right. `curves.pan` uses the same 0–1.
- Keep the hit and its low body in the middle; spread the debris.

## Tune it

Voices with a pitch are written for `pitch: 1` at these notes. Pick a key and set the others by ratio; two chords that
clash sound like a mistake.

| Voice | At `pitch` 1 | To play C |
| --- | --- | --- |
| `notePluck` | A4 | 1.189 (C5), 0.595 (C4) |
| `padSwell`, `gong` | A3 (the pad is an A major chord) | 1.189, 0.595 |
| `crystalChoir` | A5, major chord | 1.189, 0.595 |
| `bell` | D5 | 0.891 |
| `chime`, `fanfare`, `arcade`, `harp`, `lullaby`, `laughChime` | C, major or pentatonic | 1 |

From C: D ×1.122, E ×1.26, F ×1.335, G ×1.498, A ×1.682. A pad on F then C sounds like coming home; the same note an octave
lower closes a sad show. `sparklePing` and `clink` choose their own note, so use them as glints, not melody. Give `pitch` a range on
noises, so two sends differ, and one value (`[1.189, 1.189]`) on notes, so they stay in tune.

## Say something with it

- A heartbeat is two beats: the second about 0.16 s later, 0.6 as loud, a little lower. Faster is excitement, slower is peace.
- Teeth chatter: six quiet `lockClick` at pitch 1.8, 0.08 s apart. A whimper: `squeeze` at 1.8. A moo: `honk` at 0.5.
- A small character's notes are an octave above a big one's; when they play together, they belong together.
- Comedy lands on the sound after the silence: the bolt, a gap, one small `clink`.

## Check it

- Render it: `HaloFXRender sound <recipe.json> --out <dir>` writes `sound.wav`. If nobody can listen, say that it has not been heard.
- Every flash and strong shake has a sound within 0.06 s, and so has every tap, thud or impact haptic.
- The last sound starts at least 0.6 s before the show ends. A later one makes the whole show longer.
- The ending is not silent, and no gap is there by accident.
- **It fits.** A catalogue recipe file stays under 32 KB: one event per line, and fewer, better events before more.
- **Its own palette.** Would these sounds fit another show unchanged? A wind bed, a sub drop and a chime everywhere is a habit, and
  `npm run check` refuses a catalogue where 60% of the shows share a sound family.
- Take one layer away. If nobody would miss it, leave it out.
