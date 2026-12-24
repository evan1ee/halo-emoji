// Capability discovery, schema inspection, reference corpus lookup, and diversity helpers.
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join, relative, resolve } from "node:path";
import { ROOT, contentHash, readJSON, validateRecipe } from "../../spec-check/src/load.mjs";
import { DIVERSITY, diversityReport, fingerprintRecipe } from "../../spec-check/src/fingerprint.mjs";
import { exampleRecipe } from "../../spec-check/src/capability-catalog.mjs";
import { combine, untried } from "../../spec-check/src/combine.mjs";
import { presence, renderedMeasures } from "../../spec-check/src/creative-quality.mjs";
import { ToolInputError, getSpec } from "./definitions.mjs";
import { syncRequires } from "./authoring.mjs";

const SOURCES = { library: 'recipes/library', examples: 'recipes/examples', drafts: 'recipes/drafts' };

export function readCorpus(sources = ['library', 'examples', 'drafts']) {
  const out = [];
  for (const source of sources) {
    const dir = resolve(ROOT, SOURCES[source]);
    if (!existsSync(dir)) continue;
    for (const file of readdirSync(dir).filter((f) => f.endsWith('.v5.json')).sort()) {
      const rel = `${SOURCES[source]}/${file}`;
      out.push({ source, file: rel, recipe: readJSON(rel) });
    }
  }
  return out;
}

let libraryEvidence;
export function committedMetrics(recipe) {
  libraryEvidence ??= (() => {
    const p = resolve(ROOT, 'docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
    return existsSync(p) ? JSON.parse(readFileSync(p, 'utf8')) : null;
  })();
  if (!libraryEvidence?.effects?.[recipe.id]) return null;
  return libraryEvidence.recipes?.[recipe.id] === contentHash(recipe) ? libraryEvidence.effects[recipe.id].dark : null;
}

const fingerprintCache = new Map();
export function corpusFingerprints() {
  return readCorpus().map(({ source, file, recipe }) => {
    const key = `${file}:${contentHash(recipe)}`;
    if (!fingerprintCache.has(key)) fingerprintCache.set(key, fingerprintRecipe(recipe, { metrics: committedMetrics(recipe) }));
    return { id: recipe.id, source, file, fingerprint: fingerprintCache.get(key) };
  });
}

export function diversityFor(recipe, fingerprint, { against = [], corpus = true, top = 3 } = {}) {
  // A recipe is never compared with an earlier save of itself (same id in the corpus).
  const filtered = [
    ...(corpus ? corpusFingerprints().filter((c) => c.id !== recipe.id) : []),
    ...against.map((r, i) => ({ id: r?.id && r.id !== recipe.id ? r.id : `against[${i}]`, source: 'against', fingerprint: fingerprintRecipe(r) })),
  ];
  const report = diversityReport(fingerprint, filtered, { top });
  const sources = new Map(filtered.map((c) => [c.id, c.source]));
  report.nearest = report.nearest.map((n) => ({ ...n, source: sources.get(n.id) }));
  return report;
}

/**
 * Whether a catalogue recipe may be shown as an example of finish. Its recorded frames hold five of the seven presence
 * measures, so it may miss one, not two. Null without a record of these bytes.
 */
export function polished(recipe) {
  const metrics = committedMetrics(recipe);
  return metrics ? presence(renderedMeasures(metrics)).missed <= 1 : null;
}

/** The catalogue recipe to hold a candidate against: the nearest in composition that is an example of finish. */
export function referenceFor(recipe, fingerprint) {
  const pool = corpusFingerprints().filter((c) => c.source === 'library' && c.id !== recipe.id && polished(readJSON(c.file)));
  return diversityReport(fingerprint, pool, { top: 1 }).nearest[0]?.id ?? null;
}

// ---------------------------------------------------------------------------------------------------------------
// Discovery

const cached = (path) => { let value; return () => (value ??= readJSON(path)); };
const catalogFile = cached('spec/capabilities/catalog.json');
const taxonomyFile = cached('spec/capabilities/taxonomy.json');
const evidenceFile = cached('spec/conformance/expressive/evidence.json');
const probesFile = cached('spec/conformance/expressive/probes.json');

/** Capabilities that library recipes use together with `id`, most often first, leaving out those nearly every recipe has. */
function usedWith(id) {
  const uses = readdirSync(join(ROOT, 'recipes/library')).filter((f) => f.endsWith('.v5.json')).map((f) => readJSON(`recipes/library/${f}`).requires?.capabilities ?? []);
  const total = new Map(), together = new Map();
  for (const list of uses) for (const other of list) {
    total.set(other, (total.get(other) ?? 0) + 1);
    if (other !== id && list.includes(id)) together.set(other, (together.get(other) ?? 0) + 1);
  }
  return [...together].filter(([other]) => total.get(other) < uses.length * 0.7).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])).slice(0, 8).map(([other, recipes]) => ({ id: other, recipes }));
}

const combining = () => ({ sync: (recipe) => syncRequires(recipe).recipe, validate: (recipe) => validateRecipe(recipe, getSpec()) });

export function exploreCapabilities({ domain, family, query, ids, combine: pair, status, gaps = false } = {}) {
  const catalog = catalogFile();
  const known = (list) => {
    const unknown = list.filter((id) => !catalog.capabilities.some((c) => c.id === id));
    if (unknown.length) throw new ToolInputError(`unknown capability id(s): ${unknown.join(', ')}. Find ids with \`query\` or \`domain\`.`);
  };
  const brief = (c) => ({ id: c.id, status: c.status, description: c.description, cost: catalog.contracts[c.category].cost, ...(c.caveats ? { caveats: c.caveats } : {}) });
  if (family && !domain) throw new ToolInputError('`family` needs its `domain`.');
  if (ids?.length) {
    known(ids);
    const corpus = readCorpus().map(({ recipe }) => recipe.requires?.capabilities ?? []);
    return {
      statuses: catalog.statuses,
      capabilities: ids.map((id) => {
        const { example, parameters, category, ...c } = catalog.capabilities.find((x) => x.id === id);
        const recipe = exampleRecipe(probesFile(), id);
        return { ...c, category, contract: catalog.contracts[category], parameters: Object.fromEntries(parameters.map((p) => [p, catalog.parameters[p]])), usedWith: usedWith(id), untried: untried({ id, catalog, corpus, probes: probesFile(), tools: combining() }), ...(recipe ? { example: { at: example.at, recipe } } : {}) };
      }),
    };
  }
  if (pair) {
    known(pair);
    const made = combine(probesFile(), pair, combining());
    return made.ok ? { combine: pair, ...made, next: 'A technical starting point, not an idea: give it a story, then validate_recipe and evaluate_recipe.' } : { combine: pair, ...made };
  }
  let found = catalog.capabilities;
  if (domain) {
    const d = catalog.domains.find((x) => x.id === domain);
    const families = family ? d.families.filter((f) => f.name === family) : d.families;
    if (!families.length) throw new ToolInputError(`\`${domain}\` has no family \`${family}\`. Families: ${d.families.map((f) => f.name).join(', ')}`);
    const named = new Set(families.flatMap((f) => f.gaps ?? []));
    const of = (f) => found.filter((c) => c.domains.includes(`${d.id}/${f.name}`) && (!status || c.status === status));
    return {
      domain: d.name,
      families: families.map((f) => ({ name: f.name, coverage: f.coverage, ...(f.note ? { note: f.note } : {}), ...(f.gaps ? { gaps: f.gaps } : {}), capabilities: family ? of(f).map(brief) : of(f).map((c) => c.id) })),
      gaps: catalog.gaps.filter((g) => named.has(g.id)).map(({ id, title, today }) => ({ id, title, today })),
    };
  }
  if (gaps) return { note: 'None of this is available. Type `primitive`: do not imitate it with another capability; choose a different idea, or tell the user what is missing. Type `quality`: the engine draws or sounds this way for every recipe, so do not shrink, slow or drop anything to hide it.', gaps: catalog.gaps.map(({ id, title, type, phase, today, unlocks }) => ({ id, title, type, phase, today, unlocks })) };
  if (query || status) {
    const words = (query ?? '').toLowerCase().split(/\s+/).filter(Boolean);
    found = found.filter((c) => (!status || c.status === status) && words.every((w) => `${c.id} ${c.name} ${c.description} ${c.domains.join(' ')}`.toLowerCase().includes(w)));
    return { count: found.length, capabilities: found.slice(0, 40).map(brief), ...(found.length > 40 ? { more: `${found.length - 40} more: narrow the query` } : {}), ...(found.length ? {} : { hint: 'Nothing matches. See `gaps: true` for what the engine cannot do.' }) };
  }
  return {
    registry: catalog.registry, tally: catalog.tally, statuses: catalog.statuses,
    domains: catalog.domains.map((d) => ({ id: d.id, name: d.name, ...Object.fromEntries(['strong', 'partial', 'missing'].map((level) => [level, d.families.filter((f) => f.coverage === level).map((f) => f.name)])) })),
    next: 'Open a `domain` (and `family`), or `query` a behaviour; then ask for the `ids` you will use.',
  };
}

export function listCapabilities({ kind, platform, ids, detail = false, includeDeprecated = false } = {}) {
  const { registry } = getSpec();
  let items = registry.capabilities;
  if (!includeDeprecated) items = items.filter((c) => !c.deprecated && !c.id.startsWith('shape.emblem'));
  const kinds = {};
  for (const c of items) kinds[c.kind] = (kinds[c.kind] ?? 0) + 1;
  if (ids?.length) {
    const unknown = ids.filter((id) => !registry.capabilities.some((c) => c.id === id));
    if (unknown.length) throw new ToolInputError(`unknown capability id(s): ${unknown.join(', ')}. Call list_capabilities with a kind to see valid ids.`);
    items = registry.capabilities.filter((c) => ids.includes(c.id));
  }
  if (kind) {
    if (!kinds[kind] && !items.some((c) => c.kind === kind)) throw new ToolInputError(`unknown kind \`${kind}\`; known kinds: ${Object.keys(kinds).sort().join(', ')}`);
    items = items.filter((c) => c.kind === kind);
  }
  if (platform) items = items.filter((c) => ['recipe', 'degraded'].includes(c.platforms?.[platform]));
  let usage = null;
  if (detail) {
    usage = new Map();
    for (const { recipe } of readCorpus(['library'])) {
      const res = validateRecipe(recipe, getSpec());
      for (const id of res.capabilities ?? []) usage.set(id, [...(usage.get(id) ?? []), recipe.id]);
    }
  }
  return {
    registryRevision: registry.registry,
    recipeSchema: registry.recipeSchema,
    limits: registry.limits,
    kinds,
    count: items.length,
    capabilities: items.map((c) => ({
      id: c.id,
      kind: c.kind,
      summary: c.summary,
      platforms: c.platforms,
      ...(c.deprecated ? { deprecated: c.deprecated } : {}),
      ...(detail ? { notes: c.notes ?? null, evidence: c.evidence ?? [], usedBy: usage.get(c.id) ?? [] } : {}),
    })),
  };
}

export function getRecipeSchema({ version = 5, def, listDefs = false } = {}) {
  if (version !== 5) throw new ToolInputError(`only Schema 5 is supported (got ${version})`);
  const schema = readJSON('spec/recipe/v5/recipe.schema.json');
  if (listDefs) return { version, properties: Object.keys(schema.properties ?? {}), defs: Object.keys(schema.$defs ?? {}) };
  if (def) {
    const body = schema.$defs?.[def];
    if (!body) throw new ToolInputError(`unknown definition \`${def}\`; known: ${Object.keys(schema.$defs ?? {}).join(', ')}`);
    const refs = [...new Set([...JSON.stringify(body).matchAll(/#\/\$defs\/([A-Za-z0-9_]+)/g)].map((m) => m[1]))].sort();
    return { version, def, schema: body, references: refs };
  }
  return schema;
}

export function listShowcaseExamples({ source = 'all' } = {}) {
  const sources = source === 'all' ? ['library', 'examples', 'drafts'] : [source];
  return readCorpus(sources).map(({ source: src, file, recipe: r }) => ({
    source: src,
    file,
    id: r.id,
    name: r.meta?.name,
    category: r.meta?.category,
    concept: r.meta?.summary ?? null,
    characters: (r.characters ?? []).map((c) => ({ id: c.id, emoji: c.emoji, role: c.role })),
    capabilities: r.requires?.capabilities ?? [],
    archetypes: fingerprintRecipe(r).archetypes.map((a) => a.id),
  }));
}

export function getReferenceRecipe({ id, file } = {}) {
  if (!id && !file) throw new ToolInputError('pass `id` or `file`');
  let entry;
  if (file) {
    const abs = resolve(ROOT, file);
    if (!abs.startsWith(resolve(ROOT, 'recipes') + '/') || !abs.endsWith('.json') || !existsSync(abs)) throw new ToolInputError(`no recipe at ${file} (must be a .json file under recipes/)`);
    entry = { file: relative(ROOT, abs), recipe: JSON.parse(readFileSync(abs, 'utf8')) };
  } else {
    entry = readCorpus().find((e) => e.recipe.id === id);
    if (!entry) throw new ToolInputError(`no reference recipe with id \`${id}\`; call list_showcase_examples for ids`);
  }
  return { file: entry.file, recipe: entry.recipe, fingerprint: fingerprintRecipe(entry.recipe, { metrics: committedMetrics(entry.recipe) }) };
}

// ---------------------------------------------------------------------------------------------------------------
// Authoring

