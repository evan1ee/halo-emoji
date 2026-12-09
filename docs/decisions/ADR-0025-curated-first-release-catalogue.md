# ADR-0025: Quality first: a curated first-release catalogue, the rest archived

- **Status:** Accepted (direction); the list of effects is pending acceptance tests and human review. Point 3 (archived
  effects stay playable) superseded by [ADR-0026](ADR-0026-archive-without-compatibility.md); point 1 (selection by
  the audit) superseded by [ADR-0027](ADR-0027-official-v1-catalogue.md)
- **Date:** 2026-12-09
- **Supersedes:** [ADR-0014](ADR-0014-hybrid-native-and-recipe-effects.md) point 1 ("first-class, not legacy") and
  its rejected alternative "freeze native presets as legacy". ADR-0014's id space, recipe policy and exact-conversion
  rule stand.

## Context

The engine extracted from Halo plays 183 effects. Halo's diversity audit and the census show uneven quality: 66 of
175 measured effects are one template (an emoji in a glow with a small spray), the most alike pairs are variants of
each other, several Wave B concepts do not survive their format, and 8 effects exceed the 60 FPS budget on an iPhone 16.
A catalogue that large also multiplies the work of every future platform, modernisation and acceptance run.

Product direction: the first release of Halo FX contains about 30 exceptional effects rather than all of them.
Quality takes priority over quantity. 30 exceptional effects are better than 128 mediocre ones.

## Decision

1. **Release catalogue.** The first release offers about 30 effects. They are chosen by the
   [Effect Quality Audit](../audit/EFFECT_QUALITY_AUDIT.md) on visual quality, originality, performance and technical
   potential, with diversity rules (no variants, family and category caps). Nothing is included only to keep a count.
2. **Every release effect passes the acceptance tests** ([EFFECT_ACCEPTANCE](../quality/EFFECT_ACCEPTANCE.md)):
   visual (including a blind human review on video in both themes), performance (on-screen on the iPhone 13 reference)
   and functional. A candidate that fails is redesigned or replaced, never shipped as is.
3. **Archive.** Every other effect is archived, not deleted:
   - It keeps its id and its identical plan ([AGENTS](../../AGENTS.md) rules 3 and 11), so messages already sent still
     replay exactly.
   - It is playable by id but is not offered in pickers, by the AI, or by the Studio as a preset, and it is not part
     of the release catalogue.
   - It gets no new features. It can return only through a redesign that passes the acceptance tests.
   - Target layout: the release presets in `HaloFXLibrary`, the archive in a separate, frozen `HaloFXArchive`
     product that a client links only to replay old content. The split happens with the module split (M1 item 2).
4. **Modernisation** uses the GPU-first architecture where it helps, in two kinds:
   - **Renderer modernisation** (the same plan drawn by the Metal backend) keeps the id: the plan does not change.
   - **Redesign** (a different plan) ships under a **new id**. The original stays in the archive under its old id, so
     old messages replay what was sent.
5. **Gaps are filled by new effects, not a lower bar.** If a category cannot reach its floor with effects that pass,
   the release ships with fewer and new effects are designed to the bar.
6. **Unmeasured effects** (the 8 showcase recipes) enter through the same audit once measured, and may displace the
   lowest-ranked candidates.
7. **The lossless move stands.** M1 still moves all 183 effects with identical plans; this is what makes the archive
   possible and keeps Halo unchanged until it adopts the release catalogue.

## Consequences

- Halo's picker shrinks from 183 to about 30 effects when Halo adopts the release catalogue. That is a visible change
  and a Halo product decision; it happens after M1, never inside it.
- Acceptance, modernisation and the web port (M3) apply to about 30 effects, not 183. The web needs exact parity only
  for release effects; archived effects on the web may play their recipe or not at all, with the declared fallback.
- The audit's scores and selection are reproducible from committed evidence and are checked by `npm run check`.
- The visual scores are one reviewer's observation from still frames. Gate D (human, video) is authoritative.
- New ids for redesigned effects mean Halo's `EffectCatalog` (in Halo) gains entries.

## Alternatives considered

- **Ship all 183 (ADR-0014 as written).** Rejected: carries weak and duplicate effects into every platform and every
  acceptance run, and dilutes the product.
- **Delete the archive.** Rejected: messages already sent would stop playing (wire compatibility), and the code is the
  starting point for redesigns.
- **Replace an effect in place when redesigned.** Rejected: old messages would silently change, and it breaks the
  identical-plan guarantee that the golden tests rely on.
- **Pick by score only, without caps.** Rejected: the top scores cluster in a few families (field rise, scene, traced
  figure); the caps keep the release diverse.
