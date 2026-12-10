#if canImport(SwiftUI)
import Foundation
import SwiftUI
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// A refactoring safety net for the Canvas renderer: a digest of every effect's pixels at fixed times, Dark and Light.
/// Golden plans prove the composition is unchanged; this proves the drawing is. Rasterisation differs across machines and
/// OS versions, so the digests are never committed: record them before a renderer refactor and check them after, on the
/// same machine and destination.
///
/// ```
/// HALO_RENDER_DIGEST=write HALO_RENDER_DIGEST_FILE=/path/digests.json swift test --filter RenderDigestTests
/// HALO_RENDER_DIGEST=check HALO_RENDER_DIGEST_FILE=/path/digests.json swift test --filter RenderDigestTests
/// ```
@Suite("Render digest")
@MainActor
struct RenderDigestTests {
    static let size = CGSize(width: 390, height: 844)
    static let frames = 6

    /// FNV-1a over the frame's RGBA bytes.
    static func digest(_ effect: String, light: Bool) throws -> [String] {
        let script = EffectScript(effect: effect, seed: 42, size: size)
        return try (0..<frames).map { k in
            let time = (Double(k) + 0.5) / Double(frames) * script.duration
            // The system's emoji rasteriser warms up over the first renders of a glyph, so a frame counts once two
            // consecutive renders agree.
            var last = try frame(script, at: time, light: light)
            for _ in 0..<6 {
                let next = try frame(script, at: time, light: light)
                if next == last { break }
                last = next
            }
            return last
        }
    }

    static func frame(_ script: EffectScript, at time: Double, light: Bool) throws -> String {
        let view = Canvas { context, canvasSize in
            EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: light)
        }
        .frame(width: size.width, height: size.height)
        .background(light ? Color.white : Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                             bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in pixels { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return String(hash, radix: 16)
    }

    @Test("Canvas output matches the recorded digests")
    func digests() throws {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["HALO_RENDER_DIGEST"], let path = env["HALO_RENDER_DIGEST_FILE"] else { return }
        var current: [String: [String]] = [:]
        for effect in EffectLibrary.complete.ids {
            for light in [false, true] {
                current["\(effect)/\(light ? "light" : "dark")"] = try Self.digest(effect, light: light)
            }
        }
        let url = URL(fileURLWithPath: path)
        if mode == "write" {
            try JSONSerialization.data(withJSONObject: current, options: [.sortedKeys, .prettyPrinted]).write(to: url)
            return
        }
        let recorded = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: [String]])
        #expect(Set(recorded.keys) == Set(current.keys))
        let changed = current.keys.filter { recorded[$0] != current[$0] }.sorted()
        if !changed.isEmpty {
            let detail = changed.map { key in
                [key: zip(recorded[key] ?? [], current[key] ?? []).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)]
            }
            try JSONSerialization.data(withJSONObject: detail, options: [.sortedKeys]).write(to: url.appendingPathExtension("changed"))
        }
        #expect(changed.isEmpty, "render changed: \(changed)")
    }
}
#endif
