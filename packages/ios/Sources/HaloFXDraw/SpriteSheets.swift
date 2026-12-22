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

/// How many frames the generated textures hold. Each runtime generates the pixels itself.
package enum SpriteSheets {
    package static let puffCount = 4
    package static let flameFrames = 8

    /// Puff sprite `index` wrapped into 0..<puffCount (any integer, negative included).
    package static func puffLayer(_ index: Int) -> Int { ((index % puffCount) + puffCount) % puffCount }
}
