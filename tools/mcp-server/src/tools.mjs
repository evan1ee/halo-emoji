// Pure tool handlers for the Halo Emoji local MCP server (ADR-0029, ADR-0030).
// Calls tools/spec-check in-process and drives the real HaloFXRender macOS host so AI authoring
// always validates, inspects, renders, gates, and publishes against the real engine.
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join, relative, resolve } from 'node:path';
import {
  ROOT,
  checkShareable,
  contentHash,
  loadSpec,
  readJSON,
  signedManifest,
  validateRecipe,
} from '../../spec-check/src/load.mjs';
import { evaluateEffect, evaluateHaloEmojiEffect } from '../../spec-check/src/visual-gates.mjs';

let cachedSpec;
const getSpec = () => (cachedSpec ??= loadSpec());

// Session-scoped render receipts keyed by RFC 8785 contentHash so publish_recipe can verify
// that the exact recipe bytes were rendered and passed budget + visual gates (ADR-0029 §7).
const renderReceipts = new Map();

export const TOOL_DEFINITIONS = [
  {
    name: 'list_capabilities',
    description: 'List registered Halo Emoji capabilities from spec/capabilities/registry.json. Filter by kind (emoji, expression, fx, interaction-action, sound, haptic, etc.) or platform (ios, web). Excludes deprecated clip-art emblems by default.',
    inputSchema: {
      type: 'object',
      properties: {
        kind: { type: 'string', description: 'Optional capability kind filter (e.g. emoji, expression, fx, interaction-action, sound, haptic).' },
        platform: { type: 'string', enum: ['ios', 'web'], description: 'Optional platform playable filter.' },
        includeDeprecated: { type: 'boolean', description: 'Include deprecated capabilities (default false).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'get_recipe_schema',
    description: 'Return the JSON Schema for Halo Emoji recipes (schema 5 by default) or legacy Halo FX (schema 4).',
    inputSchema: {
      type: 'object',
      properties: {
        version: { type: 'integer', enum: [4, 5], default: 5 },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'validate_recipe',
    description: 'Validate a Halo Emoji recipe JSON object against Schema 5, the Capability Registry, semantic rules S1-S21 (including emoji grapheme checks, emblem ban Q4a, event DAG acyclicity), and optional wire sharing rules. Also checks that Schema 5 recipes include topic-matched `visual.text` message support (position/anchorY, delay, shape, spawn, hold, disperse, colors) and returns advisory warnings if omitted.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object', description: 'The full recipe JSON object.' },
        share: { type: 'boolean', description: 'Also enforce 32 KB wire size and attribution rules (W1/W2).' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'list_showcase_examples',
    description: 'List the validated Halo Emoji Schema 5 showcase recipes in recipes/examples/ with their ids, names, categories, and used capabilities.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
  },
  {
    name: 'hash_recipe',
    description: 'Compute the RFC 8785 canonical content hash and signed manifest for a valid recipe.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'inspect_plan',
    description: 'Validate a recipe with both the reference validator and Swift EffectRecipeReader, compile the deterministic EffectScript plan, and return character tracks, particle/audio/haptic counts, and EffectBudget checks.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object', description: 'The full recipe JSON object.' },
        seed: { type: 'integer', minimum: 0, default: 42 },
        variation: { type: 'integer', minimum: 0, maximum: 2, default: 0, description: 'Variation version to build with, as a real send does (ADR-0031): 0 bare plan, 1 energy/colour/wind, 2 adds the per-send performance. Compare seeds with 2 to see how sends differ.' },
        width: { type: 'number', minimum: 64, default: 390 },
        height: { type: 'number', minimum: 64, default: 844 },
        intensity: { type: 'string', enum: ['subtle', 'normal', 'epic'], default: 'normal' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'render_recipe',
    description: 'Render a Halo Emoji recipe through the real HaloFXRender macOS engine host, export keyframe PNGs, evaluate automated visual gates (Q1, Q2, Q4a, Q4b) and EffectBudget, and record a render receipt for gated publishing.',
    inputSchema: {
      type: 'object',
      required: ['recipe'],
      properties: {
        recipe: { type: 'object', description: 'The full recipe JSON object.' },
        seed: { type: 'integer', minimum: 0, default: 42 },
        variation: { type: 'integer', minimum: 0, maximum: 2, default: 0, description: 'Variation version to build with, as a real send does (ADR-0031): 0 bare plan, 1 energy/colour/wind, 2 adds the per-send performance. Compare seeds with 2 to see how sends differ.' },
        width: { type: 'number', minimum: 64, default: 390 },
        height: { type: 'number', minimum: 64, default: 844 },
        scale: { type: 'number', minimum: 0.5, maximum: 3, default: 1 },
        theme: { type: 'string', enum: ['dark', 'light'], default: 'dark' },
        intensity: { type: 'string', enum: ['subtle', 'normal', 'epic'], default: 'normal' },
        keyframes: { type: 'integer', minimum: 1, maximum: 12, default: 4 },
        times: { type: 'array', items: { type: 'number', minimum: 0 }, description: 'Optional explicit timestamps (seconds) for keyframe PNGs.' },
        outDir: { type: 'string', description: 'Optional output directory for rendered PNGs and report.json.' },
        includeImages: { type: 'boolean', default: true, description: 'Attach rendered keyframe PNGs as MCP image content blocks.' },
      },
      additionalProperties: false,
    },
  },
  {
    name: 'publish_recipe',
    description: 'Gated publish (ADR-0029 §7): writes a recipe to recipes/library/ (or recipes/examples/) only when humanApproved is true, both validators pass, wire/attribution rules pass, and the exact content hash has a passing render receipt (budget + visual gates).',
    inputSchema: {
      type: 'object',
      required: ['recipe', 'humanApproved'],
      properties: {
        recipe: { type: 'object', description: 'The full recipe JSON object to publish.' },
        humanApproved: { type: 'boolean', description: 'Must be true; confirms a human approved the rendered frames for publication.' },
        destination: { type: 'string', enum: ['library', 'examples'], default: 'library' },
        filename: { type: 'string', description: 'Optional basename ending in .v5.json or .v4.json (defaults to <id>.v<schema>.json).' },
        receiptPath: { type: 'string', description: 'Optional path to render-receipt.json if rendered in a prior session.' },
      },
      additionalProperties: false,
    },
  },
];

export function resolveRenderBinary({ autoBuild = true } = {}) {
  const candidates = [
    process.env.HALO_RENDER_BIN,
    resolve(ROOT, '.build/debug/HaloFXRender'),
    resolve(ROOT, '.build/release/HaloFXRender'),
  ].filter(Boolean);
  for (const bin of candidates) {
    if (existsSync(bin)) return { ok: true, bin };
  }
  if (!autoBuild) {
    return { ok: false, error: 'HaloFXRender binary not found. Run `swift build --product HaloFXRender` on macOS.' };
  }
  if (process.platform !== 'darwin') {
    return { ok: false, error: 'HaloFXRender requires macOS (SwiftUI + CoreGraphics).' };
  }
  const build = spawnSync('swift', ['build', '--product', 'HaloFXRender'], {
    cwd: ROOT,
    encoding: 'utf8',
    timeout: 180_000,
  });
  if (build.status !== 0) {
    return { ok: false, error: `Failed to build HaloFXRender: ${(build.stderr || build.stdout || '').trim()}` };
  }
  const built = resolve(ROOT, '.build/debug/HaloFXRender');
  if (!existsSync(built)) {
    return { ok: false, error: 'swift build succeeded but .build/debug/HaloFXRender was not found.' };
  }
  return { ok: true, bin: built };
}

function runHaloFXRender(args) {
  const resolved = resolveRenderBinary();
  if (!resolved.ok) return { ok: false, problems: [resolved.error] };
  const proc = spawnSync(resolved.bin, args, {
    cwd: ROOT,
    encoding: 'utf8',
    timeout: 120_000,
    maxBuffer: 16 * 1024 * 1024,
  });
  const stdout = (proc.stdout ?? '').trim();
  if (stdout) {
    try {
      return JSON.parse(stdout);
    } catch {
      return { ok: false, problems: [`HaloFXRender returned non-JSON output: ${stdout.slice(0, 400)}`] };
    }
  }
  return {
    ok: false,
    problems: [`HaloFXRender exited with code ${proc.status}: ${(proc.stderr ?? '').trim() || 'no output'}`],
  };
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

export function listCapabilities({ kind, platform, includeDeprecated = false } = {}) {
  const { registry } = getSpec();
  let items = registry.capabilities;
  if (!includeDeprecated) {
    items = items.filter((c) => !c.deprecated && !c.id.startsWith('shape.emblem'));
  }
  if (kind) items = items.filter((c) => c.kind === kind);
  if (platform) items = items.filter((c) => ['recipe', 'degraded'].includes(c.platforms?.[platform]));
  return {
    registryRevision: registry.registry,
    recipeSchema: registry.recipeSchema,
    count: items.length,
    capabilities: items.map((c) => ({
      id: c.id,
      kind: c.kind,
      summary: c.summary,
      platforms: c.platforms,
    })),
  };
}

export function getRecipeSchema({ version = 5 } = {}) {
  const path = version === 4 ? 'spec/recipe/v4/recipe.schema.json' : 'spec/recipe/v5/recipe.schema.json';
  return readJSON(path);
}

export function validateRecipeTool({ recipe, share = false }) {
  const spec = getSpec();
  const res = validateRecipe(recipe, spec);
  const problems = [...(res.problems ?? [])];
  if (res.ok && share) {
    problems.push(...checkShareable(recipe));
  }
  const warnings = [];
  if (recipe?.schema === 5 || recipe?.format === 'halo-emoji.recipe') {
    const text = recipe?.visual?.text;
    if (!text) {
      warnings.push(
        'Missing `visual.text`: add topic-matched message support (`position`/`anchorY`, `delay`, `shape`, `spawn`, `hold`, `disperse`, `colors`, `additive`, `minBackdrop`) and declare `text.formation` in `requires.capabilities`.'
      );
    } else if (text.position === undefined && text.anchorY === undefined) {
      warnings.push(
        'Specify `visual.text.position` ("top" | "center" | "bottom") or `anchorY` (0.18–0.82) so optional messages appear in clean negative space without colliding with hero characters or peak FX.'
      );
    }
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

export function listShowcaseExamples() {
  const dir = resolve(ROOT, 'recipes/examples');
  const files = readdirSync(dir).filter((f) => f.endsWith('.v5.json')).sort();
  return files.map((file) => {
    const r = readJSON(`recipes/examples/${file}`);
    return {
      file: `recipes/examples/${file}`,
      id: r.id,
      name: r.meta?.name,
      category: r.meta?.category,
      characters: (r.characters ?? []).map((c) => ({ id: c.id, emoji: c.emoji, role: c.role })),
      capabilities: r.requires?.capabilities ?? [],
    };
  });
}

export function hashRecipeTool({ recipe }) {
  return {
    contentHash: contentHash(recipe),
    signedManifest: signedManifest(recipe),
  };
}

export function inspectPlanTool({ recipe, seed = 42, variation = 0, width = 390, height = 844, intensity = 'normal' }) {
  const ref = validateRecipeTool({ recipe });
  if (!ref.ok) {
    return { ok: false, referenceValidation: ref, runtimePlan: null };
  }
  const runtimePlan = withTempRecipeFile(recipe, (file) =>
    runHaloFXRender([
      'inspect',
      file,
      '--seed', String(seed),
      '--variation', String(variation),
      '--width', String(width),
      '--height', String(height),
      '--intensity', String(intensity),
    ]),
  );
  return {
    ok: Boolean(ref.ok && runtimePlan.ok),
    contentHash: contentHash(recipe),
    referenceValidation: ref,
    runtimePlan,
  };
}

export function renderRecipeTool({
  recipe,
  seed = 42,
  variation = 0,
  width = 390,
  height = 844,
  scale = 1,
  theme = 'dark',
  intensity = 'normal',
  keyframes = 4,
  times,
  outDir,
  includeImages = true,
}) {
  const ref = validateRecipeTool({ recipe });
  if (!ref.ok) {
    return { ok: false, problems: ref.problems, playable: ref.playable };
  }

  const hash = contentHash(recipe);
  const shortHash = hash.replace(/^sha256:/, '').slice(0, 12);
  const targetDir = outDir
    ? resolve(outDir)
    : mkdtempSync(join(tmpdir(), `halo-emoji-render-${shortHash}-`));
  mkdirSync(targetDir, { recursive: true });

  const cliArgs = [
    'render',
    '', // filled with temp recipe path
    '--out', targetDir,
    '--seed', String(seed),
    '--variation', String(variation),
    '--width', String(width),
    '--height', String(height),
    '--scale', String(scale),
    '--theme', String(theme),
    '--intensity', String(intensity),
    '--keyframes', String(keyframes),
  ];
  if (Array.isArray(times) && times.length > 0) {
    cliArgs.push('--times', times.map(String).join(','));
  }

  const renderReport = withTempRecipeFile(recipe, (file) => {
    cliArgs[1] = file;
    return runHaloFXRender(cliArgs);
  });

  if (!renderReport.ok) {
    return {
      ok: false,
      contentHash: hash,
      problems: renderReport.problems ?? ['HaloFXRender failed'],
      fallback: renderReport.fallback ?? null,
    };
  }

  const gateResult = recipe.schema === 5
    ? evaluateHaloEmojiEffect(renderReport.metrics, recipe)
    : evaluateEffect(renderReport.metrics);

  const gates = {
    schema: recipe.schema,
    pass: gateResult.failed.length === 0,
    ...gateResult,
  };

  const receipt = {
    contentHash: hash,
    id: renderReport.id,
    schema: recipe.schema,
    seed,
    variation,
    theme,
    duration: renderReport.duration,
    budget: renderReport.budget,
    gates,
    keyframes: renderReport.keyframes,
    outDir: targetDir,
    receiptPath: join(targetDir, 'render-receipt.json'),
  };

  writeFileSync(receipt.receiptPath, JSON.stringify(receipt, null, 2) + '\n', 'utf8');
  renderReceipts.set(hash, receipt);

  return {
    ok: true,
    ...receipt,
    includeImages,
  };
}

export function publishRecipeTool({
  recipe,
  humanApproved,
  destination = 'library',
  filename,
  receiptPath,
}) {
  const problems = [];
  if (humanApproved !== true) {
    problems.push({ rule: 'publish', path: 'humanApproved', message: 'humanApproved must be true before publishing a recipe (ADR-0029 §7)' });
  }

  const ref = validateRecipeTool({ recipe, share: true });
  if (!ref.ok) {
    problems.push(...ref.problems);
  } else if (!ref.playable.ios) {
    problems.push({ rule: 'publish', path: 'requires', message: 'recipe must be playable on iOS before publishing' });
  }

  const hash = contentHash(recipe);
  let receipt = renderReceipts.get(hash) ?? null;
  if (!receipt && receiptPath) {
    const absReceipt = resolve(receiptPath);
    if (existsSync(absReceipt)) {
      try {
        const parsed = JSON.parse(readFileSync(absReceipt, 'utf8'));
        if (parsed.contentHash === hash) receipt = parsed;
      } catch {
        problems.push({ rule: 'publish', path: 'receiptPath', message: `could not parse render receipt at ${receiptPath}` });
      }
    } else {
      problems.push({ rule: 'publish', path: 'receiptPath', message: `render receipt not found at ${receiptPath}` });
    }
  }

  if (!receipt) {
    problems.push({
      rule: 'publish',
      path: 'render',
      message: `no render receipt found for exact content hash ${hash}; call render_recipe first`,
    });
  } else {
    if (!receipt.budget?.pass) {
      problems.push({
        rule: 'publish',
        path: 'budget',
        message: `budget check failed: ${(receipt.budget?.violations ?? ['over budget']).join('; ')}`,
      });
    }
    if (!receipt.gates?.pass) {
      problems.push({
        rule: 'publish',
        path: 'gates',
        message: `automated visual gates failed: ${(receipt.gates?.failed ?? []).join(', ')}`,
      });
    }
  }

  if (!['library', 'examples'].includes(destination)) {
    problems.push({ rule: 'publish', path: 'destination', message: `destination must be 'library' or 'examples'` });
  }

  const schemaVersion = recipe?.schema === 4 ? 4 : 5;
  const defaultBase = `${String(recipe?.id ?? 'recipe').replace(/[^a-zA-Z0-9._-]+/g, '-')}.v${schemaVersion}.json`;
  const chosenName = filename ? String(filename) : defaultBase;
  const expectedSuffix = `.v${schemaVersion}.json`;
  if (basename(chosenName) !== chosenName || chosenName.includes('..') || !chosenName.endsWith(expectedSuffix)) {
    problems.push({
      rule: 'publish',
      path: 'filename',
      message: `filename must be a plain basename ending in '${expectedSuffix}'`,
    });
  }

  if (problems.length > 0) {
    return { ok: false, contentHash: hash, problems };
  }

  const destDir = resolve(ROOT, 'recipes', destination);
  mkdirSync(destDir, { recursive: true });
  const targetPath = resolve(destDir, chosenName);
  writeFileSync(targetPath, JSON.stringify(recipe, null, 2) + '\n', 'utf8');

  return {
    ok: true,
    path: relative(ROOT, targetPath),
    contentHash: hash,
    gates: receipt.gates,
    budget: receipt.budget,
  };
}

export function clearRenderReceiptsForTest() {
  renderReceipts.clear();
}

export function callTool(name, args = {}) {
  switch (name) {
    case 'list_capabilities': return listCapabilities(args);
    case 'get_recipe_schema': return getRecipeSchema(args);
    case 'validate_recipe': return validateRecipeTool(args);
    case 'list_showcase_examples': return listShowcaseExamples();
    case 'hash_recipe': return hashRecipeTool(args);
    case 'inspect_plan': return inspectPlanTool(args);
    case 'render_recipe': return renderRecipeTool(args);
    case 'publish_recipe': return publishRecipeTool(args);
    default: throw new Error(`unknown tool: ${name}`);
  }
}

/** Formats a tool result into MCP content blocks, attaching PNG image blocks for render_recipe. */
export function formatMcpContent(name, output) {
  const blocks = [{ type: 'text', text: JSON.stringify(output, null, 2) }];
  if (name === 'render_recipe' && output?.ok && output.includeImages !== false && Array.isArray(output.keyframes)) {
    for (const kf of output.keyframes) {
      if (kf?.path && existsSync(kf.path)) {
        const data = readFileSync(kf.path).toString('base64');
        blocks.push({ type: 'image', data, mimeType: 'image/png' });
      }
    }
  }
  return blocks;
}
