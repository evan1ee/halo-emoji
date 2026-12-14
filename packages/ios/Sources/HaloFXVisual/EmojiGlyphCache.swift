#if canImport(CoreText) && canImport(CoreGraphics)
import CoreGraphics
import CoreText
import Foundation

/// High-DPI native emoji glyph rasterizer and cache for Halo Emoji (ADR-0030, Phase 2).
/// Rasterizes each unique extended grapheme cluster once via CoreText into a centered square RGBA `CGImage`
/// so native Apple Color Emoji characters scale, rotate, and squash/stretch crisply without per-frame text layout.
package final class EmojiGlyphCache: @unchecked Sendable {
    package static let shared = EmojiGlyphCache()

    /// Pixel dimension of each cached square em-box bitmap (256 px supports crisp 3x display up to ~85 pt and smooth upscale).
    package static let rasterPixels = 256
    private let lock = NSLock()
    private var cache: [String: CGImage] = [:]

    private init() {}

    package func image(for emoji: String) -> CGImage? {
        lock.lock()
        if let existing = cache[emoji] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        guard let rendered = Self.rasterize(emoji) else { return nil }
        lock.lock()
        cache[emoji] = rendered
        lock.unlock()
        return rendered
    }

    private static func rasterize(_ emoji: String) -> CGImage? {
        let side = rasterPixels
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: side, height: side))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let fontSize = CGFloat(side) * 0.78
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, fontSize, nil)
        let attrs: [CFString: Any] = [kCTFontAttributeName: font]
        guard let attrString = CFAttributedStringCreate(kCFAllocatorDefault, emoji as CFString, attrs as CFDictionary) else {
            return nil
        }
        let line = CTLineCreateWithAttributedString(attrString)
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds, .useOpticalBounds])
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        // Center optical bounds inside the square em-box.
        let tx = (CGFloat(side) - bounds.width) * 0.5 - bounds.origin.x
        let ty = (CGFloat(side) - bounds.height) * 0.5 - bounds.origin.y
        ctx.textPosition = CGPoint(x: tx, y: ty)
        CTLineDraw(line, ctx)
        return ctx.makeImage()
    }
}
#endif
