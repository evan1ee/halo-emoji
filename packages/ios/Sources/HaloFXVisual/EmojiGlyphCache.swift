#if canImport(CoreText) && canImport(CoreGraphics)
import CoreGraphics
import CoreText
import Foundation
import HaloFXDraw

/// High-DPI native emoji glyph rasterizer and cache for Halo Emoji (ADR-0030, Phase 2).
/// Rasterizes each unique extended grapheme cluster once via CoreText into a centered square RGBA `CGImage`
/// so native Apple Color Emoji characters scale, rotate, and squash/stretch crisply without per-frame text layout.
package final class EmojiGlyphCache: @unchecked Sendable {
    package static let shared = EmojiGlyphCache()

    /// Pixel dimension of each cached square em-box bitmap, which Canvas draws. The compositor reads `artwork(for:)` instead.
    package static let rasterPixels = 256
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()
    private nonisolated(unsafe) static let emojiFont: CTFont = CTFontCreateWithName("AppleColorEmoji" as CFString, CGFloat(rasterPixels) * GlyphArtwork.share, nil)
    private nonisolated(unsafe) static let artworkFont: CTFont = CTFontCreateWithName("AppleColorEmoji" as CFString, GlyphArtwork.pixels, nil)

    private let lock = NSLock()
    private var cache: [String: CGImage] = [:]
    private var order: [String] = []
    package static let limit = 24

    private init() {}

    /// Pre-rasterizes all unique emoji strings ahead of frame 0 so mid-show glyph swaps and overlays never stall rendering.
    package func prewarm(_ emojis: some Sequence<String>) {
        var unique = Set<String>()
        for emoji in emojis where !emoji.isEmpty {
            unique.insert(emoji)
        }
        for emoji in unique {
            _ = image(for: emoji)
        }
    }

    package func image(for emoji: String) -> CGImage? {
        lock.lock()
        if let existing = cache[emoji] {
            if order.last != emoji { order.removeAll { $0 == emoji }; order.append(emoji) }
            lock.unlock()
            return existing
        }
        lock.unlock()

        guard let rendered = Self.rasterize(emoji) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let existing = cache[emoji] { return existing }
        cache[emoji] = rendered
        order.append(emoji)
        if order.count > Self.limit { cache[order.removeFirst()] = nil }
        return rendered
    }

    /// The emoji's own picture, one to one, laid out as `GlyphArtwork` says. Not kept: the texture made from it is.
    package static func artwork(for emoji: String) -> CGImage? {
        rasterize(emoji, side: GlyphArtwork.side, font: artworkFont, box: GlyphArtwork.box, onPixels: true)
    }

    private static func rasterize(_ emoji: String) -> CGImage? {
        rasterize(emoji, side: rasterPixels, font: emojiFont, box: Double(rasterPixels), onPixels: false)
    }

    /// `box`: the character's square inside the picture, in its middle. `onPixels`: moves by less than a pixel so that the
    /// font's own picture is copied, not resampled.
    private static func rasterize(_ emoji: String, side: Int, font: CTFont, box: Double, onPixels: Bool) -> CGImage? {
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
        ctx.textPosition = onPixels ? CGPoint(x: tx.rounded(), y: ty.rounded()) : CGPoint(x: tx, y: ty)
        CTLineDraw(line, ctx)

        // Strip the static lit spark from `🧨` so unlit firecrackers on a string do not show
        // pre-ignited fire before the procedural fuse spark reaches them.
        if emoji == "🧨" {
            let s = CGFloat(box), edge = (CGFloat(side) - s) * 0.5
            ctx.saveGState()
            ctx.setBlendMode(.clear)
            let sparkRect = CGRect(
                x: edge + s * 0.56,
                y: edge + s * 0.10,
                width: s * 0.44,
                height: s * 0.48
            )
            ctx.fillEllipse(in: sparkRect)
            ctx.restoreGState()
        }

        return ctx.makeImage()
    }
}
#endif
