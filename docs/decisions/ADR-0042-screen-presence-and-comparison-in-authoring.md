# ADR-0042: Authored effects are held to the finish of the catalogue

- **Status:** Accepted
- **Date:** 2026-12-23
- **Amends:** [ADR-0032](ADR-0032-creative-direction-diversity-and-evaluated-ai-drafts.md) (adds a creative dimension and changes the images)

## Context

After the catalogue was redirected ([ADR-0041](ADR-0041-cinematic-look-of-the-shared-renderer.md)), the evaluator could not tell
the new recipes from the old: 12 pairs averaged 4.63 before and 4.67 after, all accepted. The author saw four dark frames and
two light ones, and nothing to compare them with.

## Decision

1. A blocking dimension, `screen_presence` (`tools/spec-check/src/creative-quality.mjs`): seven rendered measures of emoji
   size, lit area, empty stretches, light and peak. Five must pass. On one engine build it accepts 31 of 34 catalogue
   recipes, 13 of their 34 previous versions and 3 of 22 older drafts.
2. `staging: "quiet"` for a wish that is itself small: only the size of the emoji is judged. The generation report records it.
3. `evaluate_recipe` returns strips of twelve moments on a dark and a light page, and the same strip of the nearest catalogue
   recipe that reaches the bar (`HaloFXRender render --strip N`).
4. The skill gains `references/craft.md`: sizes, staging, light and layered materials, with catalogue recipes as examples.

## Consequences

- `emoji_fight` misses the bar: its emoji are too small. `wilting_rose` and `heartbreak` pass as quiet stagings.
- The 22 older drafts keep their reports. Most would not be accepted today; the end-to-end test allows them that one miss.
- Three recipes were authored through the updated skill and accepted: `ai.volcano_gulp`, `ai.top_corner` and
  `ai.moon_dims_the_light`. The author was the same model session that redirected the catalogue, so this shows that the tools and
  the bar work, **not** that a fresh author does as well. No person has reviewed them.
- The measures see size and light, not taste. The strips and a human review remain the judge.

## Alternatives considered

- **Raise the mean needed for acceptance.** The old and new recipes have the same mean, so no value separates them.
- **Ask a model to score the frames.** Not repeatable, and it would grade its own work.
- **Rewrite the older drafts.** They record what the workflow produced; they can be remixed when wanted.
