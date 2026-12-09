# packages

Runtime packages. **Nothing here is implemented yet**: the engine still lives in the Halo app and moves here in M1 (iOS)
and M3 (Web) following the [migration plan](../docs/integration/MIGRATION_PLAN.md). Each folder holds only a README
until then, so the layout is visible without empty source trees.

| Folder | Ecosystem | Milestone | Details |
|---|---|---|---|
| [`ios/`](ios/README.md) | Swift package `HaloFX` (SwiftPM) | M1–M2 | [IOS_INTEGRATION](../docs/integration/IOS_INTEGRATION.md) |
| [`web/`](web/README.md) | npm packages `@halo-fx/*` | M3 | [WEB_INTEGRATION](../docs/integration/WEB_INTEGRATION.md) |

Both runtimes implement the specification in [`spec/`](../spec/README.md); neither defines it
([AGENTS.md](../AGENTS.md) rule 1). They share no low-level rendering code ([ADR-0002](../docs/decisions/ADR-0002-ios-first-native-backends.md)).
