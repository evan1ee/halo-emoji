# Release Process

## Purpose

How Halo FX versions and ships its artefacts ([ADR-0009](../decisions/ADR-0009-distribution-and-versioning.md)).

## Versioned things

| Artefact | Version | Bumped when |
|---|---|---|
| Recipe schema | Integer `schema` (4) | Breaking change to the recipe format; needs a migrator step ([RECIPE_VERSIONING](../recipes/RECIPE_VERSIONING.md)) |
| Capability Registry | Integer `registry` revision | Any entry added or status changed |
| Runtime packages (Swift `HaloFX`, npm `@halo-fx/*`) | One SemVer train: Swift tag `X.Y.Z` (SwiftPM needs plain SemVer tags), npm tag `web-vX.Y.Z` with the same number | major = breaking API; minor = features; patch = fixes. Before 1.0 minors may break |
| AI authoring tools (MCP server, Skill) | Versioned with the repository; no deployed service ([ADR-0029](../decisions/ADR-0029-claude-code-authoring-skill-and-mcp.md)) | Follow the schema and registry they serve |

A change that alters plan hashes of existing presets is at least a **minor** release and is listed in the changelog.

## Steps

```mermaid
flowchart LR
  A["Main green"] --> B["Release PR<br/>CHANGELOG · versions"]
  B --> C["CI: spec · ios · web · conformance"]
  C --> D["Tag X.Y.Z and web-vX.Y.Z"]
  D --> E["Publish npm (GitHub Packages)"]
  D --> F["SPM resolves the tag"]
  E & F --> G["Halo bumps the dependency"]
```

1. Update [CHANGELOG.md](../../CHANGELOG.md) (Keep a Changelog sections) and package versions in one release PR.
2. All CI jobs pass, including golden plan hashes and conformance.
3. Tag. Web packages are published by a workflow from the tag. SPM needs no publishing.
4. Halo updates its pinned version in a separate PR in Halo.

## Hotfixes

Branch from the tag, fix, tag a patch. Never move or delete a published tag.

## Status

**Implemented for Swift.** `0.1.0` is the first tag (2026-12-09), on a commit whose `ios` and `spec` workflows
passed; Halo pins it exactly. npm publishing is specified; there are no web packages yet.
