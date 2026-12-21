// Pure tool handlers for the Halo Emoji local MCP server (ADR-0029, ADR-0030, ADR-0032).
// Calls tools/spec-check in-process and drives the real HaloFXRender macOS host so AI authoring always discovers,
// composes, validates, renders, evaluates, refines and saves against the real engine. No creative logic lives here:
// the Skill decides; these tools execute and measure.
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join, relative, resolve } from 'node:path';
import {
  ROOT,
  checkShareable,
  compileSchema,
  contentHash,
  loadSpec,
  readJSON,
  signedManifest,
  validateRecipe,
} from '../../spec-check/src/load.mjs';
import { evaluateEffect, evaluateHaloEmojiEffect } from '../../spec-check/src/visual-gates.mjs';
import { DIVERSITY, collectionReport, compareFingerprints, diversityReport, fingerprintRecipe } from '../../spec-check/src/fingerprint.mjs';
import { silentDrops } from '../../spec-check/src/silent-drops.mjs';
import { exampleRecipe } from '../../spec-check/src/capability-catalog.mjs';
import { combine, untried } from '../../spec-check/src/combine.mjs';
import { compareEvaluations, evaluateQuality } from '../../spec-check/src/creative-quality.mjs';

let cachedSpec;
const getSpec = () => (cachedSpec ??= loadSpec());

// Session-scoped receipts keyed by RFC 8785 contentHash, so publish_recipe can verify that the exact recipe bytes were
// rendered (ADR-0029 §7) and evaluated (ADR-0032).
const renderReceipts = new Map();
const evaluations = new Map();

/** A tool input or usage error: reported to the client as a tool result with isError, so the model can self-correct. */
export class ToolInputError extends Error {
  constructor(message, details = []) {
    super(message);
    this.details = details;
  }
}

const recipeArg = (description = 'The full recipe JSON object.') => ({ type: 'object', description });
const RENDER_OPTIONS = {
  seed: { type: 'integer', minimum: 0, default: 42 },
  variation: { type: 'integer', minimum: 0, maximum: 2, default: 0, description: 'Variation version to build with, as a real send does (ADR-0031): 0 bare plan, 1 energy/colour/wind, 2 adds the per-send performance. Compare seeds with 2 to see how sends differ.' },
  width: { type: 'number', minimum: 64, default: 390 },
  height: { type: 'number', minimum: 64, default: 844 },
  intensity: { type: 'string', enum: ['subtle', 'normal', 'epic'], default: 'normal' },
};

export const TOOL_DEFINITIONS = [
  // Discovery
  {
    name: 'list_capabilities',
    description: 'Discover what the engine can do: registered capabilities from spec/capabilities/registry.json. Filter by kind (shape, shape-variant, material, motion, modifier, wash, pass, emoji, sound, haptic, haptic-style, cinematic, fx, interaction-action, expression, text, ...), platform, or exact ids. With detail: true each entry adds notes, source evidence and the catalogue recipes that use it (worked references to read with get_reference_recipe). Call with no filter to get the kind counts first.',
    inputSchema: {
      type: 'object',
      properties: {
        kind: { type: 'string', description: 'Capability kind filter. Omit to list all; the result always includes kind counts.' },
        platform: { type: 'string', enum: ['ios', 'web'], description: 'Only capabilities playable (recipe or degraded) on this platform.' },
        ids: { type: 'array', items: { type: 'string' }, maxItems: 64, description: 'Exact capability ids to describe.' },
        detail: { type: 'boolean', default: false, description: 'Add notes, evidence paths and the catalogue recipes that use each capability.' },
        includeDeprecated: { type: 'boolean', default: false, description: 'Include deprecated capabilities.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'explore_capabilities',
    description: 'Understand what the engine can express, from executed evidence (ADR-0033). No arguments: the seven domains and their families with coverage, so you can see strengths and gaps. `domain` (optionally `family`): what it is built from, what is missing. `query`: search ids, names, descriptions and families. `ids`: the full contract of up to 12 capabilities: status, caveats, every parameter with type, range, unit notes and whether it really plays, compatibility, determinism, cost, capabilities it is used with, valid partners no recipe has tried yet (`untried`), and a complete valid example recipe. `combine`: two ids, for one valid recipe that uses both. `gaps: true`: what the engine cannot do yet, so you choose another idea instead of faking it.',
    inputSchema: {
      type: 'object',
      properties: {
        domain: { type: 'string', enum: ['actions', 'fx', 'motion', 'composition', 'sensory', 'character', 'advanced'] },
        family: { type: 'string', description: 'A family of `domain`, e.g. "combustion" or "anticipation".' },
        query: { type: 'string', minLength: 2, description: 'Words to find, e.g. "swirl" or "recoil".' },
        ids: { type: 'array', items: { type: 'string' }, minItems: 1, maxItems: 12 },
        combine: { type: 'array', items: { type: 'string' }, minItems: 2, maxItems: 2, description: 'Two capability ids to see together in one valid starting recipe, e.g. an `untried` partner.' },
        status: { type: 'string', enum: ['verified', 'undertested', 'partial', 'planned', 'unsupported'], description: 'Only capabilities with this status.' },
        gaps: { type: 'boolean', default: false },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_recipe_schema',
    description: 'Return the recipe JSON Schema (5 by default; 4 is legacy). Pass `def` to get one definition (e.g. layer, character, characterKeyframe, visual, audioEvent, hapticEvent, pass, cameraRig, recipeTemplate) with the names of the definitions it references, or `listDefs: true` for the definition names. The schema is the source of truth for parameters, enums and ranges.',
    inputSchema: {
      type: 'object',
      properties: {
        version: { type: 'integer', enum: [4, 5], default: 5 },
        def: { type: 'string', description: 'Name of one $defs entry to return.' },
        listDefs: { type: 'boolean', default: false, description: 'Return only top-level properties and $defs names.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'list_showcase_examples',
    description: 'List reference recipes: the 34 catalogue recipes (recipes/library), the showcase examples (recipes/examples) and saved drafts (recipes/drafts), each with its concept summary, cast, and composition archetypes. Use it to see what already exists before designing, then read one with get_reference_recipe.',
    inputSchema: {
      type: 'object',
      properties: {
        source: { type: 'string', enum: ['all', 'library', 'examples', 'drafts'], default: 'all' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_reference_recipe',
    description: 'Return one reference recipe in full (by id or by file path under recipes/) with its fingerprint, so a worked implementation of a technique can be studied. References show how capabilities combine; copy techniques, never compositions.',
    inputSchema: {
      type: 'object',
      properties: {
        id: { type: 'string', description: 'Recipe id, e.g. meteor_impact.' },
        file: { type: 'string', description: 'Path under recipes/, e.g. recipes/library/meteor_impact.v5.json.' },
      },
      additionalProperties: false,
    },
  },
  // Authoring
  {
    name: 'patch_recipe',
    description: 'Create or edit a recipe with RFC 6902 JSON Patch operations (add, remove, replace, move, copy, test), then validate. Omit `recipe` to start from a valid Schema 5 skeleton. With syncRequires (default) `requires.capabilities` is recomputed from what the recipe uses and `requires.registry` is set to the current registry, so S13 bookkeeping never needs hand edits. Use small targeted patches during refinement to keep the components that already work.',
    inputSchema: {
      type: 'object',
      required: ['operations'],
      properties: {
        recipe: recipeArg('The recipe to edit. Omit to start from a skeleton.'),
        operations: {
          type: 'array',
          maxItems: 256,
          items: {
            type: 'object',
            required: ['op', 'path'],
            properties: {
              op: { type: 'string', enum: ['add', 'remove', 'replace', 'move', 'copy', 'test'] },
              path: { type: 'string', description: 'JSON Pointer, e.g. /visual/layers/2/count or /characters/- to append.' },
              from: { type: 'string' },
              value: {},
            },
            additionalProperties: false,
          },
        },
        syncRequires: { type: 'boolean', default: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'validate_recipe',
    description: 'Validate a recipe against Schema 5, the Capability Registry and semantic rules S1–S22 (emoji graphemes, emblem ban, event DAG, duration, declared capabilities), plus wire rules W1/W2 with share: true. Returns problems with JSON paths, advisory warnings, used capabilities and playability.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        share: { type: 'boolean', description: 'Also enforce the 32 KB wire size and attribution rules (W1/W2).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'hash_recipe',
    description: 'Compute the RFC 8785 canonical content hash and signed manifest for a valid recipe.',
    inputSchema: { type: 'object', required: ['recipe'], properties: { recipe: recipeArg() }, additionalProperties: false },
  },
  // Execution and evaluation
  {
    name: 'inspect_plan',
    description: 'Compile a recipe with the Swift EffectRecipeReader and EffectScript (the real runtime) and return the deterministic plan: character tracks, audio cues, haptics, flashes, shakes, particle counts and EffectBudget.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: { recipe: recipeArg(), ...RENDER_OPTIONS },
      additionalProperties: false,
    },
  },
  {
    name: 'render_recipe',
    description: 'Render a recipe through the real HaloFXRender engine host: keyframe PNGs (attached as images), per-frame metrics, EffectBudget and the automated visual gates (Q1 energy, Q2 dead air, Q4a no clip-art/assets, Q4b emoji legibility and framing). Records a render receipt. evaluate_recipe runs this for you; use render_recipe for extra timestamps or themes while inspecting.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        ...RENDER_OPTIONS,
        scale: { type: 'number', minimum: 0.5, maximum: 3, default: 1 },
        theme: { type: 'string', enum: ['dark', 'light'], default: 'dark' },
        keyframes: { type: 'integer', minimum: 1, maximum: 12, default: 4 },
        times: { type: 'array', items: { type: 'number', minimum: 0 }, description: 'Optional explicit timestamps (seconds) for keyframe PNGs.' },
        outDir: { type: 'string', description: 'Optional output directory for rendered PNGs and report.json.' },
        includeImages: { type: 'boolean', default: true, description: 'Attach rendered keyframe PNGs as MCP image content blocks.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'fingerprint_recipe',
    description: 'Creative diversity check: abstract the recipe into what a viewer perceives (hero motion language, particle vocabulary, spatial layout, pacing, sound and haptic identity, palette, text treatment; emoji glyphs excluded) and compare it with every library, example and draft recipe plus any `against` recipes. Returns the nearest neighbours with per-facet similarity, the shared facets, composition anti-patterns with their recipe paths, and a verdict (distinct / similar / duplicate). Use it on the concept draft before polishing, and on sibling variants to make sure they are not interchangeable.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        against: { type: 'array', items: { type: 'object' }, maxItems: 16, description: 'Extra recipes to compare with (e.g. other drafts from this session).' },
        corpus: { type: 'boolean', default: true, description: 'Compare with recipes/library, recipes/examples and recipes/drafts.' },
        top: { type: 'integer', minimum: 1, maximum: 10, default: 3 },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'evaluate_recipe',
    description: 'The acceptance pipeline in one call: validate, compile, check determinism (same seed twice) and per-send variation stability, render dark and light through HaloFXRender, apply the visual gates, flash comfort and A/V sync, fingerprint against the corpus, and score seven creative dimensions (emoji_identity, motion, temporal_arc, visual_impact, composition, sensory, originality) from plan and rendered evidence. Returns accepted (true only when every technical gate passes, no creative dimension is below the floor, the mean reaches the bar and the recipe is not a duplicate), the blocking reasons, and the weakest dimensions with the recipe paths and refinement strategy for each finding. Keyframes are attached as images for visual review. Records an evaluation receipt that publish_recipe requires.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg(),
        seed: { type: 'integer', minimum: 0, default: 42 },
        themes: { type: 'array', items: { type: 'string', enum: ['dark', 'light'] }, minItems: 1, maxItems: 2, default: ['dark', 'light'] },
        keyframes: { type: 'integer', minimum: 1, maximum: 12, default: 4 },
        determinism: { type: 'string', enum: ['plan', 'render'], default: 'render', description: 'plan: compare two compiled plans; render: also re-render and compare every frame metric.' },
        against: { type: 'array', items: { type: 'object' }, maxItems: 16, description: 'Extra recipes for the diversity check.' },
        outDir: { type: 'string', description: 'Optional output directory for frames, reports and evaluation.json.' },
        includeImages: { type: 'boolean', default: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'compare_recipes',
    description: 'Compare two versions of a recipe: the JSON paths added, removed and changed, the composition similarity and per-facet similarity between them, and, when both were evaluated in this session, the creative score deltas and which blocking reasons were fixed or introduced. Use after each refinement to confirm the change helped and kept what worked.',
    inputSchema: {
      type: 'object',
      required: ['before', 'after'],
      properties: {
        before: recipeArg('The earlier version.'),
        after: recipeArg('The later version.'),
        maxPaths: { type: 'integer', minimum: 1, maximum: 500, default: 80 },
      },
      additionalProperties: false,
    },
  },
  // Delivery
  {
    name: 'publish_recipe',
    description: 'Save an accepted recipe. destination "drafts" (default) writes recipes/drafts/<id>.v5.json plus <id>.report.json (the generation report: gates, scores, nearest neighbours, review status) and needs a passing evaluate_recipe receipt for the exact content hash; it does not touch the release catalogue. "library" and "examples" additionally need humanApproved: true after a person watched the frames (ADR-0029 §7), meta.author and meta.sharing; a library recipe also needs the catalogue entry, iOS mirror and frame evidence updated in the same change, which the result lists.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: recipeArg('The full recipe JSON object to save.'),
        destination: { type: 'string', enum: ['drafts', 'library', 'examples'], default: 'drafts' },
        humanApproved: { type: 'boolean', default: false, description: 'Required true for library and examples: a person approved the rendered frames.' },
        prompt: { type: 'string', maxLength: 500, description: 'The user brief, summarised without personal data, recorded in the draft report (never in the recipe).' },
        filename: { type: 'string', description: 'Optional basename ending in .v5.json (defaults to <id>.v5.json).' },
        receiptPath: { type: 'string', description: 'Optional path to an evaluation.json or render-receipt.json from a prior session.' },
      },
      additionalProperties: false,
    },
  },
];

const VALIDATORS = new Map(TOOL_DEFINITIONS.map((t) => [t.name, compileSchema(t.inputSchema)]));

// ---------------------------------------------------------------------------------------------------------------
// Renderer host

function newestSourceMtime() {
  let newest = 0;
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const p = join(dir, entry.name);
      if (entry.isDirectory()) walk(p);
      else if (entry.name.endsWith('.swift')) newest = Math.max(newest, statSync(p).mtimeMs);
    }
  };
  const src = resolve(ROOT, 'packages/ios/Sources');
  if (existsSync(src)) walk(src);
  return newest;
}

/**
 * The HaloFXRender binary to use: HALO_RENDER_BIN, else the most recently built of the release and debug builds
 * (release renders about ten times faster). Reports whether it predates the Swift sources, because a stale host would
 * judge recipes against an engine that no longer exists.
 */
export function resolveRenderBinary({ autoBuild = true } = {}) {
  if (process.env.HALO_RENDER_BIN && existsSync(process.env.HALO_RENDER_BIN)) {
    return { ok: true, bin: process.env.HALO_RENDER_BIN, stale: false };
  }
  const builds = [resolve(ROOT, '.build/release/HaloFXRender'), resolve(ROOT, '.build/debug/HaloFXRender')]
    .filter((p) => existsSync(p))
    .map((p) => ({ p, mtime: statSync(p).mtimeMs }))
    .sort((a, b) => b.mtime - a.mtime);
  if (builds.length) {
    const sources = newestSourceMtime();
    // Prefer an up-to-date release build; otherwise the newest build, flagged when it predates the sources.
    const fresh = builds.filter((b) => b.mtime >= sources);
    const pick = fresh.find((b) => b.p.includes('/release/')) ?? fresh[0] ?? builds[0];
    return { ok: true, bin: pick.p, stale: pick.mtime < sources };
  }
  if (!autoBuild) return { ok: false, error: 'HaloFXRender binary not found. Run `swift build -c release --product HaloFXRender` on macOS.' };
  if (process.platform !== 'darwin') return { ok: false, error: 'HaloFXRender requires macOS (SwiftUI + CoreGraphics).' };
  const build = spawnSync('swift', ['build', '-c', 'release', '--product', 'HaloFXRender'], { cwd: ROOT, encoding: 'utf8', timeout: 600_000 });
  if (build.status !== 0) return { ok: false, error: `Failed to build HaloFXRender: ${(build.stderr || build.stdout || '').trim()}` };
  const built = resolve(ROOT, '.build/release/HaloFXRender');
  if (!existsSync(built)) return { ok: false, error: 'swift build succeeded but .build/release/HaloFXRender was not found.' };
  return { ok: true, bin: built, stale: false };
}

function runHaloFXRender(args) {
  const resolved = resolveRenderBinary();
  if (!resolved.ok) return { ok: false, problems: [resolved.error] };
  const proc = spawnSync(resolved.bin, args, { cwd: ROOT, encoding: 'utf8', timeout: 180_000, maxBuffer: 32 * 1024 * 1024 });
  const stdout = (proc.stdout ?? '').trim();
  const host = { bin: relative(ROOT, resolved.bin), stale: resolved.stale };
  if (stdout) {
    try {
      const parsed = JSON.parse(stdout);
      if (resolved.stale) parsed.warnings = [...(parsed.warnings ?? []), 'HaloFXRender is older than packages/ios/Sources: rebuild it (`swift build -c release --product HaloFXRender`) before trusting these results.'];
      parsed.host = host;
      return parsed;
    } catch {
      return { ok: false, problems: [`HaloFXRender returned non-JSON output: ${stdout.slice(0, 400)}`], host };
    }
  }
  return { ok: false, problems: [`HaloFXRender exited with code ${proc.status}: ${(proc.stderr ?? '').trim() || 'no output'}`], host };
}

function withTempRecipeFile(recipe, fn) {
  const dir = mkdtempSync(join(tmpdir(), 'halo-emoji-recipe-'));
  const file = join(dir, 'recipe.json');
  try {
    writeFileSync(file, JSON.stringify(recipe, null, 2) + '\n', 'utf8');
    return fn(file);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const planArgs = ({ seed = 42, variation = 0, width = 390, height = 844, intensity = 'normal' }) => [
  '--seed', String(seed), '--variation', String(variation), '--width', String(width), '--height', String(height), '--intensity', String(intensity),
];

const inspectRaw = (recipe, opts = {}) => withTempRecipeFile(recipe, (file) => runHaloFXRender(['inspect', file, ...planArgs(opts)]));

function renderRaw(recipe, { outDir, theme = 'dark', scale = 1, keyframes = 4, times, ...opts }) {
  const args = ['render', '', '--out', outDir, ...planArgs(opts), '--scale', String(scale), '--theme', theme, '--keyframes', String(keyframes)];
  if (Array.isArray(times) && times.length) args.push('--times', times.map(String).join(','));
  return withTempRecipeFile(recipe, (file) => { args[1] = file; return runHaloFXRender(args); });
}

// ---------------------------------------------------------------------------------------------------------------
// Corpus

const SOURCES = { library: 'recipes/library', examples: 'recipes/examples', drafts: 'recipes/drafts' };

function readCorpus(sources = ['library', 'examples', 'drafts']) {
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
function committedMetrics(recipe) {
  libraryEvidence ??= (() => {
    const p = resolve(ROOT, 'docs/quality/evidence/halo_emoji_v1_frame_metrics.json');
    return existsSync(p) ? JSON.parse(readFileSync(p, 'utf8')) : null;
  })();
  if (!libraryEvidence?.effects?.[recipe.id]) return null;
  return libraryEvidence.recipes?.[recipe.id] === contentHash(recipe) ? libraryEvidence.effects[recipe.id].dark : null;
}

const fingerprintCache = new Map();
function corpusFingerprints() {
  return readCorpus().map(({ source, file, recipe }) => {
    const key = `${file}:${contentHash(recipe)}`;
    if (!fingerprintCache.has(key)) fingerprintCache.set(key, fingerprintRecipe(recipe, { metrics: committedMetrics(recipe) }));
    return { id: recipe.id, source, file, fingerprint: fingerprintCache.get(key) };
  });
}

function diversityFor(recipe, fingerprint, { against = [], corpus = true, top = 3 } = {}) {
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
  if (gaps) return { note: 'None of this is available. Do not imitate it with another capability: choose a different idea, or tell the user what is missing.', gaps: catalog.gaps.map(({ id, title, type, phase, today, unlocks }) => ({ id, title, type, phase, today, unlocks })) };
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
  const schema = readJSON(version === 4 ? 'spec/recipe/v4/recipe.schema.json' : 'spec/recipe/v5/recipe.schema.json');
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

/** `[{ message, paths }]`: what a Schema 5 recipe asks for that the recorded evidence says will not play. */
function lostValues(recipe) {
  if (recipe?.schema !== 5) return [];
  const losses = new Map();
  for (const { path, message } of silentDrops(recipe, evidenceFile(), taxonomyFile())) losses.set(message, [...(losses.get(message) ?? []), path]);
  return [...losses].map(([message, paths]) => ({ message, paths }));
}

export function validateRecipeTool({ recipe, share = false }) {
  const spec = getSpec();
  const res = validateRecipe(recipe, spec);
  const problems = [...(res.problems ?? [])];
  if (res.ok && share) problems.push(...checkShareable(recipe));
  const warnings = [];
  if (recipe?.schema === 5 || recipe?.format === 'halo-emoji.recipe') {
    const text = recipe?.visual?.text;
    if (!text) {
      warnings.push('Missing `visual.text`: add topic-matched message support (`position`/`anchorY`, `delay`, `shape`, `spawn`, `hold`, `disperse`, `colors`, `additive`, `minBackdrop`) and declare `text.formation` in `requires.capabilities`.');
    } else if (text.position === undefined && text.anchorY === undefined) {
      warnings.push('Specify `visual.text.position` ("top" | "center" | "bottom") or `anchorY` (0.18–0.82) so optional messages appear in clean negative space without colliding with hero characters or peak FX.');
    }
  }
  // What the recipe asks for and the runtime is known not to play (ADR-0033), one line per kind of loss.
  for (const { message, paths } of lostValues(recipe)) {
    warnings.push(`Will not play as written: ${message} (${paths.slice(0, 3).join(', ')}${paths.length > 3 ? ` and ${paths.length - 3} more` : ''}).`);
  }
  return {
    ok: problems.length === 0,
    problems,
    warnings,
    capabilities: res.capabilities ?? [],
    playable: res.playable ?? { ios: false, web: false },
    estimatedEnd: res.estimatedEnd ?? 0,
  };
}

/** RFC 6901 pointer → tokens. */
function pointer(path) {
  if (path === '') return [];
  if (!path.startsWith('/')) throw new ToolInputError(`JSON Pointer must start with "/": \`${path}\``);
  return path.slice(1).split('/').map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~'));
}

function locate(doc, tokens, path) {
  let parent = null; let key = null; let node = doc;
  for (const t of tokens) {
    parent = node; key = t;
    if (Array.isArray(node)) {
      if (t === '-') { node = undefined; continue; }
      if (!/^\d+$/.test(t)) throw new ToolInputError(`\`${path}\`: \`${t}\` is not an array index`);
      node = node[Number(t)];
    } else if (node && typeof node === 'object') {
      node = Object.prototype.hasOwnProperty.call(node, t) ? node[t] : undefined;
    } else {
      throw new ToolInputError(`\`${path}\`: cannot descend into a ${node === null ? 'null' : typeof node} at \`${t}\``);
    }
  }
  return { parent, key, node };
}

/** Apply RFC 6902 operations to a deep copy. */
export function applyJsonPatch(document, operations) {
  let doc = structuredClone(document);
  const changed = [];
  operations.forEach((op, i) => {
    const where = `operations[${i}] (${op.op} ${op.path})`;
    const tokens = pointer(op.path);
    const get = (p) => locate(doc, pointer(p), p).node;
    const put = (toks, value, { replace = false } = {}) => {
      if (!toks.length) { doc = value; return; }
      const parentPath = toks.slice(0, -1);
      const { node: parent } = locate(doc, parentPath, op.path);
      const key = toks[toks.length - 1];
      if (Array.isArray(parent)) {
        if (key === '-') { if (replace) throw new ToolInputError(`${where}: cannot replace \`-\``); parent.push(value); return; }
        const idx = Number(key);
        if (!Number.isInteger(idx) || idx < 0 || idx > parent.length - (replace ? 1 : 0)) throw new ToolInputError(`${where}: index ${key} out of range (length ${parent.length})`);
        if (replace) parent[idx] = value; else parent.splice(idx, 0, value);
      } else if (parent && typeof parent === 'object') {
        if (replace && !Object.prototype.hasOwnProperty.call(parent, key)) throw new ToolInputError(`${where}: nothing to replace at \`${op.path}\``);
        parent[key] = value;
      } else {
        throw new ToolInputError(`${where}: parent of \`${op.path}\` does not exist; add it first`);
      }
    };
    const del = (toks, p) => {
      const { parent, key, node } = locate(doc, toks, p);
      if (node === undefined) throw new ToolInputError(`${where}: nothing to remove at \`${p}\``);
      if (Array.isArray(parent)) parent.splice(Number(key), 1); else delete parent[key];
      return node;
    };
    switch (op.op) {
      case 'add': put(tokens, structuredClone(op.value)); break;
      case 'replace': put(tokens, structuredClone(op.value), { replace: true }); break;
      case 'remove': del(tokens, op.path); break;
      case 'move': { if (op.from === undefined) throw new ToolInputError(`${where}: move needs \`from\``); const v = del(pointer(op.from), op.from); put(tokens, v); break; }
      case 'copy': { if (op.from === undefined) throw new ToolInputError(`${where}: copy needs \`from\``); const v = get(op.from); if (v === undefined) throw new ToolInputError(`${where}: nothing at \`${op.from}\``); put(tokens, structuredClone(v)); break; }
      case 'test': if (JSON.stringify(get(op.path)) !== JSON.stringify(op.value)) throw new ToolInputError(`${where}: test failed`); break;
      default: throw new ToolInputError(`${where}: unknown op`);
    }
    if (op.op !== 'test') changed.push(op.path);
  });
  return { document: doc, changed };
}

export function recipeSkeleton() {
  const { registry } = getSpec();
  return {
    format: 'halo-emoji.recipe',
    schema: 5,
    id: 'ai.draft',
    meta: { name: 'Draft', origin: 'ai', revision: 1 },
    requires: { registry: registry.registry, capabilities: [], audio: 'preferred', haptics: 'preferred', fallback: 'none' },
    characters: [],
  };
}

/** Recompute requires.capabilities from what the recipe uses (S13) and pin requires.registry to the current registry. */
export function syncRequires(recipe) {
  const { registry } = getSpec();
  const out = structuredClone(recipe);
  out.requires = { audio: 'preferred', haptics: 'preferred', fallback: 'none', ...(out.requires ?? {}), registry: registry.registry, capabilities: [] };
  const res = validateRecipe(out, getSpec());
  if (!res.capabilities) return { recipe: recipe, synced: false };
  out.requires.capabilities = res.capabilities;
  return { recipe: out, synced: true };
}

export function patchRecipeTool({ recipe, operations, syncRequires: sync = true }) {
  const base = recipe ?? recipeSkeleton();
  const before = new Set(base.requires?.capabilities ?? []);
  let { document, changed } = applyJsonPatch(base, operations);
  let synced = false;
  if (sync && document && typeof document === 'object') ({ recipe: document, synced } = syncRequires(document));
  const after = new Set(document.requires?.capabilities ?? []);
  const validation = validateRecipeTool({ recipe: document });
  return {
    ok: validation.ok,
    recipe: document,
    contentHash: validation.ok ? contentHash(document) : null,
    changedPaths: changed,
    requires: synced ? { added: [...after].filter((c) => !before.has(c)), removed: [...before].filter((c) => !after.has(c)) } : null,
    validation,
  };
}

export function hashRecipeTool({ recipe }) {
  return { contentHash: contentHash(recipe), signedManifest: signedManifest(recipe) };
}

// ---------------------------------------------------------------------------------------------------------------
// Execution and evaluation

export function inspectPlanTool({ recipe, ...opts }) {
  const ref = validateRecipeTool({ recipe });
  if (!ref.ok) return { ok: false, referenceValidation: ref, runtimePlan: null };
  const runtimePlan = inspectRaw(recipe, opts);
  return { ok: Boolean(ref.ok && runtimePlan.ok), contentHash: contentHash(recipe), referenceValidation: ref, runtimePlan };
}

const gatesFor = (recipe, metrics) => {
  const r = recipe.schema === 5 ? evaluateHaloEmojiEffect(metrics, recipe) : evaluateEffect(metrics);
  return { schema: recipe.schema, pass: r.failed.length === 0, ...r };
};

export function renderRecipeTool({ recipe, seed = 42, variation = 0, width = 390, height = 844, scale = 1, theme = 'dark', intensity = 'normal', keyframes = 4, times, outDir, includeImages = true }) {
  const ref = validateRecipeTool({ recipe });
  if (!ref.ok) return { ok: false, problems: ref.problems, playable: ref.playable };
  const hash = contentHash(recipe);
  const targetDir = outDir ? resolve(outDir) : mkdtempSync(join(tmpdir(), `halo-emoji-render-${hash.slice(7, 19)}-`));
  mkdirSync(targetDir, { recursive: true });
  const report = renderRaw(recipe, { outDir: targetDir, seed, variation, width, height, scale, theme, intensity, keyframes, times });
  if (!report.ok) return { ok: false, contentHash: hash, problems: report.problems ?? ['HaloFXRender failed'], fallback: report.fallback ?? null };
  const receipt = {
    contentHash: hash,
    id: report.id,
    schema: recipe.schema,
    seed,
    variation,
    theme,
    duration: report.duration,
    budget: report.budget,
    gates: gatesFor(recipe, report.metrics),
    keyframes: report.keyframes,
    host: report.host,
    warnings: report.warnings ?? [],
    outDir: targetDir,
    receiptPath: join(targetDir, 'render-receipt.json'),
  };
  writeFileSync(receipt.receiptPath, JSON.stringify(receipt, null, 2) + '\n', 'utf8');
  renderReceipts.set(hash, receipt);
  return { ok: true, ...receipt, includeImages };
}

export function fingerprintRecipeTool({ recipe, against = [], corpus = true, top = 3 }) {
  const fingerprint = fingerprintRecipe(recipe);
  const out = { id: recipe.id ?? null, fingerprint, diversity: diversityFor(recipe, fingerprint, { against, corpus, top }) };
  // A batch (this recipe plus its siblings) must not share habits either: interchangeable siblings fail as a set.
  if (against.length) out.batch = batchReport(recipe, fingerprint, against);
  return out;
}

function batchReport(recipe, fingerprint, against) {
  return collectionReport([
    { id: recipe.id ?? 'candidate', fingerprint },
    ...against.map((r, i) => ({ id: r?.id ?? `against[${i}]`, fingerprint: fingerprintRecipe(r) })),
  ]);
}

export function evaluateRecipeTool({ recipe, seed = 42, themes = ['dark', 'light'], keyframes = 4, determinism = 'render', against = [], outDir, includeImages = true }) {
  const validation = validateRecipeTool({ recipe });
  const hash = validation.ok ? contentHash(recipe) : null;
  const share = validation.ok ? { problems: checkShareable(recipe) } : null;
  const targetDir = outDir ? resolve(outDir) : mkdtempSync(join(tmpdir(), `halo-emoji-eval-${(hash ?? 'invalid').slice(7, 19)}-`));
  mkdirSync(targetDir, { recursive: true });

  let plan = null; let planRepeat = null; let variants = []; let renderRepeat = null;
  const renders = {}; const gates = {}; const keyframeFiles = []; const warnings = [];
  if (validation.ok) {
    plan = inspectRaw(recipe, { seed });
    if (plan.ok) {
      planRepeat = inspectRaw(recipe, { seed });
      variants = [inspectRaw(recipe, { seed: seed + 1, variation: 2 }), inspectRaw(recipe, { seed: seed + 2, variation: 2 })].filter((v) => v.ok);
      for (const theme of themes) {
        const dir = join(targetDir, theme);
        mkdirSync(dir, { recursive: true });
        const r = renderRaw(recipe, { outDir: dir, theme, seed, keyframes: theme === themes[0] ? keyframes : Math.min(2, keyframes) });
        if (!r.ok) { warnings.push(`render ${theme} failed: ${(r.problems ?? []).join('; ')}`); continue; }
        renders[theme] = r;
        gates[theme] = gatesFor(recipe, r.metrics);
        keyframeFiles.push(...(r.keyframes ?? []).map((k) => ({ ...k, theme })));
        warnings.push(...(r.warnings ?? []));
      }
      if (determinism === 'render' && renders.dark) {
        const dir = mkdtempSync(join(tmpdir(), 'halo-emoji-det-'));
        try { renderRepeat = renderRaw(recipe, { outDir: dir, theme: 'dark', seed, keyframes: 1, scale: 0.5 }); } finally { rmSync(dir, { recursive: true, force: true }); }
        if (!renderRepeat.ok) renderRepeat = null;
      }
    }
  }

  const fingerprint = validation.ok ? fingerprintRecipe(recipe, { metrics: renders.dark?.metrics ?? null }) : null;
  const diversity = fingerprint ? diversityFor(recipe, fingerprint, { against }) : null;
  const evaluation = evaluateQuality({ recipe, validation, share, plan, planRepeat, variants, renders, renderRepeat, gates, fingerprint, diversity, losses: validation.ok ? lostValues(recipe) : [] });
  const batch = fingerprint && against.length ? batchReport(recipe, fingerprint, against) : null;

  const record = {
    format: 'halo-emoji.evaluation',
    contentHash: hash,
    id: recipe?.id ?? null,
    seed,
    themes,
    renderer: plan?.host ?? null,
    accepted: evaluation.accepted,
    blocking: evaluation.blocking,
    technical: evaluation.technical,
    creative: evaluation.creative,
    diversity: evaluation.diversity,
    batch,
    archetypes: fingerprint?.archetypes ?? [],
    rendered: evaluation.rendered,
    weakest: evaluation.weakest,
    humanReview: evaluation.humanReview,
    budget: renders.dark?.budget ?? plan?.budget ?? null,
    plan: plan?.ok ? { duration: plan.duration, counts: plan.counts, characters: plan.characters, audioCues: plan.audioCues, haptics: plan.haptics, flashes: plan.flashes, shakes: plan.shakes } : null,
    warnings: [...warnings, ...validation.warnings],
  };
  const evaluationPath = join(targetDir, 'evaluation.json');
  writeFileSync(evaluationPath, JSON.stringify(record, null, 2) + '\n', 'utf8');
  if (hash) {
    evaluations.set(hash, { ...record, evaluationPath });
    if (renders.dark) {
      renderReceipts.set(hash, { contentHash: hash, id: recipe.id, schema: recipe.schema, seed, theme: 'dark', duration: renders.dark.duration, budget: renders.dark.budget, gates: gates.dark, keyframes: renders.dark.keyframes, outDir: targetDir });
    }
  }
  return {
    ok: validation.ok && Boolean(plan?.ok),
    ...record,
    validation: validation.ok ? undefined : validation,
    keyframes: keyframeFiles,
    outDir: targetDir,
    evaluationPath,
    includeImages,
  };
}

/** Changed JSON paths between two documents (leaves and whole added/removed subtrees). */
export function diffPaths(a, b, path = '', out = { added: [], removed: [], changed: [] }) {
  const isObj = (v) => v && typeof v === 'object';
  if (isObj(a) && isObj(b) && Array.isArray(a) === Array.isArray(b)) {
    const keys = new Set([...Object.keys(a), ...Object.keys(b)]);
    for (const k of keys) {
      const p = `${path}/${String(k).replace(/~/g, '~0').replace(/\//g, '~1')}`;
      if (!(k in a)) out.added.push(p);
      else if (!(k in b)) out.removed.push(p);
      else diffPaths(a[k], b[k], p, out);
    }
  } else if (JSON.stringify(a) !== JSON.stringify(b)) {
    out.changed.push(path || '/');
  }
  return out;
}

export function compareRecipesTool({ before, after, maxPaths = 80 }) {
  const diff = diffPaths(before, after);
  const cap = (list) => (list.length > maxPaths ? [...list.slice(0, maxPaths), `… ${list.length - maxPaths} more`] : list);
  const hb = validateRecipeTool({ recipe: before }).ok ? contentHash(before) : null;
  const ha = validateRecipeTool({ recipe: after }).ok ? contentHash(after) : null;
  const ea = hb ? evaluations.get(hb) : null; const eb = ha ? evaluations.get(ha) : null;
  const similarity = compareFingerprints(fingerprintRecipe(before), fingerprintRecipe(after));
  return {
    contentHash: { before: hb, after: ha },
    counts: { added: diff.added.length, removed: diff.removed.length, changed: diff.changed.length },
    added: cap(diff.added),
    removed: cap(diff.removed),
    changed: cap(diff.changed),
    similarity,
    evaluation: ea && eb ? compareEvaluations(ea, eb) : { note: 'evaluate both versions with evaluate_recipe in this session to get score deltas' },
  };
}

// ---------------------------------------------------------------------------------------------------------------
// Delivery

/** The generation report saved next to a draft: evidence, never machine paths or personal data. */
function draftReport(recipe, evaluation, prompt) {
  return {
    format: 'halo-emoji.generation-report',
    id: recipe.id,
    contentHash: evaluation.contentHash,
    prompt: prompt ?? null,
    accepted: evaluation.accepted,
    renderer: evaluation.renderer ? { bin: evaluation.renderer.bin } : null,
    seed: evaluation.seed,
    themes: evaluation.themes,
    technical: evaluation.technical.gates.map(({ id, pass, detail }) => ({ id, pass, detail })),
    creative: { mean: evaluation.creative.mean, scores: Object.fromEntries(Object.entries(evaluation.creative.dimensions).map(([k, d]) => [k, d.score])) },
    diversity: evaluation.diversity && { verdict: evaluation.diversity.verdict, maxSimilarity: evaluation.diversity.maxSimilarity, nearest: evaluation.diversity.nearest.map((n) => ({ id: n.id, composition: n.composition, shared: n.shared })) },
    archetypes: evaluation.archetypes.map((a) => a.id),
    rendered: evaluation.rendered,
    budget: evaluation.budget && { peakParticles: evaluation.budget.peakParticles, peakSoftFill: evaluation.budget.peakSoftFill },
    humanReview: { status: 'pending', required: evaluation.humanReview.required },
  };
}

export function publishRecipeTool({ recipe, humanApproved = false, destination = 'drafts', prompt, filename, receiptPath }) {
  const problems = [];
  if (!['drafts', 'library', 'examples'].includes(destination)) problems.push({ rule: 'publish', path: 'destination', message: "destination must be 'drafts', 'library' or 'examples'" });
  const curated = destination !== 'drafts';
  if (curated && humanApproved !== true) problems.push({ rule: 'publish', path: 'humanApproved', message: `humanApproved must be true before publishing to ${destination} (ADR-0029 §7)` });

  const ref = validateRecipeTool({ recipe, share: curated });
  if (!ref.ok) problems.push(...ref.problems);
  else if (!ref.playable.ios) problems.push({ rule: 'publish', path: 'requires', message: 'recipe must be playable on iOS before publishing' });

  const hash = contentHash(recipe);
  let evaluation = evaluations.get(hash) ?? null;
  let receipt = renderReceipts.get(hash) ?? null;
  if (receiptPath) {
    const abs = resolve(receiptPath);
    if (!existsSync(abs)) problems.push({ rule: 'publish', path: 'receiptPath', message: `receipt not found at ${receiptPath}` });
    else {
      try {
        const parsed = JSON.parse(readFileSync(abs, 'utf8'));
        if (parsed.contentHash !== hash) problems.push({ rule: 'publish', path: 'receiptPath', message: 'receipt is for a different content hash' });
        else if (parsed.format === 'halo-emoji.evaluation') evaluation ??= parsed;
        else receipt ??= parsed;
      } catch {
        problems.push({ rule: 'publish', path: 'receiptPath', message: `could not parse receipt at ${receiptPath}` });
      }
    }
  }
  if (!evaluation) {
    problems.push({ rule: 'publish', path: 'evaluation', message: `no evaluation for exact content hash ${hash}; call evaluate_recipe first` });
  } else if (!evaluation.accepted) {
    problems.push({ rule: 'publish', path: 'evaluation', message: `evaluation did not accept the recipe: ${evaluation.blocking.join('; ')}` });
  }
  if (!receipt && !evaluation) problems.push({ rule: 'publish', path: 'render', message: 'no render receipt for this content hash' });

  const defaultBase = `${String(recipe?.id ?? 'recipe').replace(/[^a-zA-Z0-9._-]+/g, '-')}.v5.json`;
  const chosenName = filename ? String(filename) : defaultBase;
  if (basename(chosenName) !== chosenName || chosenName.includes('..') || !chosenName.endsWith('.v5.json')) {
    problems.push({ rule: 'publish', path: 'filename', message: "filename must be a plain basename ending in '.v5.json'" });
  }
  if (recipe?.schema !== 5) problems.push({ rule: 'publish', path: 'schema', message: 'only Schema 5 recipes are published' });
  if (problems.length) return { ok: false, contentHash: hash, problems };

  const destDir = resolve(ROOT, 'recipes', destination);
  mkdirSync(destDir, { recursive: true });
  const targetPath = resolve(destDir, chosenName);
  writeFileSync(targetPath, JSON.stringify(recipe, null, 2) + '\n', 'utf8');
  const result = { ok: true, path: relative(ROOT, targetPath), contentHash: hash, accepted: evaluation.accepted, creative: evaluation.creative.mean, diversity: evaluation.diversity?.verdict ?? null };
  if (destination === 'drafts') {
    const reportPath = targetPath.replace(/\.v5\.json$/, '.report.json');
    writeFileSync(reportPath, JSON.stringify(draftReport(recipe, evaluation, prompt), null, 2) + '\n', 'utf8');
    result.reportPath = relative(ROOT, reportPath);
    result.humanReview = 'pending: watch the frames with the name hidden before promoting to library or examples';
  }
  if (destination === 'library') {
    result.followUp = [
      `add ${recipe.id} to spec/catalogue/v1.json`,
      `copy ${result.path} byte-for-byte to packages/ios/Sources/HaloFXLibrary/Resources/CatalogueV5/`,
      'record frame evidence: node tools/spec-check/bin/record-frame-metrics.mjs',
      'run npm run check before committing',
    ];
  }
  return result;
}

export function clearRenderReceiptsForTest() {
  renderReceipts.clear();
  evaluations.clear();
}

// ---------------------------------------------------------------------------------------------------------------
// Dispatch

const HANDLERS = {
  list_capabilities: listCapabilities,
  explore_capabilities: exploreCapabilities,
  get_recipe_schema: getRecipeSchema,
  list_showcase_examples: listShowcaseExamples,
  get_reference_recipe: getReferenceRecipe,
  patch_recipe: patchRecipeTool,
  validate_recipe: validateRecipeTool,
  hash_recipe: hashRecipeTool,
  inspect_plan: inspectPlanTool,
  render_recipe: renderRecipeTool,
  fingerprint_recipe: fingerprintRecipeTool,
  evaluate_recipe: evaluateRecipeTool,
  compare_recipes: compareRecipesTool,
  publish_recipe: publishRecipeTool,
};

/** Validate arguments against the tool's inputSchema, then run it. Throws ToolInputError on bad input. */
export function callTool(name, args = {}) {
  const handler = HANDLERS[name];
  if (!handler) throw new ToolInputError(`unknown tool: ${name}`);
  const validate = VALIDATORS.get(name);
  if (!validate(args ?? {})) {
    const details = validate.errors.map((e) => `${e.instancePath || '(arguments)'} ${e.message}${e.params?.additionalProperty ? ` (\`${e.params.additionalProperty}\`)` : ''}${e.params?.allowedValues ? `: ${e.params.allowedValues.join(', ')}` : ''}`);
    throw new ToolInputError(`invalid arguments for ${name}: ${details.join('; ')}`, details);
  }
  return handler(args ?? {});
}

export const isKnownTool = (name) => Object.prototype.hasOwnProperty.call(HANDLERS, name);

/** Formats a tool result into MCP content blocks, attaching PNG image blocks for render_recipe and evaluate_recipe. */
export function formatMcpContent(name, output) {
  const blocks = [{ type: 'text', text: JSON.stringify(output, null, 2) }];
  if ((name === 'render_recipe' || name === 'evaluate_recipe') && output?.ok && output.includeImages !== false && Array.isArray(output.keyframes)) {
    for (const kf of output.keyframes) {
      if (kf?.path && existsSync(kf.path)) blocks.push({ type: 'image', data: readFileSync(kf.path).toString('base64'), mimeType: 'image/png' });
    }
  }
  return blocks;
}

export { DIVERSITY };
