// The one platform import HaloFXCore makes (ADR-0015, amended 2026-12-09). The core uses `CGPoint`, `CGSize`, `CGFloat` and
// `CGVector` as swift-corelibs-foundation defines them on Linux. On Apple platforms Foundation declares the same types but
// leaves their `Equatable`, `Hashable` and `.zero` to the CoreGraphics overlay, which this import brings in. No CoreGraphics
// API beyond those value types is used; `tools/spec-check` fails on any other framework import in the core.
#if canImport(CoreGraphics)
import CoreGraphics
#endif
