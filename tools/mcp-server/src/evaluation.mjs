// Plan inspection, rendering, fingerprinting, multi-theme evaluation, and gated recipe publishing.
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, join, relative, resolve } from "node:path";
import { ROOT, checkShareable, contentHash, validateRecipe } from "../../spec-check/src/load.mjs";
import { collectionReport, fingerprintRecipe } from "../../spec-check/src/fingerprint.mjs";
import { compareEvaluations, evaluateQuality } from "../../spec-check/src/creative-quality.mjs";
import { ToolInputError, getSpec } from "./definitions.mjs";
import { evaluations, gatesFor, inspectRaw, renderRaw, renderReceipts } from "./render-host.mjs";
import { lostValues, validateRecipeTool } from "./authoring.mjs";
import { diversityFor, getReferenceRecipe, referenceFor } from "./discovery.mjs";

export function inspectPlanTool({ recipe, ...opts }) {
  const ref = validateRecipeTool({ recipe });
  if (!ref.ok) return { ok: false, referenceValidation: ref, runtimePlan: null };
  const runtimePlan = inspectRaw(recipe, opts);
  return { ok: Boolean(ref.ok && runtimePlan.ok), contentHash: contentHash(recipe), referenceValidation: ref, runtimePlan };
}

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

export function evaluateRecipeTool({ recipe, seed = 42, themes = ['dark', 'light'], keyframes = 4, determinism = 'render', against = [], staging = 'full', strip = 12, reference = 'auto', outDir, includeImages = true }) {
  const validation = validateRecipeTool({ recipe });
  const hash = validation.ok ? contentHash(recipe) : null;
  const share = validation.ok ? { problems: checkShareable(recipe) } : null;
  const targetDir = outDir ? resolve(outDir) : mkdtempSync(join(tmpdir(), `halo-emoji-eval-${(hash ?? 'invalid').slice(7, 19)}-`));
  mkdirSync(targetDir, { recursive: true });

  let plan = null; let planRepeat = null; let variants = []; let renderRepeat = null;
  const strips = []; const renders = {}; const gates = {}; const keyframeFiles = []; const warnings = [];
  if (validation.ok) {
    plan = inspectRaw(recipe, { seed });
    if (plan.ok) {
      planRepeat = inspectRaw(recipe, { seed });
      variants = [inspectRaw(recipe, { seed: seed + 1, variation: 2 }), inspectRaw(recipe, { seed: seed + 2, variation: 2 })].filter((v) => v.ok);
      for (const theme of themes) {
        const dir = join(targetDir, theme);
        mkdirSync(dir, { recursive: true });
        const r = renderRaw(recipe, { outDir: dir, theme, seed, keyframes: theme === themes[0] ? keyframes : Math.min(2, keyframes), strip });
        if (!r.ok) { warnings.push(`render ${theme} failed: ${(r.problems ?? []).join('; ')}`); continue; }
        renders[theme] = r;
        gates[theme] = gatesFor(recipe, r.metrics);
        if (r.strip) strips.push({ label: `${recipe.id} on a ${theme} page`, theme, ...r.strip });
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
  // The catalogue recipe to look at beside this one: quality is judged by comparison, not from memory.
  const referenceId = reference === 'none' || !strip || !fingerprint ? null : reference === 'auto' ? referenceFor(recipe, fingerprint) : reference;
  if (referenceId) {
    const dir = join(targetDir, 'reference');
    mkdirSync(dir, { recursive: true });
    const r = renderRaw(getReferenceRecipe({ id: referenceId }).recipe, { outDir: dir, seed, keyframes: 1, strip });
    if (r.strip) strips.push({ label: `REFERENCE for finish, not for ideas: ${referenceId}`, reference: referenceId, theme: 'dark', ...r.strip });
    else warnings.push(`reference ${referenceId} did not render`);
  }
  const evaluation = evaluateQuality({ staging, recipe, validation, share, plan, planRepeat, variants, renders, renderRepeat, gates, fingerprint, diversity, losses: validation.ok ? lostValues(recipe) : [] });
  const batch = fingerprint && against.length ? batchReport(recipe, fingerprint, against) : null;

  const record = {
    format: 'halo-emoji.evaluation',
    contentHash: hash,
    id: recipe?.id ?? null,
    seed,
    themes,
    renderer: plan?.host ?? null,
    accepted: evaluation.accepted,
    staging,
    blocking: evaluation.blocking,
    technical: evaluation.technical,
    creative: evaluation.creative,
    diversity: evaluation.diversity,
    batch,
    archetypes: fingerprint?.archetypes ?? [],
    rendered: evaluation.rendered,
    imageQuality: evaluation.imageQuality,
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
    strips,
    outDir: targetDir,
    evaluationPath,
    includeImages,
  };
}


function draftReport(recipe, evaluation, prompt) {
  return {
    format: 'halo-emoji.generation-report',
    id: recipe.id,
    contentHash: evaluation.contentHash,
    prompt: prompt ?? null,
    accepted: evaluation.accepted,
    ...(evaluation.staging === 'quiet' ? { staging: 'quiet' } : {}),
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
