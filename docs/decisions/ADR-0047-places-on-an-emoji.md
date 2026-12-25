# ADR-0047: Places on an emoji have names

- **Status:** Proposed
- **Date:** 2026-12-24
- **Extends:** [ADR-0046](ADR-0046-emoji-bend-and-follow-through.md)

## Context

A recipe placed tears, steam and blows by hand, as an offset from the middle of a character. The offset did not turn, grow or bend
with the face and was wrong as soon as the face changed. Every shadow used one average foot height.

## Decision

1. **`part` on a character anchor** (`emoji.parts`, registry 29): `eyes`, `eyeLeft`, `eyeRight`, `mouth`, `top`, `feet`, `left`, `right`,
   `middle`. It works wherever a place can be a character: FX, layers, lights, passes, shapes, chains, colliders and masks. An `offset` is
   added after it.
2. **The place moves with the artwork**: turn, scale, mirror, shear, squash and bend, and it glides over while one face dissolves into another.
3. **The numbers are data**, `spec/emoji/landmarks.json`, in hundredths of the character's square. The outlines of 1,876 emoji are measured
   from the font. The eyes and mouths of 180 faces and animals were found from the artwork, corrected by hand and checked by eye.
   `npm run catalog` writes them into the engine as Swift, since the web engine has no files to read.
4. **The fallback is stated.** An emoji without a face in the table has an average face's features, fitted to its outline. One that is not in the
   table at all has the common outline. Skin tones share the plain emoji's numbers.
5. **Shadows use the feet.** A shadow thrown by a light starts at the emoji's own feet, and a contact shadow without a `ground` lies where the
   artwork ends. One with a `ground` is where its recipe was tuned to have it.

## Alternatives

- **Finding features while playing**, with face detection. Not the same on every system, so not the same show.
- **Reading the outline from the font on the phone.** The plan would depend on the font.

## Consequences

- The numbers belong to Apple Color Emoji. With another font they are roughly right at best.
- The contact shadow of 12 catalogue recipes, those without a `ground`, moves up to touch the emoji. No plan changes.
- No shipped recipe named a part until [ADR-0052](ADR-0052-expressions-act-with-the-whole-body.md). `wave` and `melt` do not move the places.
- Blows between characters meet at their middles unless a recipe names `left` or `right`, or gives both `contact`
  ([ADR-0053](ADR-0053-characters-that-touch.md)).
