#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

/// Turns a plan and a moment into what a GPU draws. Shared by every backend (ADR-0040).
package enum ShapeBuilder {}
