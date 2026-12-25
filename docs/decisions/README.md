# Architecture Decision Records

Each ADR records one decision: its context, the decision, its consequences and the alternatives rejected. An ADR is
never edited to change its decision. It is superseded by a new ADR.

Status values: **Proposed** (not yet agreed; work may not depend on it), **Accepted**, **Superseded by ADR-NNNN**.

| ADR | Title | Status |
|---|---|---|
| [0001](ADR-0001-independent-repository.md) | Independent repository with spec, packages and service in one monorepo | Accepted |
| [0002](ADR-0002-ios-first-native-backends.md) | iOS first; a shared specification with native rendering backends | Accepted (shared-code rule superseded by 0040) |
| [0003](ADR-0003-precomposed-deterministic-execution-plan.md) | Precomposed, deterministic execution plan (`frame = f(plan, t)`) | Accepted |
| [0004](ADR-0004-recipe-v4-with-legacy-migrator.md) | Recipe schema 4, plus a migrator for legacy schemas 1–3 | Accepted |
| [0005](ADR-0005-capability-registry.md) | Machine-readable Capability Registry as the single source of capabilities | Accepted |
| [0006](ADR-0006-seeded-stream-variation.md) | Seeded, named-stream variation with conformance vectors | Accepted |
| [0007](ADR-0007-independent-modality-engines-one-clock.md) | Independent visual, audio and haptic engines on one clock | Accepted |
| [0008](ADR-0008-ai-generates-recipes-only.md) | The AI service generates validated recipes only, in TypeScript | Accepted (service superseded by 0029; recipes-only rule stands) |
| [0009](ADR-0009-distribution-and-versioning.md) | Distribution through SwiftPM and npm, with independent version lines | Accepted |
| [0010](ADR-0010-proprietary-license.md) | Proprietary license | Accepted |
| [0011](ADR-0011-studio-in-halo-app.md) | Studio lives in the Halo app and previews through the runtime | Accepted (AI-service calls superseded by 0029) |
| [0012](ADR-0012-simulation-tiers.md) | Three simulation tiers: closed-form, baked, live | Accepted |
| [0013](ADR-0013-custom-recipes-on-the-wire.md) | Custom recipes on the Matrix wire (32 KB inline) | Accepted |
| [0014](ADR-0014-hybrid-native-and-recipe-effects.md) | Hybrid effects: native presets preserved, recipes introduced gradually | Accepted (catalogue role superseded by 0025) |
| [0015](ADR-0015-platform-independent-core.md) | Halo FX Core is platform-independent | Accepted (allowed imports amended by 0040) |
| [0016](ADR-0016-platform-minimums-and-performance-targets.md) | iOS/macOS 26 minimum; iPhone 16 reference; 60 FPS primary, 30 fallback, 120 optional | Accepted |
| [0017](ADR-0017-ai-service-hosting-and-data.md) | AI service in Halo's backend; user-scoped tokens; no retention by default | Superseded by 0029 |
| [0018](ADR-0018-recipe-ownership-attribution-and-sharing.md) | Recipe ownership, mandatory attribution, lineage and sharing permissions | Accepted (identity superseded by 0021) |
| [0019](ADR-0019-evaluation-data-consent-and-retention.md) | Evaluation data: opt-in, withdrawal, no training; 30-day / 12-month periods pending policy approval | Accepted |
| [0020](ADR-0020-adaptive-frame-rate-and-quality.md) | Adaptive frame rate and quality: 2 s overload, 10 s recovery, hysteresis | Accepted |
| [0021](ADR-0021-pseudonymous-creator-identity.md) | Pseudonymous Creator IDs; no direct identifiers in recipes; account erasure | Accepted (post-deletion retention pending policy) |
| [0022](ADR-0022-recipe-integrity-hashes-and-blocklist.md) | Canonical content hashes, parent/root lineage hashes, hash blocklist; stated limits | Accepted |
| [0023](ADR-0023-ed25519-attribution-signatures.md) | Ed25519 attribution signatures over a signed manifest | Accepted (design; implementation M5+) |
| [0024](ADR-0024-identity-and-safety-operations.md) | Identity Service owns the Creator Directory; Trust & Safety owns the signed blocklist; refresh policy; anonymisation preferred on deletion | Accepted (deletion and retention pending policy) |
| [0025](ADR-0025-curated-first-release-catalogue.md) | Quality first: about 30 audited effects in the first release, the rest archived with identical plans | Accepted (direction; archive guarantee superseded by 0026; selection superseded by 0027) |
| [0026](ADR-0026-archive-without-compatibility.md) | Archived effects carry no playback or compatibility guarantee; new id for any behaviour change | Accepted (id reuse: one exception in 0027) |
| [0027](ADR-0027-official-v1-catalogue.md) | The official v1.0 catalogue: 30 communication-driven effects as recipes; four ids redefined once | Accepted |
| [0028](ADR-0028-metal-soft-fill-on-by-default.md) | Metal soft-fill on by default on iOS and macOS; a runtime GPU-budget fallback replaces the static device gate | Superseded by [0039](ADR-0039-remove-metal-soft-fill.md) |
| [0029](ADR-0029-claude-code-authoring-skill-and-mcp.md) | AI authoring through Claude Code, a Halo FX Skill and a local MCP server; no AI service | Accepted |
| [0030](ADR-0030-halo-emoji-product-direction.md) | Halo Emoji product direction, Schema 5 and reusable library architecture | Accepted |
| [0031](ADR-0031-per-send-seed-and-performance-variation.md) | One send = one seed = one performance: hex seed on the wire, event-id fallback, versioned variation, bounded per-send performance | Accepted |
| [0032](ADR-0032-creative-direction-diversity-and-evaluated-ai-drafts.md) | Creative-direction Skill, recipe fingerprints and diversity verdicts, evidence-based quality evaluation, 13-tool MCP surface, evaluated AI drafts | Accepted |
| [0033](ADR-0033-expressive-capability-catalog.md) | Expressive capability catalog: every capability graded by executed probes, generated catalog, MCP discovery, warnings for values that do not play | Accepted |
| [0034](ADR-0034-layers-attached-to-characters-and-events.md) | Layers born at, carried by or drawn to a character or an event, resolved when the plan is built | Accepted |
| [0035](ADR-0035-scenes-that-attach-repeat-and-react.md) | Passes and shapes that attach, fields that swallow, generations, repeats and beats, observed events, six hand-over actions | Accepted (whether people tell the six hand-overs apart is still open) |
| [0036](ADR-0036-filled-growth.md) | Flowers, wings, fans and ice that open, filled and shaded | Accepted |
| [0037](ADR-0037-scenes-that-cut-collide-flow-and-change.md) | Colliders, masks, liquid, reassembly, camera depth, cast shadows, moving sound and touch curves | Accepted |
| [0038](ADR-0038-jointed-bodies.md) | Jointed bodies: ropes, tails, ribbons, pendulums | Accepted |
| [0039](ADR-0039-remove-metal-soft-fill.md) | Metal soft fill removed: the compositor or Canvas, with the same runtime fallback | Accepted |
| [0040](ADR-0040-web-shares-the-swift-core-and-drawing-rules.md) | The web runs the Swift core and drawing rules through WebAssembly | Accepted |
| [0041](ADR-0041-cinematic-look-of-the-shared-renderer.md) | The cinematic look: a bloom chain, blurred glyph auras, a dusk on light pages | Accepted |
| [0042](ADR-0042-screen-presence-and-comparison-in-authoring.md) | Authored effects are held to the finish of the catalogue: screen presence, strips, a reference | Accepted |
| [0043](ADR-0043-emoji-edges-rebuilt-once.md) | Emoji edges are rebuilt once from their artwork, and full 3x resolution is earned | Proposed |
| [0044](ADR-0044-highlights-keep-their-colour.md) | Bright light keeps its colour instead of burning to white, and gradients are dithered | Accepted |
| [0045](ADR-0045-fast-characters-leave-a-streak.md) | Fast characters are blurred along their way for one frame, worked out from the plan | Proposed |
| [0046](ADR-0046-emoji-bend-and-follow-through.md) | Emoji bend, puff and squash along any direction, and a loose body follows its feet | Proposed |
| [0047](ADR-0047-places-on-an-emoji.md) | Eyes, mouth, feet and edges of an emoji are places a recipe can name | Proposed |
| [0048](ADR-0048-smoke-rolls-and-wears-away.md) | Smoke rolls, dissolves from its edge and laps around a character's feet | Proposed |
| [0049](ADR-0049-rooms-and-even-loudness.md) | Rooms with a dense tail, and shows brought near one loudness | Proposed |
| [0050](ADR-0050-depth-of-field.md) | The camera focuses on a depth, and what is nearer or further blurs | Proposed |
| [0051](ADR-0051-a-part-that-repeats.md) | A part of the show can repeat, past 5 s in all | Proposed |
| [0052](ADR-0052-expressions-act-with-the-whole-body.md) | Each expression bends, puffs and squashes in its own rhythm, and its cue comes from the face | Accepted |
| [0053](ADR-0053-characters-that-touch.md) | Two characters with `contact` press on each other where their outlines meet instead of passing through | Accepted |
| [0054](ADR-0054-linear-light-exposure-and-hdr.md) | Linear-light accumulation, exposure curve, and HDR output | Proposed |

Template: copy any ADR and keep its headings (Status, Date, Context, Decision, Consequences, Alternatives considered).
