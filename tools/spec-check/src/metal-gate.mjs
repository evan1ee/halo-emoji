// M6 device timing gate (docs/rendering/METAL_RENDERING.md). A run is one physical-device execution of
// EffectMetalTimingTests; a `platform-gpuFamily` pair passes when it has at least one non-simulator run and every effect
// in every such run passes (Metal path frame cost at or under Canvas, GPU time within the 60 FPS budget).

/** @returns {{ passed: string[], failed: string[], ignored: number }} */
export function evaluateMetalGate(evidence) {
  const byKey = new Map();
  let ignored = 0;
  for (const run of evidence.runs ?? []) {
    if (run.simulator || !run.platform || !Number.isInteger(run.gpuFamily) || !(run.effects?.length >= 20)) { ignored += 1; continue; }
    const key = `${run.platform}-${run.gpuFamily}`;
    const ok = run.effects.every((e) => e.passes === true);
    byKey.set(key, (byKey.get(key) ?? true) && ok);
  }
  const passed = [...byKey].filter(([, ok]) => ok).map(([k]) => k).sort();
  const failed = [...byKey].filter(([, ok]) => !ok).map(([k]) => k).sort();
  return { passed, failed, ignored };
}

/** The pairs `EffectMetalGate.passed` lists in the Swift source. */
export function swiftGatePairs(source) {
  const match = source.match(/static let passed: Set<String> = \[([^\]]*)\]/);
  if (!match) return null;
  return [...match[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]).sort();
}
