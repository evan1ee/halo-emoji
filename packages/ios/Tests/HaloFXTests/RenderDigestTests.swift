#if canImport(SwiftUI)
import Foundation
import SwiftUI
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// A refactoring safety net for the Canvas renderer: every effect's pixels at fixed times, Dark and Light, compared with a
/// recording made before the change. Golden plans prove the composition is unchanged; this proves the drawing is.
///
/// The rasteriser is not bit-stable within a process (anti-aliasing and gradients move by up to 3 levels on a few
/// thousand bytes, depending on what was drawn before), so frames are compared as 6×6-pixel box averages with a tolerance
/// of `tolerance` levels: that noise stays under 3, while a misplaced, missing or recoloured particle moves a block by tens
/// of levels. Rasterisation also differs across machines and OS versions, so recordings are never committed: record before
/// a renderer change and check after, on the same machine.
///
/// ```
/// HALO_RENDER_DIGEST=write HALO_RENDER_DIGEST_FILE=/path/frames.bin swift test --filter RenderDigestTests
/// HALO_RENDER_DIGEST=check HALO_RENDER_DIGEST_FILE=/path/frames.bin swift test --filter RenderDigestTests
/// ```
@Suite("Render digest")
@MainActor
struct RenderDigestTests {
    static let size = CGSize(width: 390, height: 844)
    static let frames = 6
    static let block = 6
    static let tolerance = 6
    static let columns = 390 / block, rows = 844 / block
    static let frameBytes = columns * rows * 3

    /// The frames of `effect`, box-averaged RGB, concatenated.
    static func digest(_ effect: String, light: Bool) throws -> [UInt8] {
        let script = EffectScript(effect: effect, seed: 42, size: size)
        return try (0..<frames).flatMap { k in
            try frame(script, at: (Double(k) + 0.5) / Double(frames) * script.duration, light: light)
        }
    }

    static func frame(_ script: EffectScript, at time: Double, light: Bool, density: Double = 1) throws -> [UInt8] {
        let view = Canvas { context, canvasSize in
            EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: light, density: density)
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
        var out = [UInt8](repeating: 0, count: frameBytes)
        for row in 0..<rows {
            for column in 0..<columns {
                for channel in 0..<3 {
                    var sum = 0
                    for y in (row * block)..<min(height, (row + 1) * block) {
                        for x in (column * block)..<min(width, (column + 1) * block) { sum += Int(pixels[(y * width + x) * 4 + channel]) }
                    }
                    out[(row * columns + column) * 3 + channel] = UInt8(sum / (block * block))
                }
            }
        }
        return out
    }

    static var keys: [(effect: String, light: Bool)] {
        EffectLibrary.complete.ids.flatMap { [($0, false), ($0, true)] }
    }

    @Test("the comparison ignores rasteriser noise but catches a real change (a frame thinned to 70 %)")
    func sensitivity() throws {
        let script = EffectScript(effect: "firework_burst", seed: 42, size: Self.size, in: .standard)
        let t = script.duration * 0.3
        let a = try Self.frame(script, at: t, light: false), b = try Self.frame(script, at: t, light: false)
        let thinned = try Self.frame(script, at: t, light: false, density: 0.7)
        #expect(zip(a, b).map { abs(Int($0) - Int($1)) }.max() ?? 0 <= Self.tolerance)
        #expect(zip(a, thinned).map { abs(Int($0) - Int($1)) }.max() ?? 0 > Self.tolerance)
    }

    @Test("Canvas output matches the recorded frames")
    func digests() throws {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["HALO_RENDER_DIGEST"], let path = env["HALO_RENDER_DIGEST_FILE"] else { return }
        let url = URL(fileURLWithPath: path)
        if mode == "write" {
            var data = Data()
            for key in Self.keys { data.append(contentsOf: try Self.digest(key.effect, light: key.light)) }
            try data.write(to: url)
            return
        }
        let recorded = [UInt8](try Data(contentsOf: url))
        let stride = Self.frames * Self.frameBytes
        #expect(recorded.count == Self.keys.count * stride, "recorded for another library")
        var changed: [String] = []
        for (index, key) in Self.keys.enumerated() where (index + 1) * stride <= recorded.count {
            let current = try Self.digest(key.effect, light: key.light)
            let before = recorded[(index * stride)..<((index + 1) * stride)]
            let worst = zip(current, before).map { abs(Int($0) - Int($1)) }.max() ?? 0
            if worst > Self.tolerance { changed.append("\(key.effect)/\(key.light ? "light" : "dark") (\(worst) levels)") }
        }
        #expect(changed.isEmpty, "render changed: \(changed)")
    }
}
#endif
