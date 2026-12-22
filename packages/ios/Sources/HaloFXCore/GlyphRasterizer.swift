#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Draws a message into an 8-bit alpha bitmap for element-formed text (Style A). The planner samples the bitmap; the
/// platform draws it, so the core stays free of font engines ([ADR-0015](docs/decisions/ADR-0015-platform-independent-core.md)).
///
/// Contract: return `width × height` bytes, row 0 the top of the text, lit glyph pixels above 130 on a black background;
/// `nil` when the text cannot be drawn (the show then forms no text). The same text and size must give the same bytes:
/// the bitmap feeds the plan, and plans are deterministic.
package protocol GlyphRasterizer: Sendable {
    func rasterize(_ text: String, width: Int, height: Int, maxLines: Int) -> [UInt8]?
}
