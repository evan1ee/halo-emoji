# Effect Quality Audit (Historical R1 Baseline)

*Status: implemented baseline (`tools/spec-check/src/effect-audit.mjs`, `docs/audit/effects/scores.json`, `docs/audit/effects/EFFECT_SCORES.md`).*

The audit formulas, weights, similarity thresholds, and candidate rankings live in `tools/spec-check/src/effect-audit.mjs` and are verified against `docs/audit/effects/evidence/` by `npm run check`.

## Audit Limitations (Judgment)
- Still-frame metrics cannot replace motion, timing, and blind recognizability evaluation (`HALO_EMOJI_ACCEPTANCE.md`).
- Offscreen raster timings are directional; physical reference-device profiling (iPhone 13) remains authoritative (`ADR-0016`, `ADR-0028`).
- Release catalogue selection is governed by `ADR-0027` and `ADR-0030` (never lower quality bars to fill a count; archive instead of deleting).
