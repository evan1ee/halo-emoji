# Changelog

All notable changes to Halo FX. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Packages follow
[Semantic Versioning](https://semver.org/). The recipe format and the Capability Registry are versioned separately
(see [RECIPE_VERSIONING](docs/recipes/RECIPE_VERSIONING.md)).

## [Unreleased]

### Added — Milestone 0 (foundation)

- Architecture audit of the Halo effects engine (`evan1ee/halo@feat/effect-modules`, commit `7404580`).
- Architecture, recipe, AI, Studio, integration, quality and migration documentation, and ADR-0001 to ADR-0013.
- Recipe JSON Schema, schema 4 (`spec/recipe/v4/recipe.schema.json`).
- Capability Registry, revision 1 (`spec/capabilities/registry.json`) and its schema.
- `tools/spec-check`: the reference recipe validator (V0 envelope, JSON Schema, semantic rules), rule tests, and the
  repository gate (registry, recipes, required documents, links and anchors, Mermaid diagrams).
- Example recipes in schema 4 (`recipes/examples`).
- CI workflow for the spec gate; pull-request and issue templates; `.editorconfig`.
- Approved product decisions: ADR-0013 accepted (32 KB shared recipes); ADR-0014 hybrid native and recipe effects;
  ADR-0015 platform-independent core; ADR-0016 iOS/macOS 26, iPhone 13 reference, 60/30/120 FPS; ADR-0017 AI service
  hosting, user-scoped tokens and no retention by default.
