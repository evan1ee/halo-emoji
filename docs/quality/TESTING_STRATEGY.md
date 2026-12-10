# Testing Strategy

## Purpose

What is tested, where, and which tests gate each change.

## Test pyramid

| Layer | What | Where | Status |
|---|---|---|---|
| Specification | Schema compiles (Ajv strict), registry valid, example recipes valid, semantic rules | `tools/spec-check` (`npm run check`, 13 unit tests) | implemented |
| Documentation | Required docs exist, relative links resolve, Mermaid diagrams parse | `tools/spec-check` (`check`, `mermaid`) | implemented |
| Conformance | SplitMix, noise, stream derivation, variation vectors; plan hashes per recipe and seed | `spec/conformance`, run by Swift and TS | vectors moved (`spec/conformance/experience_core_v1.json`, Swift check in `packages/ios/Tests/HaloFXTests/EffectVariationTests.swift`); plan hashes specified |
| Unit | Core, modules, motion, migrator, compiler | `packages/ios/Tests`, `packages/web/*/test` | existing in Halo (about 110 Swift, 34 Vitest); moves in M1/M3 |
| Golden plans | Plan hash for every preset × seed set, before/after each change | both platforms | specified (M1 gate) |
| Render evidence | Offscreen renders compared with references (SSIM threshold) | iOS (existing `EffectRenderEvidenceTests`), web (Playwright, M3) | partial |
| Platform independence | `HaloFXCore` builds and tests on Linux; no forbidden imports; `@halo-fx/core` compiles without DOM types ([ADR-0015](../decisions/ADR-0015-platform-independent-core.md)) | CI `core` job | specified (M1) |
| Device | Frame time (60 FPS on iPhone 13 at `mobile`; 120 opt-in; 30 fallback), audio/haptic sync, Metal timing | device lab | pending (audit D7, M2 gate) |
| AI authoring | Every published AI recipe: both validators, rendered gates Q1/Q2/Q4, budget Q8, human approval; the `sky_lanterns` benchmark | Halo FX MCP server (`publish_recipe`), [SKY_LANTERNS_BENCHMARK](../ai/SKY_LANTERNS_BENCHMARK.md) | specified ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) |

## Determinism tests

Every compiler test fixes `(recipe, seed, intensity, stage size, tier)` and asserts the plan hash. A change that alters
a hash must say so in the PR and update the goldens deliberately ([AGENTS.md](../../AGENTS.md) rule 3).

## CI

```mermaid
flowchart LR
  PR["Pull request"] --> Spec["spec job<br/>npm ci · check · test · mermaid"]
  PR --> Core["core job (M1)<br/>HaloFXCore on Linux + import check"]
  PR --> IOS["ios job (M1)<br/>swift test on macOS"]
  PR --> Web["web job (M3)<br/>vitest · playwright"]
  Spec & Core & IOS & Web --> Conf["conformance job (M3)<br/>Swift plans = TS plans"]
```

Only the `spec` job exists in M0 (`.github/workflows/spec.yml`).

## Status

M0 checks **implemented**; the rest arrive with the code in M1–M4.
