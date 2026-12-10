# AGENTS.md — Halo FX invariants

Rules for anyone (human or agent) changing this repository. Most are enforced by `npm run check` and the tests.

1. **The specification leads.** A recipe feature exists when it is in the schema, the Capability Registry, the
   validation rules and the reference validator, in that order. Runtimes implement the specification; they do not
   define it.
2. **Recipes are data.** No recipe field may carry executable code, shader source, script, URL or file path. `assets`
   stays empty until a signed asset pipeline exists ([SECURITY_MODEL](docs/security/SECURITY_MODEL.md)).
3. **Determinism.** Same recipe, seed, intensity, stage size and tier give the same execution plan. Randomness comes
   only from the seeded, named streams ([VARIATION_SYSTEM](docs/multimodal/VARIATION_SYSTEM.md)). Never use the wall
   clock or an unseeded generator in composition. Adding a field never changes the random draws of existing fields.
4. **Never play half a recipe.** A runtime that cannot play every capability a recipe needs plays its declared fallback
   (or nothing), and says why.
5. **Validate everywhere.** The AI authoring tools (the Halo FX MCP server), the Studio and every runtime validate
   independently. A recipe is never trusted because of where it came from.
6. **Honest documentation.** Mark statements as implemented (with a source path), specified, or planned. The
   [audit](docs/audit/HALO_APP_ARCHITECTURE_AUDIT.md) is the evidence base.
7. **Reader's choice.** Sound and haptics are always optional and follow the reader's preferences and the system state;
   recipes may only say `optional` or `preferred`.
8. **Capability ids are permanent.** Deprecate, never rename or reuse.
9. **Clean room.** Never copy code, assets or strings from copyleft projects.
10. **The core is platform-independent.** `HaloFXCore` imports only portable Foundation and builds on Linux;
    `@halo-fx/core` uses no DOM, Web Audio, WebGPU or Node-only APIs. Platform facts enter as values or injected
    protocols ([ADR-0015](docs/decisions/ADR-0015-platform-independent-core.md)).
11. **Release effects are preserved.** Until the R1 split every effect keeps its id and identical plan (golden plans);
    after it, release effects do, and archived effects carry no guarantee. Convert one to a recipe only when the
    conversion is exact ([ADR-0014](docs/decisions/ADR-0014-hybrid-native-and-recipe-effects.md)). A change to an
    effect's visual behaviour or playback experience ships under a new id; implementation-only changes keep the id.
    Ids are never reused ([ADR-0026](docs/decisions/ADR-0026-archive-without-compatibility.md)); the one recorded
    exception is the four ids the v1.0 catalogue redefined ([ADR-0027](docs/decisions/ADR-0027-official-v1-catalogue.md)).
    A v1.0 effect is fixed from its acceptance; before it, a redesign keeps the id (ADR-0027 amendment).
16. **Quality first.** An effect enters the release catalogue only through the
    [audit](docs/audit/EFFECT_QUALITY_AUDIT.md) and the [acceptance tests](docs/quality/EFFECT_ACCEPTANCE.md). Never
    lower the bar to fill a count or a category; archive instead of deleting.
12. **Attribution is never removed.** Remixes append to `meta.lineage` and add their own author; no tool or AI
    step may drop or replace an earlier author ([ADR-0018](docs/decisions/ADR-0018-recipe-ownership-attribution-and-sharing.md)).
13. **No direct identifiers in recipes.** Creators appear only as pseudonymous Creator IDs; never emails, Matrix ids,
    phone numbers, credentials or names ([ADR-0021](docs/decisions/ADR-0021-pseudonymous-creator-identity.md)).
14. **Say what integrity does not do.** Attribution and permissions are enforced by apps and validators, not
    cryptographically; hashes do not prove authorship; a valid signature does not prove originality or rights
    ([RECIPE_INTEGRITY](docs/security/RECIPE_INTEGRITY.md)).
15. **No raw prompts at rest by default.** Evaluation content needs explicit opt-in and is never used for training
    without separate consent. Halo's Privacy Policy is authoritative for retention
    ([ADR-0019](docs/decisions/ADR-0019-evaluation-data-consent-and-retention.md)).

Gate:

```bash
npm run check
```

```bash
npm test --workspace tools/spec-check
```
