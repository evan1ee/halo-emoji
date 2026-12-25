# ADR-0053: Characters that touch

- **Status:** Accepted
- **Date:** 2026-12-25
- **Extends:** [ADR-0046](ADR-0046-emoji-bend-and-follow-through.md), [ADR-0047](ADR-0047-places-on-an-emoji.md)

## Context

Two characters that met slid over each other: in `warm_hug` the one who hugs hid half the face of the one who is hugged. An action such as
`interaction.action.attack` placed its event half way between two middles, which is inside a face. Shipped shows place characters by keys, not
actions, so a fix in the actions alone would have reached none of them.

## Decision

1. **`contact` on a character** (`emoji.contact`, registry 35), 0 to 1. Two that both have it press on each other where their outlines meet,
   whether keys, actions or expressions took them there. One without it is passed through as before.
2. **The number is how soft it is.** At 0 it keeps its shape and is held off. Towards 1 it is flattened along the line between the two, to about
   four fifths at most, and stays sunk in by up to 12 %, since soft things meet in a patch. What still overlaps is pushed apart, the smaller of
   the two further.
3. **The outline is an ellipse** through the measured edges of the artwork (`spec/emoji/landmarks.json`), turned and scaled as the emoji is.
4. **An action between two such characters fires where their outlines meet**, at the same time as before.
5. **It is worked out once**, 60 times a second, when the show is planned, as `jiggle` is. `jiggle` then follows the push.

## Alternatives

- **An option on each action.** No shipped show uses actions, and a hug by keys has the same fault.
- **Always on.** Many shows overlap characters on purpose: a crown on a head, a kiss on a cheek.
- **Denting the outline.** Truer, but it needs a shape per emoji and a new warp in three renderers.

## Consequences

- `warm_hug` and `fire_and_ice_fight` use it. Their emoji edges measure 13 % and 6 % softer (advisory).
- An ellipse is wrong for a thin or hollow emoji: 🤗 is as wide as its hands, so faces beside it stop a little early at eye height.
- A character on a chain can be pushed off its hook; do not give both to one character.
- The owner accepted the look from rendered frames on 2026-12-25. Not run on a phone.
