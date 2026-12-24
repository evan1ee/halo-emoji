// Node-side parity check between spec/capabilities/registry.json and Swift HaloFXCore vocabulary (AGENTS.md #1, #8).
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const extractRawStrings = (swiftSource, enumName) => {
  const start = swiftSource.indexOf(`enum ${enumName}`);
  if (start === -1) return [];
  const end = swiftSource.indexOf('\n}', start);
  const block = end === -1 ? swiftSource.slice(start) : swiftSource.slice(start, end);
  return [...block.matchAll(/case\s+\w+\s*=\s*"([^"]+)"/g)].map((m) => m[1]);
};

/** Verify Swift registryRevision and Schema 5 enum cases match spec/capabilities/registry.json. */
export function checkRegistrySwiftSync(root, registry) {
  const problems = [];
  const capIds = new Set(registry.capabilities.map((c) => c.id));

  // 1. EffectCapabilities.registryRevision in EffectRecipeReader.swift
  const reader = readFileSync(join(root, 'packages/ios/Sources/HaloFXCore/EffectRecipeReader.swift'), 'utf8');
  const revMatch = reader.match(/static\s+let\s+registryRevision\s*=\s*(\d+)/);
  if (!revMatch) problems.push('EffectRecipeReader.swift: missing EffectCapabilities.registryRevision');
  else if (Number(revMatch[1]) !== registry.registry) {
    problems.push(`EffectCapabilities.registryRevision (${revMatch[1]}) !== registry.json (${registry.registry})`);
  }

  // 2. Schema 5 Swift enums <-> registry.json (bidirectional)
  const checks = [
    { file: 'packages/ios/Sources/HaloFXCore/ExpressionLibrary.swift', enumName: 'ExpressionKind', kind: 'expression' },
    { file: 'packages/ios/Sources/HaloFXCore/FXLibrary.swift', enumName: 'FXKind', kind: 'fx' },
    { file: 'packages/ios/Sources/HaloFXCore/InteractionLibrary.swift', enumName: 'InteractionActionKind', kind: 'interaction-action' },
  ];
  for (const { file, enumName, kind } of checks) {
    const src = readFileSync(join(root, file), 'utf8');
    const swiftIds = new Set(extractRawStrings(src, enumName));
    const regIds = new Set(registry.capabilities.filter((c) => c.kind === kind).map((c) => c.id));
    for (const id of swiftIds) {
      if (!capIds.has(id)) problems.push(`${enumName}: \`${id}\` missing from spec/capabilities/registry.json`);
    }
    for (const id of regIds) {
      if (!swiftIds.has(id)) problems.push(`registry.json (${kind}): \`${id}\` missing from Swift ${enumName}`);
    }
  }

  // 3. Every Schema 5 capability (emoji, expression, fx, interaction-action) must have a matching Web column entry in platforms/web.json.
  const webOverlay = JSON.parse(readFileSync(join(root, 'spec/capabilities/platforms/web.json'), 'utf8'));
  const webMap = webOverlay.capabilities ?? webOverlay;
  for (const cap of registry.capabilities) {
    if (['emoji', 'expression', 'fx', 'interaction-action'].includes(cap.kind) && !(cap.id in webMap)) {
      problems.push(`platforms/web.json: missing Web status entry for \`${cap.id}\``);
    }
  }

  // 3b. The Web column says `recipe` for exactly what was measured to play there as on iOS.
  const measured = JSON.parse(readFileSync(join(root, 'packages/web/player/compare/capabilities.json'), 'utf8')).results;
  for (const id of new Set([...Object.keys(webMap), ...Object.keys(measured)])) {
    if ((webMap[id]?.status === 'recipe') !== Boolean(measured[id]?.plays)) {
      problems.push(`platforms/web.json: \`${id}\` does not match packages/web/player/compare/capabilities.json; run node packages/web/player/compare/capabilities.mjs`);
    }
  }

  // 4. Every capability ID listed in FXLibrary.swift requiredPrimitives must exist in registry.json.
  const fxSrc = readFileSync(join(root, 'packages/ios/Sources/HaloFXCore/FXLibrary.swift'), 'utf8');
  const reqIdx = fxSrc.indexOf('var requiredPrimitives');
  if (reqIdx !== -1) {
    const reqEnd = fxSrc.indexOf('\n    }', reqIdx);
    const reqBlock = reqEnd === -1 ? fxSrc.slice(reqIdx) : fxSrc.slice(reqIdx, reqEnd);
    for (const m of reqBlock.matchAll(/"([a-z0-9]+(?:\.[a-zA-Z0-9-]+)+)"/g)) {
      if (!capIds.has(m[1])) problems.push(`FXLibrary.requiredPrimitives: unknown capability \`${m[1]}\``);
    }
  }

  // 5. Every evidence path in registry.json must name an existing file in this repository.
  for (const cap of registry.capabilities) {
    for (const ev of cap.evidence ?? []) {
      if (!existsSync(join(root, ev))) {
        problems.push(`registry.json (${cap.id}): missing evidence path \`${ev}\``);
      }
    }
  }

  return problems;
}
