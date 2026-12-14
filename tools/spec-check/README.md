# `@halo-fx/spec-check`

Reference validator and repository architecture gate.

```bash
npm run check                                       # Full repository gate
npm test --workspace tools/spec-check               # Validator & architecture enforcement tests
node tools/spec-check/bin/validate.mjs <recipe.json>
node tools/spec-check/bin/hash.mjs <recipe.json>
node tools/spec-check/bin/review.mjs --help         # Blind human review sheet helper
```
