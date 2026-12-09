#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// Identity gate for new effects, on iOS (the web lab can't see effects that exist only on iOS). Each effect's fingerprint is
/// its show averaged over 8 evenly spaced frames, downsampled to 26×56 RGB, measured as distance from the theme's background
/// (the web lab's `sim` metric, except that in Light the raw white page would make every effect look ~99% alike), and two
/// effects' likeness is the correlation of their fingerprints (see `cosine`).
///
/// The gate: no effect added after the first 119 may look more like another effect than the most alike pair among those
/// 119 already do. Slow (every effect is rendered 8 times per theme), so it runs only when `HALO_EFFECT_CENSUS` is set
/// (pass `TEST_RUNNER_HALO_EFFECT_CENSUS=1` to xcodebuild). Set `HALO_EFFECT_CENSUS_DIR` to also write the full matrix as JSON.
@Suite("Effect similarity census")
@MainActor
struct EffectSimilarityCensusTests {
    /// The catalogue as it shipped before the iOS-first expansion; every later registry entry must clear the gate.
    static let originalCount = 119
    static let size = CGSize(width: 390, height: 844)
    static let fingerprintWidth = 26
    static let fingerprintHeight = 56

    static func fingerprint(_ effect: String, light: Bool) throws -> [Double] {
        let script = EffectScript(effect: effect, seed: 42, size: size)
        var acc = [Double](repeating: 0, count: fingerprintWidth * fingerprintHeight * 3)
        for k in 0..<8 {
            let time = (Double(k) + 0.5) / 8 * script.duration
            let frame = Canvas { context, canvasSize in
                EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: light)
            }
            .frame(width: size.width, height: size.height)
            .background(light ? Color.white : Color.black)
            let renderer = ImageRenderer(content: frame)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: fingerprintWidth * fingerprintHeight * 4)
            let context = try #require(CGContext(data: &pixels, width: fingerprintWidth, height: fingerprintHeight, bitsPerComponent: 8,
                                                 bytesPerRow: fingerprintWidth * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: fingerprintWidth, height: fingerprintHeight))
            for pixel in 0..<(fingerprintWidth * fingerprintHeight) {
                for channel in 0..<3 {
                    let value = Double(pixels[pixel * 4 + channel])
                    acc[pixel * 3 + channel] += (light ? 255 - value : value) / 8
                }
            }
        }
        return acc
    }

    /// Cosine after removing each fingerprint's mean (Pearson correlation): a uniform veil or backdrop, which many effects
    /// lay over the page, no longer makes unrelated shows look alike; what counts is where the light and colour are.
    static func cosine(_ a: [Double], _ b: [Double]) -> Double {
        let meanA = a.reduce(0, +) / Double(a.count), meanB = b.reduce(0, +) / Double(b.count)
        var dot = 0.0, na = 0.0, nb = 0.0
        for index in a.indices {
            let x = a[index] - meanA, y = b[index] - meanB
            dot += x * y; na += x * x; nb += y * y
        }
        return na == 0 || nb == 0 ? 0 : dot / (na.squareRoot() * nb.squareRoot())
    }

    @Test("every effect added after the first 119 stays at least as distinct as the most alike original pair")
    func newEffectsStayDistinct() throws {
        let env = ProcessInfo.processInfo.environment
        guard let flag = env["HALO_EFFECT_CENSUS"], !flag.isEmpty else { return }
        let ids = EffectLibrary.complete.ids
        var report: [String: Any] = [:]
        for light in [false, true] {
            let prints = try ids.map { try Self.fingerprint($0, light: light) }
            var matrix = [[Double]](repeating: [Double](repeating: 0, count: ids.count), count: ids.count)
            for i in ids.indices { for j in ids.indices where j > i {
                let value = Self.cosine(prints[i], prints[j])
                matrix[i][j] = value
                matrix[j][i] = value
            } }
            var ceiling = 0.0, ceilingPair = ("", "")
            for i in 0..<Self.originalCount { for j in (i + 1)..<Self.originalCount where matrix[i][j] > ceiling {
                ceiling = matrix[i][j]
                ceilingPair = (ids[i], ids[j])
            } }
            var newEffects: [[String: Any]] = []
            for i in Self.originalCount..<ids.count {
                let (nearest, value) = ids.indices.filter { $0 != i }.map { (ids[$0], matrix[i][$0]) }.max { $0.1 < $1.1 } ?? ("", 0)
                newEffects.append(["id": ids[i], "nearest": nearest, "similarity": value])
                #expect(value <= ceiling, "\(ids[i]) looks like \(nearest) (\(value)) more than any original pair (\(ceiling)), \(light ? "Light" : "Dark")")
            }
            report[light ? "light" : "dark"] = [
                "ceiling": ceiling, "ceilingPair": [ceilingPair.0, ceilingPair.1], "newEffects": newEffects,
                "ids": ids, "matrix": matrix,
            ]
        }
        if let dir = env["HALO_EFFECT_CENSUS_DIR"], !dir.isEmpty {
            let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("ios_similarity_census.json"))
        }
    }
}
#endif
