## What and why

<!-- One concern per pull request. Link the ADR for architectural changes. -->

## Specification impact

- [ ] None
- [ ] Recipe schema (`spec/recipe`), with a migration note if breaking
- [ ] Capability Registry (`spec/capabilities`): registry revision bumped
- [ ] Validation rules (RECIPE_VALIDATION + `tools/spec-check` + a failing test)
- [ ] Plan hashes change for existing presets (listed in CHANGELOG)

## Checks

- [ ] `npm run check`
- [ ] `npm test --workspace tools/spec-check`
- [ ] Documentation marks statements as implemented (with a source path), specified or planned
