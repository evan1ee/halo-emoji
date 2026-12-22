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

/// The mask and depth of one thing that is drawn.
package struct SceneTag: Hashable, Sendable {
    package var mask: Int?
    package var depth: Double?

    package init(_ mask: Int?, _ depth: Double?) { (self.mask, self.depth) = (mask, depth) }
    package init(_ p: EffectScript.Particle) { self.init(p.maskIndex, p.planeDepth) }
    package init(_ c: CharacterTrack) { self.init(c.maskIndex, c.planeDepth) }
    package init(_ f: EffectScript.EmojiFragment) { self.init(f.maskIndex, f.planeDepth) }

    package static let plain = SceneTag(nil, nil)
}
