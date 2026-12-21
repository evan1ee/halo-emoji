import { HaloEmojiPlayer, validateRecipeV5Text, type RecipeValidationResult } from '@halo-fx/web';

interface ManifestRecipe {
  id: string;
  name: string;
  emoji: string;
  category: string;
  group: 'library' | 'examples' | 'drafts';
  meaning: string;
  path: string;
}

interface Manifest {
  categories: { id: string; name: string }[];
  recipes: ManifestRecipe[];
}

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

const canvas = $<HTMLCanvasElement>('stage-canvas');
const stageShell = $<HTMLDivElement>('stage-shell');
const errorOverlay = $<HTMLDivElement>('error-overlay');
const recipeListEl = $<HTMLDivElement>('recipe-list');
const searchInput = $<HTMLInputElement>('search-input');
const scrubber = $<HTMLInputElement>('scrubber');
const timeReadout = $<HTMLSpanElement>('time-readout');
const seedInput = $<HTMLInputElement>('seed-input');
const btnPlay = $<HTMLButtonElement>('btn-play');
const btnReplay = $<HTMLButtonElement>('btn-replay');
const btnPoster = $<HTMLButtonElement>('btn-poster');
const btnRandomSeed = $<HTMLButtonElement>('btn-random-seed');
const btnTheme = $<HTMLButtonElement>('btn-theme');
const chkLoop = $<HTMLInputElement>('chk-loop');
const chkMute = $<HTMLInputElement>('chk-mute');
const backendBadge = $<HTMLSpanElement>('backend-badge');
const fpsBadge = $<HTMLSpanElement>('fps-badge');
const coverageBadge = $<HTMLSpanElement>('coverage-badge');
const jsonEditor = $<HTMLTextAreaElement>('json-editor');
const btnApplyJson = $<HTMLButtonElement>('btn-apply-json');
const jsonStatus = $<HTMLSpanElement>('json-status');

let manifest: Manifest = { categories: [], recipes: [] };
let activeGroup: 'library' | 'examples' | 'drafts' | 'all' = 'library';
let activeRecipeId = '';
let stageTheme: 'dark' | 'light' = 'dark';
const recipeCache = new Map<string, Record<string, unknown>>();

const player = new HaloEmojiPlayer(canvas, {
  onTelemetry(t) {
    scrubber.max = Math.max(t.duration, 0.1).toFixed(2);
    scrubber.value = t.time.toFixed(2);
    timeReadout.textContent = `${t.time.toFixed(2)}s / ${t.duration.toFixed(2)}s`;
    btnPlay.textContent = t.playing ? '⏸ Pause' : '▶ Play';
    fpsBadge.textContent = `${t.fps} FPS · ${t.frameMs.toFixed(1)}ms`;
    $('m-backend').textContent = t.backend.toUpperCase();
    $('m-frame').textContent = `${t.frameMs.toFixed(2)} ms`;
    $('m-particles').textContent = String(t.activeParticles);
    $('m-chars').textContent = String(t.activeCharacters);
    $('m-lights').textContent = String(t.activeLights);
  },
  onEnded() {
    btnPlay.textContent = '▶ Play';
  },
});

function renderPills(containerId: string, items: string[], cls: string): void {
  const el = $(containerId);
  el.innerHTML = '';
  if (items.length === 0) {
    el.innerHTML = '<span class="muted">None</span>';
    return;
  }
  for (const item of items) {
    const span = document.createElement('span');
    span.className = `pill ${cls}`;
    span.textContent = item;
    el.appendChild(span);
  }
}

function updateInspector(recipe: Record<string, unknown>, validation: RecipeValidationResult): void {
  const meta = (recipe.meta ?? {}) as Record<string, unknown>;
  const chars = Array.isArray(recipe.characters) ? (recipe.characters as Record<string, unknown>[]) : [];
  $('detail-emoji').textContent = String(chars[0]?.emoji ?? '✨');
  $('detail-name').textContent = String(meta.name ?? recipe.id ?? 'Untitled');
  $('detail-id').textContent = `${String(recipe.id ?? '')} · schema ${String(recipe.schema ?? '?')}`;
  $('detail-summary').textContent = String(meta.summary ?? '');

  const script = player.getScript();
  $('m-audio').textContent = String(script?.audioCues.length ?? 0);

  const passes = (script?.passes ?? []).map((p) => `pass.${p.kind}`);
  if (script?.space) passes.unshift(`space.${script.space}`);
  renderPills('detail-passes', passes, '');

  const capStatus = $('cap-status');
  if (validation.ok) {
    capStatus.className = 'cap-status ok';
    capStatus.textContent = `✓ Playable on Web (${validation.capabilities.supported.length} supported, ${validation.capabilities.unsupportedOptional.length} optional skipped)`;
  } else {
    capStatus.className = 'cap-status err';
    capStatus.textContent = `✕ Refused (${validation.problems.filter((p) => p.severity === 'error').length} error(s); fallback: ${validation.capabilities.fallback ?? 'none'})`;
  }

  renderPills('cap-supported', validation.capabilities.supported, 'pill-ok');
  renderPills('cap-optional', validation.capabilities.unsupportedOptional, 'pill-warn');
  renderPills('cap-blocking', validation.capabilities.unsupportedRequired, 'pill-err');
}

function loadAndPlay(recipe: Record<string, unknown>, autoPlay = true): void {
  const seed = seedInput.value.trim() || '42';
  const result = player.loadRecipe(recipe, seed);
  jsonEditor.value = JSON.stringify(recipe, null, 2);
  updateInspector(recipe, result.validation);

  if (!result.ok) {
    errorOverlay.classList.remove('hidden');
    errorOverlay.innerHTML = `<strong>Recipe Cannot Play on Web</strong>${result.validation.problems
      .filter((p) => p.severity === 'error')
      .map((p) => `<div>• [${p.rule}] ${p.path}: ${p.message}</div>`)
      .join('')}`;
    return;
  }

  errorOverlay.classList.add('hidden');
  if (autoPlay) player.play();
}

async function selectRecipe(entry: ManifestRecipe, autoPlay = true): Promise<void> {
  activeRecipeId = entry.id;
  renderGallery();
  let recipe = recipeCache.get(entry.path);
  if (!recipe) {
    const resp = await fetch(entry.path);
    recipe = (await resp.json()) as Record<string, unknown>;
    recipeCache.set(entry.path, recipe);
  }
  loadAndPlay(recipe, autoPlay);
}

function renderGallery(): void {
  const q = searchInput.value.trim().toLowerCase();
  const filtered = manifest.recipes.filter((r) => {
    if (activeGroup !== 'all' && r.group !== activeGroup) return false;
    if (!q) return true;
    return (
      r.name.toLowerCase().includes(q) ||
      r.id.toLowerCase().includes(q) ||
      r.emoji.includes(q) ||
      r.category.toLowerCase().includes(q)
    );
  });

  recipeListEl.innerHTML = '';
  for (const r of filtered) {
    const btn = document.createElement('button');
    btn.className = `recipe-item${r.id === activeRecipeId ? ' active' : ''}`;
    btn.setAttribute('role', 'option');
    btn.setAttribute('aria-selected', String(r.id === activeRecipeId));
    btn.innerHTML = `
      <span class="em">${r.emoji}</span>
      <span class="meta">
        <div class="name">${r.name}</div>
        <div class="cat">${r.category} · ${r.group}</div>
      </span>
    `;
    btn.addEventListener('click', () => {
      void selectRecipe(r, true);
    });
    recipeListEl.appendChild(btn);
  }
}

// Wire controls
btnPlay.addEventListener('click', () => {
  if (player.isPlaying()) player.pause();
  else player.play();
});
btnReplay.addEventListener('click', () => player.replay());
stageShell.addEventListener('click', () => player.replay());
btnPoster.addEventListener('click', () => {
  const script = player.getScript();
  if (!script) return;
  player.pause();
  player.seek(script.posterTime);
});
scrubber.addEventListener('input', () => {
  player.pause();
  player.seek(Number(scrubber.value));
});
seedInput.addEventListener('change', () => {
  player.setSeed(seedInput.value.trim() || '42');
});
btnRandomSeed.addEventListener('click', () => {
  const next = Math.floor(Math.random() * 0xffffffff);
  seedInput.value = String(next);
  player.setSeed(next);
});
chkLoop.addEventListener('change', () => player.setLoop(chkLoop.checked));
chkMute.addEventListener('change', () => player.setMuted(chkMute.checked));
btnTheme.addEventListener('click', () => {
  stageTheme = stageTheme === 'dark' ? 'light' : 'dark';
  player.setTheme(stageTheme);
  btnTheme.textContent = stageTheme === 'dark' ? '☀ Light Stage' : '☾ Dark Stage';
});
searchInput.addEventListener('input', renderGallery);

document.querySelectorAll<HTMLButtonElement>('.chip').forEach((chip) => {
  chip.addEventListener('click', () => {
    document.querySelectorAll('.chip').forEach((c) => c.classList.remove('active'));
    chip.classList.add('active');
    activeGroup = (chip.dataset.group as typeof activeGroup) || 'library';
    renderGallery();
  });
});

document.querySelectorAll<HTMLButtonElement>('.tab').forEach((tab) => {
  tab.addEventListener('click', () => {
    document.querySelectorAll('.tab').forEach((t) => t.classList.remove('active'));
    document.querySelectorAll('.tab-content').forEach((c) => c.classList.remove('active'));
    tab.classList.add('active');
    $(`tab-${tab.dataset.tab}`).classList.add('active');
  });
});

btnApplyJson.addEventListener('click', () => {
  const v = validateRecipeV5Text(jsonEditor.value);
  if (!v.ok) {
    jsonStatus.textContent = v.problems.filter((p) => p.severity === 'error')[0]?.message ?? 'Invalid recipe';
    return;
  }
  jsonStatus.textContent = 'Valid Schema 5';
  loadAndPlay(JSON.parse(jsonEditor.value) as Record<string, unknown>, true);
});

// Handle DPR & responsive stage resize
const ro = new ResizeObserver((entries) => {
  for (const entry of entries) {
    const { width, height } = entry.contentRect;
    if (width > 0 && height > 0) player.resize(width, height, window.devicePixelRatio || 1);
  }
});
ro.observe(stageShell);

// Bootstrap
async function boot(): Promise<void> {
  const { backend, adapterInfo } = await player.init();
  backendBadge.textContent = `${backend.toUpperCase()} · ${adapterInfo.slice(0, 26)}`;

  const resp = await fetch('/dist/manifest.json');
  manifest = (await resp.json()) as Manifest;
  coverageBadge.textContent = `${manifest.recipes.length} / ${manifest.recipes.length} V5 Recipes`;
  renderGallery();

  const initial = manifest.recipes.find((r) => r.id === 'bomb_explosion') ?? manifest.recipes[0];
  if (initial) {
    await selectRecipe(initial, true);
  }
}

void boot();
