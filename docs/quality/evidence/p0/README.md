# P0 remediation evidence

Before and after the nine P0 fixes of the [expressive capability audit](../../../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#p0-remediation).
Both sides come from `HaloFXRender` on a Mac, seed 42; "before" is the renderer built from commit `7c79067` plus the audit.

| File | What it shows |
|---|---|
| [library-before-after.jpg](library-before-after.jpg) | All 34 library recipes, before (left) and after (right), at the sampled moment that changed most |
| [capabilities-before-after.jpg](capabilities-before-after.jpg) | Each fixed capability alone, before (top) and after (bottom) |
| [before/](before) | The audit's recorded measurements, before any fix |

The earlier plan vectors and frame metrics are in git at `7c79067`: `spec/conformance/plan_vectors_halo_emoji_v1.json`,
`docs/quality/evidence/halo_emoji_v1_frame_metrics.json`.
