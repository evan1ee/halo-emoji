# ADR-0041: The cinematic look: a bloom chain, blurred glyph auras and a dusk on light pages

- **Status:** Accepted
- **Date:** 2026-12-23

## Context

A review of rendered frames of the 34 catalogue recipes found faults no single recipe could fix: bloom of one width, an
emoji aura that showed copies of the glyph's outline, smoke that read as flat discs, sparks as dots, and light effects
that vanished on a light page.

## Decision

1. Bloom is a chain of five levels, so a light has a tight core and a wide falloff.
2. An emoji's aura samples small, blurred copies of its glyph (`HaloFXDraw/GlyphMips.swift`). Canvas keeps its own blur;
   a test holds the two to the same lit area.
3. A spark is the path it flew while a shutter was open, drawn to a point behind a hot head. Smoke is lit by the lights of
   the scene, and pale smoke scatters light instead of darkening.
4. A recipe's backdrop also dims a light page, less than a dark one. Where the backdrop is weak the page counts as bright
   and light effects keep their light-page treatment.
5. Rays and cones of light are drawn as triangles, not as their bounding boxes.

The Swift rules are shared; the Metal and WGSL shaders are changed together.

## Consequences

- The recipe format and the capabilities are unchanged; every recipe that uses these shapes looks different.
- The GPU does more work. At 1170 × 2532 on an Apple M2 the slowest recipe, `fire_and_ice_fight`, takes 7.1 ms at p95
  (4.1 ms before). All 34 are under the 8 ms budget for 60 FPS; the busiest are over the 4 ms target for 120 FPS.
  **Not measured on an iPhone**: until it is, the runtime quality governor is what protects slower devices.
- Romance recipes have no backdrop: dimming a light page made them muddy.
- Flashes stay at or under 0.2 of full strength. Impact comes from fire, light and movement.

## Alternatives considered

- **Raise bloom strength in the recipes.** Washes out the emoji and leaves the falloff wrong.
- **Leave light pages white.** Fireworks and light beams cannot be seen on white.
- **Lower the resolution of heavy effects.** Not needed for 60 FPS on the machine measured.
