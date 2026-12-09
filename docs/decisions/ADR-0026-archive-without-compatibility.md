# ADR-0026: Archived effects carry no playback or compatibility guarantee

- **Status:** Accepted; point 5 has one recorded exception, four redefined ids ([ADR-0027](ADR-0027-official-v1-catalogue.md))
- **Date:** 2026-12-09
- **Supersedes:** [ADR-0025](ADR-0025-curated-first-release-catalogue.md) point 3 (archived effects stay playable by
  id with identical plans, in a frozen `HaloFXArchive` product) and point 7's reason for the lossless move. ADR-0025's
  curated release, acceptance tests, gap rule and new-id rule stand.

## Context

ADR-0025 kept every archived effect playable with an identical plan, so that messages already sent would replay
exactly. Product direction (2026-12-09): archived effects do not need to remain playable or keep historical
compatibility. Keeping them playable would mean maintaining, porting and testing about 150 effects that are not in
the product.

## Decision

1. **Migrate all 183 effects for evaluation.** M1 still moves every effect, unchanged, with its plan pinned by the
   golden plans, so the audit and the redesigns start from what Halo shipped.
2. **The release contains about 30 exceptional effects.** Low-quality, redundant and outdated effects are excluded
   ([EFFECT_QUALITY_AUDIT](../audit/EFFECT_QUALITY_AUDIT.md), [EFFECT_ACCEPTANCE](../quality/EFFECT_ACCEPTANCE.md)).
3. **Archived effects have no guarantee.** Once the release library is split (R1), an archived effect is not built into
   any product, is not ported, is not tested, and its plan may change or its code may be removed. Its source stays in
   this repository's history (and in an `archive/` folder while it is useful as a redesign reference).
4. **An id that no runtime knows plays nothing and says why** ([AGENTS](../../AGENTS.md) rule 4). For Halo this means a
   message naming an archived effect shows its catalogue fallback sentence; that behaviour is Halo's.
5. **Ids:**
   - A **new id** whenever a redesign changes an effect's visual behaviour or playback experience (picture, motion,
     timing, sound or haptics).
   - The **original id** only for implementation-level changes that do not alter the behaviour, such as drawing the same
     plan on the GPU or a refactor with identical golden plans.
   - Ids are never reused, including archived ones: a new effect never takes an archived effect's id.

## Consequences

- No `HaloFXArchive` product. The R1 split is `HaloFXLibrary` (release) only; archived choreographies leave the build.
- Golden plans cover all 183 effects until the R1 split, then only release effects.
- Halo users lose the archived effects from old messages (they see the fallback sentence) once Halo adopts the release
  library. Accepted as the cost of a smaller, better catalogue.
- AGENTS rule 11 now protects release effects' ids and plans; archived effects are excluded.

## Alternatives considered

- **Keep archived effects playable (ADR-0025 point 3).** Rejected by product direction: maintenance for effects that
  are not in the product.
- **Delete archived effects in M1.** Rejected: the audit, the redesigns and the M1 move gate need them unchanged first.
