# ADR-0052: Expressions act with the whole body

- **Status:** Accepted
- **Date:** 2026-12-25
- **Extends:** [ADR-0046](ADR-0046-emoji-bend-and-follow-through.md), [ADR-0047](ADR-0047-places-on-an-emoji.md)

## Context

The 26 expressions shared 12 movement patterns that only shift, turn and scale, so sad and disappointed differed by numbers, not by body
language. Their cue emoji sat at a fixed corner beside the head. No catalogue show used an expression, a bend or a named place.

## Decision

1. **`acting` on an expression** (`emoji.acting`, registry 34), 0 to 1. Left out or 0, the expression plays exactly as before.
2. **Each expression has its own body**, as data (`ExpressionActing.of`): a pose it holds, a rhythm that moves it (a wave, a breath, a heartbeat,
   sobs, chuckles, a shiver, a twitch) and a jolt it starts with. They are amounts of bend, bulge and squash, added to the recipe's own keys.
3. **The cue comes from the face.** Tears well up in the eyes and run down, laughter squirts tears from the corners of the eyes, sweat slides
   from the brow, anger throbs at the temple, hearts rise from the crown, stars circle it. The crown is the highest point of the character as it
   stands or lies. `overlayEmoji` still chooses the picture.
4. **Everything is a function of the expression's age**, so a frame needs no history.
5. **Three catalogue shows use it**: `emoji_fight`, `laugh_explosion` and `heart_explosion`, with bends, tears placed at the eyes and, in
   `laugh_explosion`, `jiggle`.
6. **`jiggle` follows moves only.** It took growing on the spot for a move and bent characters that stood still. No show used it.

## Alternatives

- **Changing the expressions themselves.** Every recipe that uses one would look different without being edited.
- **A second set of 26 names.** Capability names are permanent, and an amount can be mixed in where a name cannot.

## Consequences

- Three plans change, listed in the changelog. The other 31 catalogue plans and all examples are byte for byte the same.
- The fast shake of anger and fear is still the old pattern under the new body.
- Blows between characters still met at their middles; [ADR-0053](ADR-0053-characters-that-touch.md) gives that an option.
- Emoji edges measure softer (advisory): about 10 % in `laugh_explosion` and `heart_explosion`, 2 % in `emoji_fight`.
- The owner accepted the look from rendered frames on 2026-12-25. **Measured on iPhone 16 (2026-12-29, final optimized build, [evidence](../quality/evidence/device/iphone16_2026-12-29.json)):** `emoji_fight` (`6.38–6.51 ms`), `laugh_explosion` (`4.19–4.42 ms`), and `heart_explosion` (`4.69–4.87 ms`) all ran at `l0`, `60.1 fps`, `0` hitches, deterministic `8/8`. Human visual review on a real phone remains open.
