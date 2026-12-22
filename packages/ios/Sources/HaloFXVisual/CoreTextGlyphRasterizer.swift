import CoreGraphics
import HaloFXCore
import HaloFXDraw
import CoreText
import Foundation

/// The Apple `GlyphRasterizer`: the system font, regular weight, centred lines wrapped by CoreText. Runtime code; it moves to
/// the iOS runtime when `HaloFXCore` is split off (MIGRATION_PLAN §4.1).
package struct CoreTextGlyphRasterizer: GlyphRasterizer {
    package func rasterize(_ text: String, width bitmapWidth: Int, height bitmapHeight: Int, maxLines: Int) -> [UInt8]? {
        let bytesPerRow = bitmapWidth
        var pixels = [UInt8](repeating: 0, count: bitmapWidth * bitmapHeight)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.linearGray) ?? Optional(CGColorSpaceCreateDeviceGray()),
              let context = pixels.withUnsafeMutableBytes({ buffer -> CGContext? in
                  guard let base = buffer.baseAddress else { return nil }
                  return CGContext(
                      data: base,
                      width: bitmapWidth,
                      height: bitmapHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.none.rawValue
                  )
              })
        else { return nil }

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: bitmapWidth, height: bitmapHeight))
        context.setAllowsAntialiasing(true)
        context.setShouldSmoothFonts(false)

        let maxTextWidth = Double(bitmapWidth) - 28
        let maxTextHeight = Double(bitmapHeight) - 24
        let charCount = text.count
        var fontSize: Double = charCount <= 5 ? 78 : charCount <= 12 ? 58 : charCount <= 20 ? 46 : 38
        var lines: [CTLine] = []
        var lineHeight: Double = fontSize * 1.24

        while fontSize >= 22 {
            // Regular weight (never bold) + slight positive tracking so letter counters and CJK strokes stay wide open.
            let font = CTFontCreateUIFontForLanguage(.system, CGFloat(fontSize), nil)
                ?? CTFontCreateWithName("Helvetica" as CFString, CGFloat(fontSize), nil)  // l10n:exempt: fallback PostScript font name
            let tracking = NSNumber(value: max(1.8, fontSize * 0.06))
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTKernAttributeName: tracking,
                kCTForegroundColorAttributeName: CGColor(gray: 1, alpha: 1),
            ]
            let attributed = NSAttributedString(string: text, attributes: attrs as [NSAttributedString.Key: Any])
            let wrapped = Self.wrapLines(attributed: attributed, maxWidth: maxTextWidth, maxLines: maxLines)
            let widest = wrapped.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0
            lineHeight = fontSize * 1.24
            let totalHeight = Double(wrapped.count) * lineHeight
            lines = wrapped
            if widest <= maxTextWidth, totalHeight <= maxTextHeight {
                break
            }
            fontSize -= 3
        }

        guard !lines.isEmpty else { return nil }

        // CoreGraphics origin is bottom-left; draw line 0 near the top so bitmap row 0 is the top of the text.
        let totalBlockHeight = Double(lines.count) * lineHeight
        let topBaseline = Double(bitmapHeight) * 0.5 + totalBlockHeight * 0.5 - lineHeight * 0.78

        context.textMatrix = .identity
        for (index, line) in lines.enumerated() {
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let x = (Double(bitmapWidth) - lineWidth) * 0.5
            let y = topBaseline - Double(index) * lineHeight
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        return pixels
    }

    private static func wrapLines(attributed: NSAttributedString, maxWidth: Double, maxLines: Int) -> [CTLine] {
        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        let totalLength = attributed.length
        var start = 0
        var result: [CTLine] = []
        while start < totalLength, result.count < maxLines {
            let count = CTTypesetterSuggestLineBreak(typesetter, start, maxWidth)
            guard count > 0 else { break }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
            result.append(line)
            start += count
        }
        return result
    }

    /// The memberwise initializer, at `package` access (a synthesized one is never more than `internal`).
    package init(
    ) {
    }
}
