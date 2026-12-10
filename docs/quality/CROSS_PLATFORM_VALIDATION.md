# Cross-Platform Validation

## Purpose

How we prove that iOS and Web play the same effect for the same inputs.

## Levels

| Level | Claim | Evidence | Status |
|---|---|---|---|
| 0 Vocabulary | Both platforms know the same capability ids | Registry `platforms` + runtime manifests | registry implemented; manifests M1/M3 |
| 1 Randomness | Same seeds → same draws | Conformance vectors for SplitMix64, noise, `derive(seed, salt)`, variation (`experience_core_v1.json`) | implemented in Halo (Swift and TS pass the same vectors) |
| 2 Plan | Same recipe, seed, intensity, stage size and tier → equal execution plans | Plan comparison below | specified (M3) |
| 3 Pixels | Frames look the same | Perceptual comparison of offscreen renders at fixed `t` (SSIM ≥ 0.95) | specified (M3/M6) |
| 4 Timing | Sound and haptics land on the same beats | Event times in the plan (exact) + device measurement | plan part M3; device part M2/M3 |

Level 2 is the contract. Pixels and timing can differ within tolerance because renderers and audio stacks differ.

## Plan comparison

Floating-point `exp`, `sin` and `pow` can differ in the last bits between Swift and JavaScript (audit R1). So:

1. Plans are serialised canonically (JCS: sorted keys, no whitespace) with every float **quantised** to an integer number
   of 1/4096 units, half away from zero. One quantum for every field (finer than the 1/1024 pt and 1/1024 colour first
   specified, amended 2026-12-10) means neither side needs a table of field kinds. `UInt64` values are decimal strings;
   enums are their case name, or `{"case": payload}`; field names are the Swift stored property names.
2. The **hash** is SHA-256 of the quantised form, used for fast equality.
3. When hashes differ, a structural diff with tolerance (|Δ| ≤ 2 quanta) decides; the report names the first
   differing particle and field.

```mermaid
flowchart LR
  R["recipe + seed set"] --> S["Swift compiler"] --> QS["quantise + JCS"] --> H1["hash"]
  R --> T["TS compiler"] --> QT["quantise + JCS"] --> H2["hash"]
  H1 & H2 --> E{"equal?"}
  E -->|yes| OK["pass"]
  E -->|no| D["tolerant diff → pass / fail with first difference"]
```

## Seed set

Each recipe is compiled for seeds `{0, 1, 42, 2^32 − 1}` × intensities `{subtle, normal, epic}` × stages
`{390×844, 1024×768}` × tiers `{mobile, high}`.

## Status

Level 1 **implemented** (Swift: `EffectVariationTests`; TypeScript: `packages/web/core/test`). Level 2 **implemented on
the Swift side (2026-12-10)**: `packages/ios/Tests/HaloFXTestSupport/CanonicalPlan.swift` writes every shipped recipe's
hash for this seed set to `spec/conformance/plan_vectors_v1.json` (83 recipes × 48 configurations), and the release
recipes' whole canonical plans for `seed1-normal-390x844-high` to `plan_samples_v1.json`; `PlanVectorTests` pins them.
The vectors also pass on Linux (glibc, `swift:6.2-noble`, 2026-12-10), where the unquantised golden plans differ in
115 effects: quantisation absorbs the libm's last-bit differences, which is what a second language needs. The
TypeScript compiler that must reproduce them is **planned** (M3). Levels 3–4 **specified**.
