# Emblems

Source of the drawn symbols of the `shape.emblem` capability (trophy, crown, rose…): original vector designs (AGENTS rule 9)
in a 200 × 200 box, each a list of closed paths (`M L Q C Z`, absolute) with a shading role:

| Role | Drawn as |
|---|---|
| `base` | the particle colour, lit from above |
| `shade` | the particle colour, darker |
| `light` | the particle colour, toward white |
| `ink` | near-black detail (eyes, mouths, lines) |
| `accent` | a fixed colour carried in the part |

```bash
python3 -I tools/emblems/emblems.py            # writes emblems.json and EffectEmblem+Geometry.swift
python3 -I tools/emblems/render.py tools/emblems/emblems.json /tmp/emblems.png   # flat preview (needs Pillow)
```

The order is permanent: an emblem's index is its legacy `trail` value in the execution plan. Append, never reorder.
`npm run check` verifies that the registry (`shape.emblem.*`), `emblems.json` and the generated Swift agree.
