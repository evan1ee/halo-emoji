// ADR-0015 item 6: the portable Swift modules import only what builds on Linux. A source file there may import Foundation
// and the portable modules it depends on; `CoreGraphics` only behind `#if canImport(CoreGraphics)` (on Apple platforms
// Foundation's CGPoint/CGSize take their Equatable and `.zero` from that overlay; on Linux Foundation defines them).

/** The modules each portable target may import, besides Foundation. */
export const PORTABLE = {
  HaloFXCore: [],
  HaloFXLibrary: ['HaloFXCore'],
  HaloFXArchive: ['HaloFXCore', 'HaloFXLibrary'],
};

/** Problems in one Swift source of portable module `module` (empty when it is portable). */
export function checkPortableSource(module, text) {
  const allowed = new Set(['Foundation', ...(PORTABLE[module] ?? [])]);
  const problems = [];
  const guards = [];
  text.split('\n').forEach((line, index) => {
    const directive = line.match(/^\s*#(if|elseif|else|endif)\b(.*)$/);
    if (directive) {
      if (directive[1] === 'if') guards.push(directive[2].trim());
      else if (directive[1] === 'endif') guards.pop();
      else guards[guards.length - 1] = `!${directive[1]}`;
      return;
    }
    const m = line.match(/^\s*(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([\w]+)/);
    if (!m) return;
    const name = m[1];
    if (allowed.has(name)) return;
    if (name === 'CoreGraphics' && guards.length && guards[guards.length - 1] === 'canImport(CoreGraphics)') return;
    problems.push(`line ${index + 1}: imports ${name}${name === 'CoreGraphics' ? ' outside `#if canImport(CoreGraphics)`' : ''}`);
  });
  return problems;
}
