#!/usr/bin/env node
// Repository gate: registry, example recipes, required documents and relative Markdown links.
import { spawnSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { ROOT, checkShareable, loadSpec, readJSON, validateRecipe, validateRecipeText } from '../src/load.mjs';
import { checkCatalogue } from '../src/catalogue.mjs';
import { PORTABLE, checkDeterministicSwift, checkMcpServerSource, checkPortableSource, checkSwiftTargetBoundaries } from '../src/portability.mjs';
import { checkRegistrySwiftSync } from '../src/registry-sync.mjs';
import { evaluateMetalGate } from '../src/metal-gate.mjs';
import { checkWebCoreSource } from '../src/web-core.mjs';
import { evaluateFrameMetrics, evaluateHaloEmojiFrameMetrics, staleEvidence } from '../src/visual-gates.mjs';
import { collectionReport, diversityReport, fingerprintRecipe } from '../src/fingerprint.mjs';
import { contentHash } from '../src/integrity.mjs';
import { generated, staleEvidence as staleProbes, staleTouches, taxonomyProblemsNow } from '../src/catalog-files.mjs';

let failures = 0;
const fail = (msg) => { failures++; console.log(`FAIL ${msg}`); };
const ok = (msg) => console.log(`ok   ${msg}`);

// 1. Registry structure and identity.
const spec = loadSpec();
if (!spec.validateRegistryStructure(spec.registry)) fail(`registry: ${JSON.stringify(spec.validateRegistryStructure.errors)}`);
const ids = spec.registry.capabilities.map((c) => c.id);
const dupes = ids.filter((id, i) => ids.indexOf(id) !== i);
if (dupes.length) fail(`registry: duplicate ids ${dupes.join(', ')}`);
else ok(`registry revision ${spec.registry.registry}: ${ids.length} capabilities`);

// 2. Example recipes must validate; fixtures under recipes/invalid must fail.
const walk = (dir) => readdirSync(dir).flatMap((n) => {
  const p = join(dir, n);
  return statSync(p).isDirectory() ? (n === 'node_modules' || n.startsWith('.') ? [] : walk(p)) : [p];
});
for (const file of walk(resolve(ROOT, 'recipes')).filter((f) => f.endsWith('.json') && !f.endsWith('.report.json'))) {
  const rel = relative(ROOT, file);
  const text = readFileSync(file, 'utf8');
  const result = validateRecipeText(text, spec);
  // Recipes that declare a sharing permission must also pass the wire rules.
  if (result.ok && JSON.parse(text).meta?.sharing) {
    const wire = checkShareable(JSON.parse(text));
    if (wire.length) Object.assign(result, { ok: false, problems: wire });
  }
  if (result.ok) ok(`${rel} (ends ~${result.estimatedEnd.toFixed(2)}s; ios:${result.playable.ios} web:${result.playable.web})`);
  else fail(`${rel}\n${result.problems.map((p) => `       [${p.rule}] ${p.path}: ${p.message}`).join('\n')}`);
}

// 3. Required documents.
const required = readJSON('tools/spec-check/required-docs.json');
const missing = required.filter((p) => !existsSync(resolve(ROOT, p)));
if (missing.length) fail(`missing required documents:\n${missing.map((m) => `       ${m}`).join('\n')}`);
else ok(`${required.length} required documents present`);

// 4. Relative Markdown links resolve, including #anchors into Markdown files (GitHub heading slugs).
const markdown = walk(ROOT).filter((f) => f.endsWith('.md'));
const stripCode = (text) => text.replace(/```[\s\S]*?```/g, '');
// github-slugger rules: lowercase; drop everything but letters, marks, numbers, connector punctuation, spaces and '-'.
const slug = (heading) => heading.trim().toLowerCase().replace(/[^\p{L}\p{M}\p{N}\p{Pc} -]/gu, '').replace(/ /g, '-');
const anchorCache = new Map();
const anchorsOf = (file) => {
  if (!anchorCache.has(file)) {
    const seen = new Map();
    const set = new Set();
    for (const m of stripCode(readFileSync(file, 'utf8')).matchAll(/^#{1,6}\s+(.+?)\s*#*$/gm)) {
      const base = slug(m[1].replace(/\[([^\]]*)\]\([^)]*\)/g, '$1'));
      const n = seen.get(base) ?? 0;
      seen.set(base, n + 1);
      set.add(n ? `${base}-${n}` : base);
    }
    anchorCache.set(file, set);
  }
  return anchorCache.get(file);
};
let links = 0;
for (const file of markdown) {
  const text = stripCode(readFileSync(file, 'utf8'));
  for (const m of text.matchAll(/\]\(([^)\s]+)\)/g)) {
    const [target, anchor] = m[1].split('#');
    if (/^[a-z]+:/i.test(m[1])) continue;
    links++;
    const path = target ? resolve(dirname(file), decodeURI(target)) : file;
    if (!existsSync(path)) { fail(`${relative(ROOT, file)}: broken link ${m[1]}`); continue; }
    if (anchor && path.endsWith('.md') && !anchorsOf(path).has(decodeURIComponent(anchor).toLowerCase())) {
      fail(`${relative(ROOT, file)}: missing anchor ${m[1]}`);
    }
  }
}
ok(`${markdown.length} Markdown files, ${links} relative links checked`);

// 5. The effect quality audit (ADR-0025) is reproducible: its committed results match the evidence.
const auditRun = spawnSync(process.execPath, [resolve(ROOT, 'tools/spec-check/bin/effect-audit.mjs'), '--check'], { encoding: 'utf8' });
if (auditRun.status === 0) ok(auditRun.stdout.trim());
else fail(`effect audit: ${(auditRun.stdout + auditRun.stderr).trim()}`);

// 6. The official catalogue (ADR-0027, ADR-0030) agrees with the recipes that carry its behaviour.
const catalogue = readJSON('spec/catalogue/v1.json');
const bundled = readJSON('packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json').recipes;
const catalogueRecipes = catalogue.recipeSchema === 5
  ? catalogue.effects.map((e) => (e.recipePath && existsSync(join(ROOT, e.recipePath)) ? readJSON(e.recipePath) : null)).filter(Boolean)
  : bundled;
const catalogueProblems = checkCatalogue(catalogue, catalogueRecipes);
if (catalogueProblems.length) fail(`catalogue v${catalogue.version}\n${catalogueProblems.map((p) => `       ${p}`).join('\n')}`);
else {
  const done = catalogue.effects.filter((e) => e.status === 'implemented').length;
  ok(`catalogue v${catalogue.version} (schema ${catalogue.recipeSchema ?? 3}): ${catalogue.effects.length} effects, ${done} implemented`);
}

// 6b. The R1 split: legacy EffectRecipes.json + ArchivedRecipes.json remain disjoint and complete in registryOrder;
//     when catalogue is Schema 5, HaloFXLibrary/Resources/CatalogueV5 holds every catalogue recipe in sync with recipes/library.
{
  const archivedFile = readJSON('packages/ios/Sources/HaloFXArchive/Resources/ArchivedRecipes.json');
  const release = bundled.map((r) => r.id);
  const official = catalogue.effects.map((e) => e.id);
  const archivedIds = archivedFile.recipes.map((r) => r.id);
  const problems = [];
  if (catalogue.recipeSchema === 5) {
    const bundleV5Dir = join(ROOT, 'packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5');
    for (const e of catalogue.effects) {
      const libPath = join(ROOT, e.recipePath);
      const bunPath = join(bundleV5Dir, `${e.id}.v5.json`);
      if (!existsSync(bunPath)) problems.push(`HaloFXLibrary/Resources/CatalogueV5/${e.id}.v5.json is missing`);
      else if (readFileSync(libPath, 'utf8') !== readFileSync(bunPath, 'utf8')) {
        problems.push(`HaloFXLibrary/Resources/CatalogueV5/${e.id}.v5.json differs from ${e.recipePath}`);
      }
    }
  } else if (release.join() !== official.join()) {
    problems.push('HaloFXLibrary/Resources/EffectRecipes.json must hold exactly the catalogue effects, in catalogue order');
  }
  for (const id of archivedIds) if (release.includes(id)) problems.push(`${id} is both released and archived`);
  const order = archivedFile.registryOrder ?? [];
  const all = [...release, ...archivedIds];
  if (order.length !== new Set(order).size || order.length !== all.length || all.some((id) => !order.includes(id))) {
    problems.push('ArchivedRecipes.json registryOrder must name every release and archived recipe once');
  }
  if (problems.length) fail(`release/archive split\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`release/archive split: ${official.length} v5 catalogue recipes, ${release.length} legacy release, ${archivedIds.length} archived`);
}

// 7. Emblem geometry (tools/emblems) and the registry name the same variants in the same `trail` order, and the generated
//    Swift carries them all; bundled recipes (release and archived) only name registered emblems.
{
  const variants = spec.registry.capabilities.filter((c) => c.id.startsWith('shape.emblem.'))
    .sort((a, b) => a.legacyTrail - b.legacyTrail).map((c) => c.id.slice('shape.emblem.'.length));
  const designed = Object.keys(readJSON('tools/emblems/emblems.json'));
  const swift = readFileSync(join(ROOT, 'packages/ios/Sources/HaloFXCore/EffectEmblem+Geometry.swift'), 'utf8');
  const generated = [...swift.matchAll(/^ {8}\.([a-zA-Z]+): \[$/gm)].map((m) => m[1]);
  const archived = readJSON('packages/ios/Sources/HaloFXArchive/Resources/ArchivedRecipes.json').recipes;
  const named = [...bundled, ...archived].flatMap((r) => (r.layers ?? []).map((l) => l.emblem)).filter(Boolean);
  const problems = [];
  if (variants.some((v, i) => v !== designed[i]) || variants.length !== designed.length) problems.push(`registry ${variants} vs tools/emblems ${designed}`);
  if (generated.join() !== designed.join()) problems.push('EffectEmblem+Geometry.swift is stale: run python3 -I tools/emblems/emblems.py');
  for (const n of named) if (!variants.includes(n)) problems.push(`a bundled recipe names unregistered emblem ${n}`);
  if (problems.length) fail(`emblems\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`emblems: ${variants.length} variants agree across registry, geometry and recipes`);
}

// 8. Portable Swift modules import no platform framework (ADR-0015), use only deterministic APIs (AGENTS.md #3),
//    and all Swift targets obey engine isolation & no-AR/RealityKit boundaries (ADR-0007, ADR-0030).
{
  const problems = [];
  let files = 0;
  for (const module of Object.keys(PORTABLE)) {
    const dir = join(ROOT, 'packages/ios/Sources', module);
    for (const file of walk(dir).filter((f) => f.endsWith('.swift'))) {
      files++;
      const text = readFileSync(file, 'utf8');
      for (const p of checkPortableSource(module, text)) problems.push(`${relative(ROOT, file)} ${p}`);
      for (const p of checkDeterministicSwift(text)) problems.push(`${relative(ROOT, file)} ${p}`);
    }
  }
  const synthPath = join(ROOT, 'packages/ios/Sources/HaloFXAudio/EffectSynth.swift');
  if (existsSync(synthPath)) {
    files++;
    const synthText = readFileSync(synthPath, 'utf8');
    for (const p of checkPortableSource('HaloFXLibrary', synthText)) problems.push(`${relative(ROOT, synthPath)} ${p}`);
    for (const p of checkDeterministicSwift(synthText)) problems.push(`${relative(ROOT, synthPath)} ${p}`);
  }
  const iosSourcesDir = join(ROOT, 'packages/ios/Sources');
  for (const target of readdirSync(iosSourcesDir)) {
    const tDir = join(iosSourcesDir, target);
    if (!statSync(tDir).isDirectory()) continue;
    for (const file of walk(tDir).filter((f) => f.endsWith('.swift'))) {
      for (const p of checkSwiftTargetBoundaries(target, readFileSync(file, 'utf8'))) {
        problems.push(`${relative(ROOT, file)} ${p}`);
      }
    }
  }
  if (problems.length) fail(`portable & deterministic core / module boundaries\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`portable & deterministic core: ${files} portable sources + all Swift target boundaries verified`);
}

// 8b. Registry <-> Swift vocabulary & revision parity (AGENTS.md #1, #8).
{
  const problems = checkRegistrySwiftSync(ROOT, spec.registry);
  if (problems.length) fail(`registry-swift sync\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok('registry-swift sync: registryRevision and Schema 5 enums match spec/capabilities/registry.json');
}

// 8c. MCP server offline isolation (ADR-0029: zero network/model calls).
{
  const mcpDir = join(ROOT, 'tools/mcp-server/src');
  const mcpFiles = existsSync(mcpDir) ? walk(mcpDir).filter((f) => f.endsWith('.mjs')) : [];
  const problems = mcpFiles.flatMap((file) => checkMcpServerSource(readFileSync(file, 'utf8')).map((p) => `${relative(ROOT, file)} ${p}`));
  if (problems.length) fail(`mcp-server isolation (ADR-0029)\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`mcp-server isolation: ${mcpFiles.length} source(s) make no network calls`);
}

// 9. Schema 4 in the runtime: the iOS core embeds the schema unchanged, and every shipped legacy recipe the Swift migrator
//    converted (spec/conformance/migration_v4.json, pinned by RecipeMigrationTests) passes the reference validator.
{
  const spec4 = readFileSync(join(ROOT, 'spec/recipe/v4/recipe.schema.json'), 'utf8');
  const embedded = readFileSync(join(ROOT, 'packages/ios/Sources/HaloFXCore/Resources/recipe.schema.json'), 'utf8');
  if (spec4 !== embedded) fail('packages/ios/Sources/HaloFXCore/Resources/recipe.schema.json differs from spec/recipe/v4/recipe.schema.json: copy it');
  else ok('embedded recipe schema matches spec/recipe/v4');
  const spec5 = readFileSync(join(ROOT, 'spec/recipe/v5/recipe.schema.json'), 'utf8');
  const embedded5 = readFileSync(join(ROOT, 'packages/ios/Sources/HaloFXCore/Resources/recipe.v5.schema.json'), 'utf8');
  if (spec5 !== embedded5) fail('packages/ios/Sources/HaloFXCore/Resources/recipe.v5.schema.json differs from spec/recipe/v5/recipe.schema.json: copy it');
  else ok('embedded recipe schema v5 matches spec/recipe/v5');
  const pkgSwift = readFileSync(join(ROOT, 'Package.swift'), 'utf8');
  if (!pkgSwift.includes('Resources/recipe.schema.json') || !pkgSwift.includes('Resources/recipe.v5.schema.json')) {
    fail('Package.swift must bundle both Resources/recipe.schema.json and Resources/recipe.v5.schema.json');
  } else ok('Package.swift bundles v4 and v5 recipe schemas');
  const golden = readJSON('spec/conformance/migration_v4.json');
  // Authoring defects already in shipped legacy recipes, which migration carries over faithfully. Fixing them would change
  // a release effect's plan (AGENTS.md rule 11), so they are pinned here exactly: a new finding fails, and so does a
  // pinned one that disappears (remove it from the list). Archived recipes leave the release build in R1.
  const known = new Set(golden.knownFindings ?? []);
  const found = new Set();
  for (const recipe of golden.recipes) {
    for (const p of validateRecipe(recipe, spec).problems ?? []) found.add(`${recipe.id} ${p.rule} ${p.path}`);
  }
  const unexpected = [...found].filter((f) => !known.has(f));
  const fixed = [...known].filter((f) => !found.has(f));
  if (unexpected.length || fixed.length) {
    fail(`migrated recipes (Swift migrator vs reference validator)\n${[...unexpected.map((f) => `new: ${f}`), ...fixed.map((f) => `no longer found (unpin): ${f}`)].map((l) => `       ${l}`).join('\n')}`);
  } else ok(`migrated recipes: all ${golden.recipes.length} pass the reference validator (${known.size} pinned legacy findings)`);
}

// 10. M6 device timing record (ADR-0028: a measurement, not a selection gate). Every run is well formed; report it.
{
  const evidence = readJSON('docs/performance/evidence/metal_timing.json');
  const bad = (evidence.runs ?? []).filter((r) => typeof r.platform !== 'string' || !Number.isInteger(r.gpuFamily)
    || typeof r.date !== 'string' || !Array.isArray(r.effects)
    || r.effects.some((e) => typeof e.id !== 'string' || typeof e.passes !== 'boolean'));
  if (evidence.format !== 'halo-fx.metal-timing') fail('metal_timing.json: unexpected format');
  else if (bad.length) fail(`metal_timing.json: ${bad.length} malformed run(s)`);
  else {
    const gate = evaluateMetalGate(evidence);
    ok(`Metal device timing (record only): all effects pass on [${gate.passed.join(', ')}], not on [${gate.failed.join(', ')}]`);
  }
}

// 11. The Web core (@halo-fx/core) is portable (ADR-0015): no DOM, Web Audio, WebGPU or Node-only APIs, relative imports.
{
  const dir = join(ROOT, 'packages/web/core/src');
  const sources = existsSync(dir) ? walk(dir).filter((f) => f.endsWith('.ts')) : [];
  const problems = sources.flatMap((file) => checkWebCoreSource(readFileSync(file, 'utf8')).map((p) => `${relative(ROOT, file)} ${p}`));
  if (problems.length) fail(`portable Web core (ADR-0015)\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`portable Web core: ${sources.length} sources in @halo-fx/core use no platform API`);
}

// 12. Automated visual gates (EFFECT_QUALITY_PROCESS stage 3; proposed, so a record, not yet a release gate): the
//     calibration reference must pass; report the release effects that fail.
{
  const { release, reference } = evaluateFrameMetrics(readJSON('docs/audit/effects/evidence/frame_metrics.json'));
  const badReference = reference.filter((r) => r.failed.length);
  if (badReference.length) fail(`visual gates: reference effects fail their own calibration: ${badReference.map((r) => r.id).join(', ')}`);
  else {
    const failing = release.filter((r) => r.failed.length);
    ok(`legacy Halo FX visual gates (record only, schema 3 frame metrics): ${release.length - failing.length} of ${release.length} effects pass Q1, Q2, Q4; `
      + `failing: ${failing.map((r) => `${r.id} ${r.failed.join('+')}`).join(', ')}`);
  }
}

// 13. Halo Emoji v1.0 visual gates (HALO_EMOJI_ACCEPTANCE Q1/Q2/Q4a/Q4b) over the Schema 5 catalogue's committed frame
//     metrics (HaloFXRender, Dark and Light). Thresholds are still proposed, so a record; but every recipe that fails is
//     named, so a catalogue-wide pass never hides one. The evidence must cover exactly the library recipes.
{
  const file = readJSON('docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
  const library = readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).map((f) => f.slice(0, -8)).sort();
  const results = evaluateHaloEmojiFrameMetrics(file, (id) => readJSON(`recipes/library/${id}.v5.json`));
  const covered = results.map((r) => r.id).sort();
  const stale = staleEvidence(file, (id) => readJSON(`recipes/library/${id}.v5.json`));
  if (JSON.stringify(covered) !== JSON.stringify(library)) {
    fail(`Halo Emoji visual gates: evidence covers ${covered.length} recipes, the library has ${library.length}; re-render it`);
  } else if (stale.length) {
    fail(`Halo Emoji visual gates: recipes changed since their evidence was rendered (tools/spec-check/bin/record-frame-metrics.mjs): ${stale.join(', ')}`);
  } else {
    const failing = results.filter((r) => r.failed.length);
    ok(`Halo Emoji visual gates (record only): ${results.length - failing.length} of ${results.length} recipes pass Q1, Q2, Q4a, Q4b in Dark and Light`
      + (failing.length ? `; failing: ${failing.map((r) => `${r.id} ${r.failed.join('+')}`).join(', ')}` : ''));
  }
}

// 14. Creative diversity (ADR-0032): the catalogue keeps no duplicates and no collection habits, and every AI draft in
//     recipes/drafts is valid, carries the accepted generation report of its exact bytes, and is not a duplicate of the
//     catalogue or of another draft.
{
  const spec = loadSpec();
  const readDir = (dir) => (existsSync(join(ROOT, dir)) ? readdirSync(join(ROOT, dir)).filter((f) => f.endsWith('.v5.json')).sort().map((f) => ({ file: `${dir}/${f}`, recipe: readJSON(`${dir}/${f}`) })) : []);
  const library = readDir('recipes/library').map(({ recipe }) => ({ id: recipe.id, fingerprint: fingerprintRecipe(recipe) }));
  const catalogue = collectionReport(library);
  const problems = [];
  for (const d of catalogue.duplicates) problems.push(`catalogue: ${d.a} and ${d.b} are variants of one effect (${d.composition})`);
  for (const h of catalogue.habits) problems.push(`catalogue habit ${h.id}: ${h.message}`);
  const drafts = readDir('recipes/drafts');
  const draftFps = [];
  for (const { file, recipe } of drafts) {
    const res = validateRecipe(recipe, spec);
    if (!res.ok) { problems.push(`${file}: ${res.problems.slice(0, 3).map((p) => `${p.rule} ${p.path} ${p.message}`).join('; ')}`); continue; }
    const reportFile = file.replace(/\.v5\.json$/, '.report.json');
    if (!existsSync(join(ROOT, reportFile))) problems.push(`${file}: missing ${reportFile} (save drafts with publish_recipe)`);
    else {
      const report = readJSON(reportFile);
      if (report.contentHash !== contentHash(recipe)) problems.push(`${file}: changed since its report; re-run evaluate_recipe and publish_recipe`);
      else if (report.accepted !== true) problems.push(`${file}: its report was not accepted`);
    }
    const fp = fingerprintRecipe(recipe);
    const d = diversityReport(fp, [...library, ...draftFps]);
    if (d.verdict === 'duplicate') problems.push(`${file}: duplicate of ${d.nearest[0].id} (${d.maxSimilarity})`);
    draftFps.push({ id: recipe.id, fingerprint: fp });
  }
  const batch = draftFps.length >= 3 ? collectionReport(draftFps) : { habits: [] };
  for (const h of batch.habits) problems.push(`drafts habit ${h.id}: ${h.message}`);
  if (problems.length) fail(`creative diversity (ADR-0032)\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else ok(`creative diversity: ${library.length} catalogue recipes, nearest pair ${catalogue.maxPair?.composition ?? '-'} (${catalogue.maxPair?.a} / ${catalogue.maxPair?.b}), no habits; ${drafts.length} AI drafts valid, reported and distinct`);
}

// 15. Expressive capability catalog (ADR-0033): the generated files are current, the curated taxonomy covers the registry, and
//     the executed evidence was recorded for exactly these probes.
{
  const problems = taxonomyProblemsNow();
  const files = problems.length ? {} : generated();
  for (const [path, text] of Object.entries(files)) {
    if (!existsSync(join(ROOT, path)) || readFileSync(join(ROOT, path), 'utf8') !== text) problems.push(`${path} is out of date: run \`npm run catalog\``);
  }
  const stale = staleProbes();
  if (stale.length) problems.push(`evidence not recorded for ${stale.slice(0, 5).join(', ')}${stale.length > 5 ? ` and ${stale.length - 5} more` : ''} (HALO_WRITE_EXPRESSIVE=1, ADR-0033)`);
  const touches = staleTouches();
  if (touches.length) problems.push(`touch recorded for another probe of ${touches.join(', ')}: measure it again (-acceptance touches in tools/device-harness)`);
  if (problems.length) fail(`expressive capability catalog (ADR-0033)\n${problems.map((p) => `       ${p}`).join('\n')}`);
  else {
    const { tally } = readJSON('spec/capabilities/catalog.json');
    ok(`expressive capability catalog: ${Object.entries(tally).map(([k, v]) => `${v} ${k}`).join(', ')}`);
  }
}

console.log(failures ? `\n${failures} check(s) failed` : '\nall checks passed');
process.exit(failures ? 1 : 0);
