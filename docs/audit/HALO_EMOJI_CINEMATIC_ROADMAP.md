# Halo Emoji — Cinematic FX Architecture Roadmap

> Superseded on 2026-12-19 by [EXPRESSIVE_CAPABILITY_AUDIT.md](EXPRESSIVE_CAPABILITY_AUDIT.md). Kept as a record of registry revision 15.

*Date: 2026-12-17 · Companion to [HALO_EMOJI_CINEMATIC_CAPABILITY_AUDIT.md](./HALO_EMOJI_CINEMATIC_CAPABILITY_AUDIT.md) and [HALO_EMOJI_CINEMATIC_GAP_ANALYSIS.md](./HALO_EMOJI_CINEMATIC_GAP_ANALYSIS.md).*

**Objective:** Establish the minimum sufficient foundational architecture to produce **~30 exceptionally good, film-quality cinematic emoji effects** that run deterministically at 60 FPS (≤8 ms p95, 0 hitches) on iPhone 16, stay under 32 KB on the wire, and remain extensible to WebGPU and future 3D depth.

---

## 1. Implementation Dependency Graph

```mermaid
flowchart TD
  P0["Phase 0: Baseline Hygiene & Conformance Recovery"]
  P1["Phase 1 (P0): Schema 5 ↔ v4 Engine Parity & Parameterized FX"]
  P2["Phase 2 (P0/P1): Unified Metal Offscreen Compositor & HDR Bloom"]
  P3["Phase 3 (P1): 2D Dynamic Lighting, Procedural Shaders & Sub-Emitters"]
  P4["Phase 4 (P1/P2): Physical Actions, Recipe Templates & Camera Rig"]
  P5["Phase 5 (P2): 30-Effect Cinematic Rework, Device Gate & Web Parity"]

  P0 --> P1
  P1 --> P2
  P2 --> P3
  P1 --> P4
  P3 --> P5
  P4 --> P5
```

*Specification-first discipline (`AGENTS.md` Principle 1): Every new capability in Phases 1–4 is added to `spec/capabilities/registry.json` (bumping `registryRevision` and `EffectCapabilities.registryRevision`) and `spec/recipe/v5/recipe.schema.json` (or additive schema minor/major bump) **before** runtime implementation.*

---

## 2. Ordered Implementation Plan

### Phase 0 — Baseline Hygiene & Conformance Recovery (Prerequisite)
**Goal:** Restore a green Swift + JS verification baseline before touching architecture.
- **Tasks:**
  1. Resolve the pre-existing `15a5ab9` golden-plan / plan-vector drift and `V1CatalogueTests` contract decision documented in [HALO_EMOJI_V1_ACCEPTANCE_REPORT.md §10](../quality/HALO_EMOJI_V1_ACCEPTANCE_REPORT.md).
  2. Fix the 2 automated A/V sync defects (`emoji_fight` 79 ms, `firecracker_burst` 279 ms).
  3. Add on-device audio-enabled playback and per-frame worst-frame/hitch telemetry to `tools/device-harness` so Phases 2–5 are measured under real load.
- **Dependencies:** None.
- **Acceptance Criteria:**
  - `npm run check`, `npm test --workspace tools/spec-check`, `npm run test:mcp`, `npm run test:web` (Node ≥ 22), and `swift test` are all **100% green**.

---

### Phase 1 (P0) — Schema 5 ↔ v4 Engine Parity & Parameterized FX
**Goal:** Eliminate the Schema 5 compiler disconnect (`G1`) so every existing deterministic engine capability is immediately usable from Schema 5 recipes.
- **Tasks:**
  1. Extend `EffectRecipeV5+JSON.swift` and `EffectRecipeV5.swift` to parse and compile all schema-valid blocks currently dropped: `timeline` (`acts`, `beats`, `remap`), `stage` (`space`, `backdrop`), `visual.fields` (`FlowFieldModule`), `visual.shapes` (`ShapeGrowthModule`), `visual.environment` (`EnvironmentModule`), `visual.passes` (`LightSurfaceModule`), `variation`, `interaction`, and `visual.layers[].modifiers.depth`.
  2. Unify `RecipeTimeRef` with `EffectTimeRef` so `seconds`, `{at, offset}`, `{act, u}`, and `{on, offset}` work uniformly across `actions`, `fx`, `expressions`, `visual.layers`, `visual.washes`, `visual.passes`, `audio`, and `haptics`.
  3. Honor `fx[].params` and `fx[].layer` in `FXLibrary.swift`, upgrade `fx.energy.lightning` to use `ShapeGrowthModule.branch` (multi-generation branching), replace the comic `.burst` polygon in `fx.impact.explosion` with layered flash + combustion + shockwave primitives, and expose `PyroFXModules` concepts as parameterized `fx.*` presets.
  4. Update `tools/spec-check` semantic rules so any schema-valid field not compiled by iOS is explicitly caught by tests (no silent drops).
- **Dependencies:** Phase 0.
- **Acceptance Criteria:**
  - Unit tests verify that Schema 5 recipes using `fields`, `shapes`, `environment`, `passes`, `timeline`, `stage.backdrop`, `modifiers.depth`, and `fx[].params` produce non-empty compiled `EffectScript` entries and deterministic renders.
  - All 5 benchmark scenarios (Firecracker, Fire Explosion, Lightning Strike, Black Hole, Magical Burst) can invoke `pass.shockwave`, `pass.lens`, `pass.bloom`, `ShapeGrowthModule.branch`, and `FlowFieldModule` purely from Schema 5 JSON.
  - Zero regression on existing 30 catalogue recipes (`npm run check` + `swift test` green).

---

### Phase 2 (P0/P1) — Unified Metal Offscreen Compositor & HDR Bloom
**Goal:** Eliminate the split Canvas/Metal/`EffectPassLayer` ceiling (`G2`) with a single `CAMetalLayer`-backed Metal render graph.
- **Tasks:**
  1. Build `EffectMetalCompositor` in `HaloFXVisual` rendering into an offscreen **`rgba16Float` HDR** texture:
     - Upload cached `EmojiGlyphCache` rasters and procedural sprite atlases (`EffectPuffSprites`, flame/spark/ring/shard/bolt primitives) to Metal textures.
     - Support instanced rendering of **all** high-frequency particle kinds (including `front` layer, `flame`, `shard`, `ring`, `bolt`, `confetti`, and velocity-stretched sparks) with `normal`, `plusLighter`, `screen`, `multiply`, and alpha-mask blend modes.
     - Support flexible Z-order interleaving of characters and FX layers.
  2. Port `EffectPasses.metal` (`swirl`, `lens`, `shockwave`, `ripple`, `shimmer`, `fog`, `ring`, `sky`, `tint`, `dissolve`, `grade`) into the compositor's ping-pong pass graph so distortion and color passes compose seamlessly with Metal-rendered particles and targetable layer ranges.
  3. Implement a **half/quarter-res separable Kawase HDR bloom** pass (extracting emissive values > 1.0) + subtle highlight-preserving tone map to `bgra8Unorm` drawable.
  4. Keep `EffectRenderer` (`Canvas`) as the clean fallback and headless conformance oracle; verify M6 Metal device timing gate passes on physical iPhone 16 (`ios-9`).
- **Dependencies:** Phase 1.
- **Acceptance Criteria:**
  - Effects combining soft fills + `pass.shockwave` / `pass.lens` + `pass.bloom` + native emoji characters run 100% on Metal with **zero** Canvas fallback.
  - Physical iPhone 16 release sweep: **≤8.0 ms p95** (target ≤4–5 ms) at 60 FPS, **0 hitches**, passing `tools/spec-check/bin/metal-gate.mjs` on `ios-9` for all 30 catalogue effects.
  - Pixel-parity and determinism tests pass (identical frames on repeated runs with same seed).

---

### Phase 3 (P1) — 2D Dynamic Lighting, Procedural Elemental Shaders & Sub-Emitters
**Goal:** Close the core visual-quality gaps (`G3`, `G4`, `G9`) that separate stylized particles from cinematic VFX.
- **Tasks:**
  1. **2D Dynamic Point Lights:** Add declarative `visual.lights` (max 8 active lights per frame, `at: anchorPoint`, `color`, `intensity: EffectCurve`, `radius: EffectCurve`). Pass light uniforms to Metal fragment shaders; add tangent-space normal/thickness maps to `EffectPuffSprites` and rim-light shading to emojis and debris so explosions, fire, and lightning visibly illuminate surrounding smoke and characters.
  2. **Procedural Elemental Shaders (GPU-evaluated, stateless `f(uv, t, seed)`):**
     - Volumetric domain-warped **Fire / Fireball** shader (replaces low-res 64×128 8-frame CPU flame loop).
     - **Accretion / Plasma / Magic Ring** shader with directional flow and HDR core.
     - **Water / Caustic Splash** & **Crystalline Ice / Frost Refraction** shaders.
     - **Volumetric Light Shafts** shader.
  3. **Particle Expressiveness & Deterministic Sub-Emitters:**
     - Add analytical `sizeOverLife`, `opacityOverLife`, `colorOverLife`, `emissionRate` curves, and `stretch` (velocity-aligned motion blur) to `visual.layers`.
     - Add compile-time deterministic sub-emitters (`onDeath`, `onBounce`, `onInterval`, and path-head emission along `shape.stroke`) baked into `EffectScript` using derived seeds.
     - Elevate `FlowFieldModule` to shared scene-level `visual.forceFields` with time-varying strength curves and anchor-following vortices/attractors.
- **Dependencies:** Phase 2.
- **Acceptance Criteria:**
  - All 5 benchmark scenarios (Firecracker, Fire Explosion, Lightning Strike, Black Hole, Magical Energy Burst) achieve **Cinematic** visual quality on iPhone 16 at ≤8 ms p95, verified by keyframe + video inspection.
  - Every new capability is registered in `spec/capabilities/registry.json` and validated by `tools/spec-check`.
  - Arbitrary-timestamp scrubbing (`t = 0.0, 0.5, 1.23, 2.5`) produces bit-identical frames to sequential playback.

---

### Phase 4 (P1/P2) — Physical Actions, Recipe Templates & Camera Rig
**Goal:** Close the Action Library, Composition, and Camera gaps (`G5`, `G6`, `G7`) so AI agents and humans can author complex multi-stage effects cleanly under 32 KB.
- **Tasks:**
  1. **Fix & Extend `InteractionSolver`:**
     - Make movement actions (`approach`, `retreat`, `fly`, `recoil`) persist their end state cleanly instead of snapping back.
     - Honor `actions[].params`, configurable `ease`, and configurable event emission phase (`emitsAt: 0..1`).
     - Add 6 high-leverage physical/elemental actions: `interaction.fx.shatter` (Voronoi UV-clipped emoji fragmentation), `interaction.fx.dissolve` (per-character noise dissolve with glowing rim), `interaction.fx.ignite`, `interaction.fx.freeze`, `interaction.force.impulse` (radial blast/implosion), and `interaction.move.launch`.
  2. **Reusable Recipe Templates:** Add recipe-local `templates` + `instances` (expanded deterministically at compile time with derived sub-seeds).
  3. **2D Camera Rig:** Add `stage.camera` (`zoom`, `pan`, `roll`, `shake` curves + optional impact chromatic-aberration pulse) applied in the Metal compositor.
- **Dependencies:** Phase 1 (can run in parallel with Phase 3; camera rig integrates with Phase 2 compositor).
- **Acceptance Criteria:**
  - `firecracker_burst.v5.json` re-authored using `templates` + sub-emitters drops from **59.9 KB (3,324 lines)** to **<8 KB** while visually surpassing the current version.
  - Emoji shatter and dissolve actions work deterministically on any native emoji glyph (including ZWJ/VS16).
  - MCP authoring loop (`tools/mcp-server/`) validates, inspects, and renders template-based cinematic recipes end-to-end.

---

### Phase 5 (P2) — 30-Effect Cinematic Rework, Device Stress Validation & Web Parity
**Goal:** Re-author the 30 official Halo Emoji catalogue effects to cinematic quality, pass blind human review, and align Web portability.
- **Tasks:**
  1. Re-author the 30 catalogue recipes in `recipes/library/` using the Phase 1–4 engine capabilities (prioritizing the hero visual archetypes: Firecracker, Bomb/Fire Explosion, Lightning Strike, Frost Explosion, Tidal Wave, Tornado Chaos, Meteor Impact, Energy Shield, Rocket Launch, Fireworks, plus expressive character interactions).
  2. Run full physical iPhone 16 stress suite: 60 FPS & 120 FPS (ProMotion opt-in), audio+haptics enabled, 2× concurrent effects, and 5-minute thermal endurance test.
  3. Run blind human review (`review/round-3`, 2+ non-author reviewers; every criterion ≥ 3, mean ≥ 4, blind recognizability with names/descriptions hidden).
  4. Begin Web M3 portable compiler + WebGPU/Canvas2D renderer targeting the unified `EffectFramePlan` data model (no platform-specific recipe forks).
- **Dependencies:** Phases 3 and 4.
- **Acceptance Criteria:**
  - 30/30 catalogue recipes pass `npm run check`, `swift test`, 32 KB wire-sharing limit W1, iPhone 16 ≤8 ms p95 / 0 hitches (with audio+haptics), and blind human review.

---

## 3. Validation Strategy

| Validation Layer | Tool / Gate | What It Proves |
|---|---|---|
| **Spec & Registry** | `npm run check` (`tools/spec-check`) | Schema validity, capability registration, registry-Swift sync, no silent field drops, 32 KB wire limit, link integrity. |
| **Determinism & Scrubbing** | `swift test` (`GoldenPlanTests`, `HaloEmojiCatalogueV1Tests`) | Bit-exact `EffectScript` plans, arbitrary-timestamp `f(plan, t)` equivalence, seed isolation across streams. |
| **Visual Parity & Automated Gates** | `HaloFXRender` + `tools/spec-check/src/visual-gates.mjs` | Q1 (stage energy), Q2 (no dead air), Q4a (no clip-art), Q4b (crisp native emoji), Metal vs. Canvas parity. |
| **Physical Device Performance** | `tools/device-harness` on iPhone 16 (`iPhone17,3`) | Rolling p95 ≤ 8 ms (60 FPS) / ≤ 4 ms (120 FPS), 0 hitches > 16.7 ms, flat memory, thermal nominal/fair, Metal timing gate pass on `ios-9`, audio+visual sync. |
| **Cinematic Quality & Recognizability** | Blind human review (`tools/spec-check/src/review.mjs`) | 2+ non-author reviewers scoring anonymous Dark/Light 60 fps MP4 clips with names/descriptions hidden (`AGENTS.md` Principle 5). |

---

## 4. Final Prioritized Development Task List

### 1. What Must Change in the Architecture (P0–P1)
1. **Wire full Schema 5 ↔ v4 compilation parity** in `EffectRecipeV5+JSON.swift` and `EffectRecipeV5.swift` (`fields`, `shapes`, `environment`, `passes`, `timeline`, `stage`, `variation`, `depth`, `fx[].params`/`layer`, `actions[].params`, unified `RecipeTimeRef`).
2. **Build a unified Metal offscreen compositor (`EffectMetalCompositor`)** with `rgba16Float` HDR target, mip-chain Kawase bloom, localized ping-pong distortion/color passes, flexible Z-interleaving, and instanced rendering of all particles + cached emoji textures—eliminating the `EffectMetalSurface` vs. `EffectPassLayer` Canvas fallback wall.
3. **Add 2D dynamic point lighting & normal-mapped smoke/debris/emoji shading** so light sources illuminate surrounding particles and characters coherently.
4. **Add compile-time deterministic sub-emitters, life/emission curves, and shared scene-level force fields** to `EffectStage`/`EffectScript`.
5. **Fix `InteractionSolver` state persistence** and add 6 physical/elemental actions (`shatter`, `dissolve`, `ignite`, `freeze`, `impulse`, `launch`).
6. **Add recipe-local `templates`/`instances`** so complex multi-stage sequences stay concise and under 32 KB on the wire.

### 2. What Can Be Solved by Extending Existing Primitives (P1–P2)
1. Upgrade `fx.energy.lightning` to use `ShapeGrowthModule.branch` with leader-stroke propagation + return-stroke flicker.
2. Replace `fx.impact.explosion`'s comic `.burst` polygon with HDR flash + volumetric fireball shader + radial shockwave.
3. Add velocity-aligned particle stretching (`stretch`) for cheap, convincing motion blur on sparks, rain, and debris.
4. Add `screen`, `multiply`, and alpha-mask blend modes and a 2D `stage.camera` rig (`zoom`, `pan`, `roll`, `shake`).
5. Upgrade `EffectPuffSprites` to output albedo + normal/thickness maps; replace `EffectFlameSprites` with a procedural domain-warped fire shader.
6. Upgrade `tools/device-harness` to profile audio-on playback, concurrent effects, and sustained thermal load on iPhone 16.

### 3. What Can Be Solved by Better Recipe Authoring (After Phase 1–4)
1. Re-author the 30 official catalogue recipes (`recipes/library/*.v5.json`) using layered staging (build-up → anticipation → impact peak → secondary motion → atmospheric dissipation) instead of single-beat particle bursts.
2. Shrink `firecracker_burst.v5.json` from 59.9 KB to <8 KB via `templates` + sub-emitters while adding dynamic flash-lit smoke and shockwave distortion.
3. Fix the 2 existing A/V sync offsets (`emoji_fight`, `firecracker_burst`) and tune the `fire` voice distinction for `inferno_burst` vs. `rocket_launch`.
4. Use `tools/mcp-server/` with blind-review iteration to raise every one of the 30 effects to a genuine cinematic bar rather than expanding the catalogue count.

### 4. What Should NOT Be Implemented Yet
1. **No full 3D engine or ARKit rendering (`render.3d`):** 2.5D layered depth, normal-mapped lighting, and distortion shaders deliver 95% of cinematic messaging impact at a fraction of the complexity and battery cost.
2. **No live stateful GPU fluid/physics simulation (`simulation.gpu-live`):** Breaks deterministic random-access `frame = f(plan, t)` and cross-device replay.
3. **No executable code, custom shader source, or external image/video assets in recipes:** Violates `AGENTS.md` Principle 2 and the security model.
4. **No expansion beyond ~30 effects** until the core 30 pass the unified Metal gate, iPhone 16 stress tests, and blind human review.
