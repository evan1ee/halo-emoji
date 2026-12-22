import { test } from 'node:test';
import assert from 'node:assert/strict';
import { checkPortableSource } from '../src/portability.mjs';

test('Foundation and declared portable dependencies are allowed', () => {
  assert.deepEqual(checkPortableSource('HaloFXLibrary', 'import Foundation\nimport HaloFXCore\n'), []);
});

test('a platform framework is refused', () => {
  for (const name of ['SwiftUI', 'UIKit', 'Metal', 'AVFoundation', 'CoreHaptics', 'CoreText', 'QuartzCore']) {
    assert.equal(checkPortableSource('HaloFXCore', `import Foundation\nimport ${name}\n`).length, 1, name);
  }
});

test('a portable module may not import a module it does not depend on', () => {
  assert.equal(checkPortableSource('HaloFXCore', 'import HaloFXLibrary\n').length, 1);
  assert.equal(checkPortableSource('HaloFXLibrary', 'import HaloFXRuntime\n').length, 1);
});

test('CoreGraphics only behind canImport(CoreGraphics)', () => {
  assert.equal(checkPortableSource('HaloFXCore', 'import CoreGraphics\n').length, 1);
  assert.deepEqual(checkPortableSource('HaloFXCore', '#if canImport(CoreGraphics)\nimport CoreGraphics\n#endif\n'), []);
  assert.equal(checkPortableSource('HaloFXCore', '#if canImport(CoreGraphics)\n#else\nimport CoreGraphics\n#endif\n').length, 1);
  assert.equal(checkPortableSource('HaloFXCore', '#if os(iOS)\nimport CoreGraphics\n#endif\n').length, 1);
});

test('attributed and scoped imports are checked by module', () => {
  assert.equal(checkPortableSource('HaloFXCore', '@preconcurrency import AVFoundation\n').length, 1);
  assert.equal(checkPortableSource('HaloFXCore', 'import struct SwiftUI.Color\n').length, 1);
  assert.deepEqual(checkPortableSource('HaloFXCore', '@testable import Foundation\n'), []);
});

test('WebAssembly modules only behind os(WASI) (ADR-0040)', () => {
  for (const name of ['FoundationEssentials', 'WASILibc']) {
    assert.equal(checkPortableSource('HaloFXCore', `import ${name}\n`).length, 1, name);
    assert.deepEqual(checkPortableSource('HaloFXCore', `#if os(WASI)\nimport ${name}\n#else\nimport Foundation\n#endif\n`), []);
    assert.equal(checkPortableSource('HaloFXCore', `#if os(WASI)\n#else\nimport ${name}\n#endif\n`).length, 1, name);
  }
});
