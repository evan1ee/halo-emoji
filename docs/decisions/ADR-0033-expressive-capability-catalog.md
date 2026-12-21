# ADR-0033: An expressive capability catalog graded by execution

- **Status:** Accepted. [Reviewed](../quality/HALO_EMOJI_RELEASE_ACCEPTANCE.md#architecture-decisions) 2026-12-20
- **Date:** 2026-12-19
- **Extends:** [ADR-0005](ADR-0005-capability-registry.md) (Capability Registry),
  [ADR-0032](ADR-0032-creative-direction-diversity-and-evaluated-ai-drafts.md) (creative direction)

## Context

The registry says which capabilities exist and which platform plays them. It does not say what their parameters are, what
they combine with, what they cost, or whether anyone has seen them work. The [audit](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md)
changed every Schema 5 field and compared the compiled plan and the frames. Thirty documented parameters had no visible,
audible or tactile effect, although every one of them validates. All 34 library recipes use at least one.

## Decision

1. **Every capability is graded by running it.** A *probe* is a pair of valid recipes that differ in one field. The runtime
   compiles both; if the plans are equal, the field does nothing. Drawn fields are also rendered and compared as pixels.
   *Implemented:* [probes.mjs](../../tools/spec-check/src/probes.mjs),
   `packages/ios/Tests/HaloFXCoreTests/ExpressiveConformanceTests.swift`,
   `packages/ios/Tests/HaloFXTests/ExpressivePixelTests.swift`, evidence in `spec/conformance/expressive/`.
2. **The catalog is generated.** [catalog.json](../../spec/capabilities/catalog.json) joins the registry, the recipe schema,
   the evidence and the curated [taxonomy.json](../../spec/capabilities/taxonomy.json). A status is computed, never typed.
   Judgements (coverage of a family, contracts, gaps, defects only a person can see) live in the taxonomy. *Implemented:*
   `npm run catalog`; `npm run check` fails when a generated file is out of date or the evidence does not match the probes.
3. **The registry stays the only source of capability ids.** The catalog adds no id, changes no revision and is not read by
   a runtime.
4. **Agents discover; they do not memorise.** The MCP tool `explore_capabilities` serves the catalog, and `validate_recipe`
   warns about values that will not play. *Implemented:* [tools.mjs](../../tools/mcp-server/src/tools.mjs).
5. **No silent loss.** Every Schema 5 field needs a probe or a stated reason. A value either plays, is refused with a rule, or
   is warned about. *Implemented:* a test holds every library recipe to zero losses, and the evidence to no field, reference or
   ease that does nothing.
6. **What exists is made to play before anything is added.** The audit's nine P0 defects are fixed without a new capability,
   so those fixes left the registry at revision 20. *Implemented:* [P0 remediation](../audit/EXPRESSIVE_CAPABILITY_AUDIT.md#p0-remediation),
   `packages/ios/Tests/HaloFXCoreTests/RuntimeIntegrityTests.swift`,
   `packages/ios/Tests/HaloFXTests/RuntimeIntegrityPixelTests.swift`.

To record evidence after changing a probe or the runtime:

```bash
npm run catalog && HALO_WRITE_EXPRESSIVE=1 swift test --filter "Expressive" && npm run catalog
```

Touch is recorded on a phone, with `-acceptance touches` in [tools/device-harness](../../tools/device-harness/README.md) and then:

```bash
node tools/spec-check/bin/record-touch.mjs <pulled folder> "<device>" "<os>" <date> && npm run catalog
```

## Consequences

- A field that stops working, or starts working, fails a test until its evidence is recorded again and reviewed.
- "Verified" means *it has the effect it should have on the plan and is visible or synthesised*. It does not mean the result
  is beautiful; that stays a person's judgement (ADR-0032).
- Touch is graded from a phone's accelerometer (`spec/conformance/expressive/felt.json`, *implemented* 2026-12-20): a touch is
  verified when every play moved the phone more than every silence, and, for a style or a curve, when no play overlaps the one
  it is compared with. A changed probe or plan needs a new recording. This does not say how it feels, or that a person can tell
  two touches apart.
- Schema 5 touch now uses the vocabulary Schemas 3 and 4 always had. 29 library recipes feel different, so
  `spec/conformance/plan_vectors_halo_emoji_v1.json` is pinned again; the plans of earlier schemas are unchanged.
- The validator is stricter: an action without the cast it needs (S19), a second source of motion on a layer a block carries
  (S5), and default jitter above the audio bounds (S8) are refused. No library, example or draft recipe did any of these.
- `catalog.json` is large (about 480 KB). It is a repository file and is not shipped in a package.

## Alternatives considered

- **Extend `registry.json` with parameters and status.** Rejected: the registry ships inside negotiation, and hand-written
  status is what went stale.
- **Grade by reading the source.** Rejected: the cinematic audit did this and missed fields that are parsed and then dropped.
- **Make the validator refuse inert fields now.** Rejected for fields that could be made to play, which would have refused
  the whole library; done for those that cannot mean anything where they stand.
