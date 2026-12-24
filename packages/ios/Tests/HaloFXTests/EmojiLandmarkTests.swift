#if canImport(CoreGraphics) && os(macOS)
import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXVisual
import Testing

/// ADR-0047: the outlines in `spec/emoji/landmarks.json` are where this system's font draws them. `HALO_WRITE_LANDMARKS=1` measures
/// them again (then `npm run catalog`).
@Suite("Emoji landmarks")
struct EmojiLandmarkTests {
    private static let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../spec/emoji/landmarks.json").standardized

    private static func groups(_ json: [String: Any], _ key: String) -> [String: [Int]] {
        var out: [String: [Int]] = [:]
        for (numbers, emoji) in json[key] as? [String: String] ?? [:] {
            for one in emoji.split(separator: " ") { out[String(one)] = numbers.split(separator: " ").compactMap { Int($0) } }
        }
        return out
    }

    /// The edges of the opaque artwork, in hundredths of the square.
    private static func outline(_ emoji: String) -> [Int]? {
        guard let image = EmojiGlyphCache.shared.image(for: emoji), let data = image.dataProvider?.data as Data? else { return nil }
        let w = image.width, h = image.height, row = image.bytesPerRow
        var (left, top, right, bottom) = (w, h, 0, 0)
        data.withUnsafeBytes { bytes in
            for y in 0..<h { for x in 0..<w where bytes[y * row + x * 4 + 3] > 100 { (left, top, right, bottom) = (min(left, x), min(top, y), max(right, x + 1), max(bottom, y + 1)) } }
        }
        return [left * 100, top * 100, right * 100, bottom * 100].map { Int((Double($0) / Double(w)).rounded()) }
    }

    @Test("the recorded outlines are the font's")
    func outlines() throws {
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: Self.url)) as? [String: Any])
        let recorded = Self.groups(json, "outlines")
        if ProcessInfo.processInfo.environment["HALO_WRITE_LANDMARKS"] == "1" {
            var groups: [[Int]: [String]] = [:]
            for emoji in recorded.keys.sorted() { if let box = Self.outline(emoji) { groups[box, default: []].append(emoji) } }
            let rows = groups.keys.sorted { $0.lexicographicallyPrecedes($1) }.map { "  \"\($0.map(String.init).joined(separator: " "))\": \"\((groups[$0] ?? []).joined(separator: " "))\"" }
            let text = try String(contentsOf: Self.url, encoding: .utf8), start = try #require(text.range(of: " \"outlines\": {\n"))
            try (text[..<start.upperBound] + rows.joined(separator: ",\n") + "\n }\n}\n").write(to: Self.url, atomically: true, encoding: .utf8)
            return
        }
        #expect(recorded.count > 1800)
        // Another version of the font redraws some emoji, so a sample may differ here and there, not as a whole.
        let sample = recorded.keys.sorted().enumerated().filter { $0.offset % 12 == 0 }.map(\.element)
        let off = sample.filter { emoji in zip(Self.outline(emoji) ?? [], recorded[emoji] ?? []).contains { abs($0 - $1) > 2 } }
        #expect(off.count * 10 < sample.count, "\(off.joined(separator: " "))")
    }

    @Test("every face's eyes and mouth are inside its outline")
    func faces() throws {
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: Self.url)) as? [String: Any])
        for (emoji, f) in Self.groups(json, "faces") {
            let o = EmojiLandmarks.of(emoji)
            for (x, y) in [(f[0], f[1]), (f[2], f[3]), (f[4], f[5])] {
                #expect(o.left * 100 <= Double(x) && Double(x) <= o.right * 100 && o.top * 100 <= Double(y) && Double(y) <= o.bottom * 100, "\(emoji)")
            }
        }
    }
}
#endif
