// What the web player can do, measured: draws (and sounds) the probe of every recipe capability on both platforms with compare.mjs,
// and once more on the web without the capability: a probe that cannot tell the two apart proves nothing.
// records the differences in capabilities.json, and sets the Web column (spec/capabilities/platforms/web.json) by them.
// Same needs as compare.mjs. Usage: node compare/capabilities.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { probeRecipe } from "../../../../tools/spec-check/src/probes.mjs";

const here = fileURLToPath(new URL(".", import.meta.url)), root = join(here, "../../../..");
const read = (path) => JSON.parse(readFileSync(join(root, path), "utf8"));
const probes = read("spec/conformance/expressive/probes.json"), registry = read("spec/capabilities/registry.json");
const kinds = new Map(registry.capabilities.map((c) => [c.id, c.kind]));
/** The player has no touch output, answers no gesture and takes no message (README): a matching picture would prove nothing. */
const ABSENT = new Set(["haptic", "haptic-style", "interaction", "text"]);
const HEARD = new Set(["sound", "audio", "acoustic-space"]);
/** Share of the sound that differs at most (16-bit rounding alone is about 0.0001 of a loud one). */
const SOUND = 0.02;

const VARIED = new Set(["variation", "variation-profile"]);
const folder = mkdtempSync(join(tmpdir(), "halo-capabilities-")), measured = join(folder, "rows.json"), measuredVaried = join(folder, "rows-varied.json");
try {
  const files = probes.capabilities.filter((p) => !ABSENT.has(kinds.get(p.id))).map((probe) => {
    const path = join(folder, `${probe.id}.json`);
    for (const [file, side] of [[path, "b"], [`${path}.without.json`, "a"]]) {
      const { recipe } = probeRecipe(probes, probe, side);
      if (probe.id === "emoji.shadow") recipe.stage = { backdrop: { opacity: 1, color: "#c8c0b0" } };  // black on black shows nothing
      writeFileSync(file, JSON.stringify(recipe));
    }
    return { id: probe.id, path, row: path.replace(/[/.]/g, "_"), varied: VARIED.has(kinds.get(probe.id)) };
  });
  const plainFiles = files.filter((f) => !f.varied);
  const variedFiles = files.filter((f) => f.varied);
  const run = spawnSync("node", [join(here, "compare.mjs"), ...plainFiles.map((f) => f.path)],
    { env: { MOMENTS: "5", ...process.env, RESULTS: measured, VARIATION: "0" }, encoding: "utf8", maxBuffer: 1 << 26 });
  const plainData = JSON.parse(readFileSync(measured, "utf8"));
  let limit = plainData.limit, refused = [...plainData.refused], rows = [...plainData.rows];
  if (variedFiles.length) {
    spawnSync("node", [join(here, "compare.mjs"), ...variedFiles.map((f) => f.path)],
      { env: { MOMENTS: "5", ...process.env, RESULTS: measuredVaried, VARIATION: "2" }, encoding: "utf8", maxBuffer: 1 << 26 });
    const variedData = JSON.parse(readFileSync(measuredVaried, "utf8"));
    refused.push(...variedData.refused);
    rows.push(...variedData.rows);
  }
  const by = new Map(rows.map((row) => [row.id, row])), results = {};
  for (const { id, row } of files) {
    const found = by.get(row), heard = HEARD.has(kinds.get(id));
    if (!found) { results[id] = { plays: false, why: refused.includes(row) ? "iOS refuses the probe" : "not measured" }; continue; }
    const off = found.without, seen = off && off.mean > 5 * found.mean && off.over > found.over;
    const told = !off || off.missing || off.sound > SOUND || (!heard && seen);
    const same = told && !found.missing && !found.errors && found.mean <= limit.mean && found.over <= limit.over && found.sound <= SOUND;
    results[id] = { plays: same, mean: +found.mean.toFixed(3), over24: +found.over.toFixed(3), sound: +found.sound.toFixed(4),
      ...(off && !off.missing ? { without: { mean: +off.mean.toFixed(3), over24: +off.over.toFixed(3), sound: +off.sound.toFixed(4) } } : {}),
      ...(same ? {} : { why: found.missing ? `needs something the player lacks (${found.missing})` : told ? "differs from iOS" : "looks the same without it" }) };
  }
  writeFileSync(join(here, "capabilities.json"), `${JSON.stringify({
    $comment: "Recorded by compare/capabilities.mjs; do not edit. Each capability's probe on the web player against iOS: the largest mean difference (of 255), the largest share of pixels over 24 levels (%), and for sound the share that differs; `without` is the same for a web player that lacks the capability.",
    limit: { mean: limit.mean, over24: limit.over, sound: SOUND }, results }, null, 1)}\n`);
  const overlay = read("spec/capabilities/platforms/web.json");
  for (const [id, { plays }] of Object.entries(results)) {
    if (plays) overlay.capabilities[id] = { status: "recipe", evidence: ["packages/web/player/compare/capabilities.json"] };
    else if (overlay.capabilities[id]?.status === "recipe") overlay.capabilities[id] = { status: "planned" };
  }
  writeFileSync(join(root, "spec/capabilities/platforms/web.json"), `${JSON.stringify(overlay, null, 1)}\n`);
  const failed = Object.entries(results).filter(([, r]) => !r.plays);
  console.log(`${files.length - failed.length} of ${files.length} capabilities play on the web as on iOS`);
  for (const [id, r] of failed) console.log(`  ${id}: ${r.why}${r.mean === undefined ? "" : ` (mean ${r.mean}, over24 ${r.over24}%${r.sound === undefined ? "" : `, sound ${r.sound}`})`}`);
  if (!rows.length) console.log(run.stdout, run.stderr);
} finally { rmSync(folder, { recursive: true, force: true }); }
