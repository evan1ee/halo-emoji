# ADR-0027: The official Halo FX v1.0 catalogue: 30 communication-driven effects

- **Status:** Accepted
- **Date:** 2026-12-09
- **Supersedes:** [ADR-0025](ADR-0025-curated-first-release-catalogue.md) point 1 (the release is *selected* by the
  effect quality audit) and, for four ids only, [ADR-0026](ADR-0026-archive-without-compatibility.md) point 5
  ("ids are never reused"). ADR-0025's acceptance tests and gap rule, and ADR-0026's archive policy, stand.

## Context

The effect quality audit ranked the 183 migrated effects and proposed 30 release candidates. Product direction
(2026-12-09) defines the first release differently: 30 named effects, chosen for what they **communicate**
(celebration, love, gratitude, anger, shock, protection, wealth, achievement), each with a fixed id, emoji, display
name and meaning. Decorative effects without a clear message (butterflies, fireflies, abstract galaxies) are not in it.

Four of the 30 ids already name effects in the migrated catalogue: `mind_blown` and `rocket_launch` (native presets)
and `tidal_wave` and `energy_shield` (recipes).

## Decision

1. **The release catalogue is the official list** in [HALO_FX_V1_EFFECTS](../catalogue/HALO_FX_V1_EFFECTS.md) and
   `spec/catalogue/v1.json`. The audit's selection becomes input (evidence about the old designs), not the release.
2. **The 30 are recipes** ([ADR-0014](ADR-0014-hybrid-native-and-recipe-effects.md): new effects are recipes), with
   their identity (emoji, name, category, meaning) in the catalogue file and their behaviour in a versioned recipe.
3. **Four ids are redefined in place.** `mind_blown`, `rocket_launch`, `tidal_wave` and `energy_shield` take the v1.0
   designs under the ids the product named. Their earlier designs leave the build; their golden plans are re-recorded
   in the same change, reviewed. This is the only exception to "ids are never reused"; any later change of a v1.0
   effect's behaviour gets a new id again.
4. **Every v1.0 effect passes the acceptance tests** before it is called released ([EFFECT_ACCEPTANCE](../quality/EFFECT_ACCEPTANCE.md)).
   Implemented and passing automated gates is not the same as accepted: the blind human video review (gate D) and the
   on-device performance run remain.
5. **Missing engine capabilities are recorded, not faked.** Fluid, mesh and 3D simulation do not exist; the plan says
   which effects would use them and how they are drawn instead.

## Consequences

- Messages sent from Halo with one of the four redefined ids play the new design once Halo adopts Halo FX. Accepted:
  no Halo FX release has shipped, and ADR-0026 already gives archived designs no guarantee.
- The other 26 ids are new, so nothing else changes meaning.
- Release effects are the 30; every other migrated effect is archived under ADR-0026.

## Alternatives considered

- **New ids for the four** (for example `mind_blown_v1`). Rejected by product direction: the ids are part of the
  official list.
- **Keep the audit's selection.** Rejected: it optimised visual quality and diversity, not communication.

## Amendment (2026-12-10): redesign before acceptance keeps the id

The 30 v1.0 effects shipped in Halo FX 0.2.0 without passing the acceptance tests (point 4); none has an acceptance
record. Their rendered evidence shows they fall short of the bar
([EFFECT_QUALITY_PROCESS](../quality/EFFECT_QUALITY_PROCESS.md) §1), and they are being redesigned.

**Decision (product, 2026-12-10):** the redesigns keep the 30 ids. An effect's behaviour is fixed by AGENTS.md rule 11
from the moment it is **accepted**, not from the moment it is in the release library. Until a v1.0 effect has an
acceptance record, a redesign may change its plan under the same id; its golden plans and plan vectors are re-recorded
in the same change, reviewed. Once accepted, any change of behaviour takes a new id as before.

Consequence: Halo messages carrying one of the 30 ids play the redesign after Halo moves its pin. Accepted for the same
reason as point 3: nothing about these effects was ever accepted, so nothing accepted changes meaning.

