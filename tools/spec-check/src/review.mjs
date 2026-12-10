// Blind human review (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 4): score sheets in, a pass or fail per effect out.

export const CRITERIA = ['readability', 'composition', 'motion', 'light', 'craft', 'arc', 'sensory', 'distinct'];
export const RULE = { minEach: 3, minMean: 4, reviewers: 2 };

/** A blank sheet for one reviewer: one row per code, in a shuffled-by-code order, criteria left empty. */
export function blankSheet(codes) {
  const header = ['code', ...CRITERIA, 'description'].join(',');
  return [header, ...[...codes].sort().map((code) => [code, ...CRITERIA.map(() => ''), ''].join(','))].join('\n') + '\n';
}

/** Parse one filled sheet. Descriptions may be quoted and contain commas. */
export function parseSheet(text) {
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
  const missing = ['code', ...CRITERIA].filter((c) => !header.includes(c));
  if (missing.length) throw new Error(`score sheet: missing column(s) ${missing.join(', ')}`);
  const scores = {};
  for (const cells of body) {
    const row = Object.fromEntries(header.map((h, i) => [h, (cells[i] ?? '').trim()]));
    if (CRITERIA.every((c) => row[c] === '')) continue; // not scored yet
    const values = {};
    for (const c of CRITERIA) {
      const v = Number(row[c]);
      if (!Number.isInteger(v) || v < 1 || v > 5) throw new Error(`score sheet: ${row.code} ${c} must be 1–5, got '${row[c]}'`);
      values[c] = v;
    }
    scores[row.code] = { ...values, description: row.description ?? '' };
  }
  return scores;
}

/** Combine sheets ({reviewer: scores}) with the code key into a result per effect id. */
export function decide(key, sheets, rule = RULE) {
  const reviewers = Object.keys(sheets);
  return Object.entries(key.codes).sort(([, a], [, b]) => a.localeCompare(b)).map(([code, id]) => {
    const per = reviewers.filter((r) => sheets[r][code]).map((r) => {
      const s = sheets[r][code];
      const mean = CRITERIA.reduce((sum, c) => sum + s[c], 0) / CRITERIA.length;
      const low = CRITERIA.filter((c) => s[c] < rule.minEach);
      return { reviewer: r, mean, low, pass: low.length === 0 && mean >= rule.minMean };
    });
    const complete = per.length >= rule.reviewers;
    return { id, code, complete, pass: complete && per.every((p) => p.pass), reviewers: per };
  });
}
