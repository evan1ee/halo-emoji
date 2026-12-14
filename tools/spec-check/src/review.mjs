// Blind human review (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 4): score sheets in, a pass or fail per effect out.

export const CRITERIA = ['readability', 'composition', 'motion', 'light', 'craft', 'arc', 'sensory', 'distinct'];
/** Halo Emoji 5-dimension rubric + mandatory blind recognizability (ADR-0030, Phase 8). */
export const HALO_EMOJI_CRITERIA = [
  'emoji_quality',
  'expression_quality',
  'fx_quality',
  'interaction_quality',
  'recipe_quality',
  'blind_recognizability',
];
export const RULE = { minEach: 3, minMean: 4, reviewers: 2 };

/** A blank sheet for one reviewer: one row per code, in a shuffled-by-code order, criteria left empty. */
export function blankSheet(codes, criteria = CRITERIA) {
  const header = ['code', ...criteria, 'description'].join(',');
  return [header, ...[...codes].sort().map((code) => [code, ...criteria.map(() => ''), ''].join(','))].join('\n') + '\n';
}

export const blankHaloEmojiSheet = (codes) => blankSheet(codes, HALO_EMOJI_CRITERIA);

/** Parse one filled sheet. Auto-detects Halo Emoji criteria when present; descriptions may be quoted. */
export function parseSheet(text, criteria) {
  const rows = text.trim().split(/\r?\n/).map((line) => {
    const cells = [];
    let cell = '', quoted = false;
    for (let i = 0; i < line.length; i++) {
      const ch = line[i];
      if (quoted) {
        if (ch === '"' && line[i + 1] === '"') { cell += '"'; i++; } else if (ch === '"') quoted = false; else cell += ch;
      } else if (ch === '"') quoted = true;
      else if (ch === ',') { cells.push(cell); cell = ''; } else cell += ch;
    }
    cells.push(cell);
    return cells;
  });
  const [header, ...body] = rows;
  const active = criteria ?? (header.includes('emoji_quality') ? HALO_EMOJI_CRITERIA : CRITERIA);
  const missing = ['code', ...active].filter((c) => !header.includes(c));
  if (missing.length) throw new Error(`score sheet: missing column(s) ${missing.join(', ')}`);
  const scores = {};
  for (const cells of body) {
    const row = Object.fromEntries(header.map((h, i) => [h, (cells[i] ?? '').trim()]));
    if (active.every((c) => row[c] === '')) continue; // not scored yet
    const values = {};
    for (const c of active) {
      const v = Number(row[c]);
      if (!Number.isInteger(v) || v < 1 || v > 5) throw new Error(`score sheet: ${row.code} ${c} must be 1–5, got '${row[c]}'`);
      values[c] = v;
    }
    scores[row.code] = { ...values, description: row.description ?? '' };
  }
  return scores;
}

/** Combine sheets ({reviewer: scores}) with the code key into a result per effect id. */
export function decide(key, sheets, rule = RULE, criteria) {
  const reviewers = Object.keys(sheets);
  return Object.entries(key.codes).sort(([, a], [, b]) => a.localeCompare(b)).map(([code, id]) => {
    const per = reviewers.filter((r) => sheets[r][code]).map((r) => {
      const s = sheets[r][code];
      const active = criteria ?? ('emoji_quality' in s ? HALO_EMOJI_CRITERIA : CRITERIA);
      const mean = active.reduce((sum, c) => sum + s[c], 0) / active.length;
      const low = active.filter((c) => s[c] < rule.minEach);
      return { reviewer: r, mean, low, pass: low.length === 0 && mean >= rule.minMean };
    });
    const complete = per.length >= rule.reviewers;
    return { id, code, complete, pass: complete && per.every((p) => p.pass), reviewers: per };
  });
}
