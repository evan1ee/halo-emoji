#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// Frame metrics for the automated visual gates (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 3, Q1–Q4): each effect's
/// show is rendered every 0.1 s in Dark at 390×844, read at 98×211, and measured per frame. The gates themselves are
/// evaluated from the written evidence by `tools/spec-check/src/visual-gates.mjs`, so thresholds can be calibrated
/// without rendering again. Runs only when `HALO_FRAME_METRICS_FILE` is set (`TEST_RUNNER_HALO_FRAME_METRICS_FILE` under
/// xcodebuild); `HALO_FRAME_METRICS_EFFECTS` (comma list) overrides the default set: the release library, then the
/// audit's eight effects rated exceptional, as the calibration reference.
@Suite("Effect frame metrics")
@MainActor
struct EffectFrameMetricsTests {
    static let size = CGSize(width: 390, height: 844)
    static let width = 98, height = 211
    static let step = 0.1
    static let reference = ["sky_lanterns", "disco_ball", "fireworks", "prism_beam", "black_hole", "aurora", "solar_eclipse", "phoenix"]

    struct Frame {
        var time: Double
        /// Share of the stage lit above the background (luma > 24 of 255).
        var lit: Double
        /// Mean luma, 0–1.
        var energy: Double
        /// Bounding box of the lit pixels, as shares of the stage width and height (0 when nothing is lit).
        var boxWidth: Double, boxHeight: Double
        /// Share of the stage covered by the single most common lit colour (16 levels a channel): a flat fill.
        var flat: Double
        /// Mean absolute luma change from the previous frame, 0–1.
        var motion: Double
    }

    static func luma(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double { 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b) }

    static func pixels(_ script: EffectScript, at time: Double) throws -> [UInt8] {
        let frame = Canvas { context, canvasSize in
            EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: false)
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
        let renderer = ImageRenderer(content: frame)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        var out = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(data: &out, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return out
    }

    static func measure(_ px: [UInt8], previous: [Double]?, time: Double) -> (Frame, [Double]) {
        let count = width * height
        var lumas = [Double](repeating: 0, count: count)
        var lit = 0, sum = 0.0, minX = width, maxX = -1, minY = height, maxY = -1
        var colours: [Int: Int] = [:]
        for i in 0..<count {
            let r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2]
            let y = luma(r, g, b)
            lumas[i] = y
            sum += y
            guard y > 24 else { continue }
            lit += 1
            let x = i % width, row = i / width
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, row); maxY = max(maxY, row)
            colours[Int(r >> 4) << 8 | Int(g >> 4) << 4 | Int(b >> 4), default: 0] += 1
        }
        var motion = 0.0
        if let previous { for i in 0..<count { motion += abs(lumas[i] - previous[i]) } }
        let frame = Frame(time: time, lit: Double(lit) / Double(count), energy: sum / Double(count) / 255,
                          boxWidth: maxX < 0 ? 0 : Double(maxX - minX + 1) / Double(width),
                          boxHeight: maxY < 0 ? 0 : Double(maxY - minY + 1) / Double(height),
                          flat: Double(colours.values.max() ?? 0) / Double(count),
                          motion: previous == nil ? 0 : motion / Double(count) / 255)
        return (frame, lumas)
    }

    /// The share of the alive particles' drawn area (size²) that is glyphs or emblems, at `time`: Q4, clip-art hero.
    static func glyphShare(_ script: EffectScript, at time: Double) -> Double {
        var glyph = 0.0, all = 0.0
        for particle in script.back + script.light + script.front where particle.delay <= time && time < particle.delay + particle.life {
            let area = particle.size * particle.size
            all += area
            if particle.kind == .glyph || particle.kind == .emblem { glyph += area }
        }
        return all == 0 ? 0 : glyph / all
    }

    static func round4(_ v: Double) -> Double { (v * 10_000).rounded() / 10_000 }

    @Test("write frame metrics when asked")
    func write() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["HALO_FRAME_METRICS_FILE"], !path.isEmpty else { return }
        let release = EffectLibrary.standard.ids
        let ids = env["HALO_FRAME_METRICS_EFFECTS"].flatMap { $0.isEmpty ? nil : $0.split(separator: ",").map(String.init) }
            ?? release + Self.reference
        var effects: [String: Any] = [:]
        for id in ids {
            let script = EffectScript(effect: id, seed: 42, size: Self.size)
            var frames: [[String: Double]] = [], previous: [Double]?
            var time = 0.0
            while time <= script.duration + 1e-9 {
                let (frame, lumas) = Self.measure(try Self.pixels(script, at: time), previous: previous, time: time)
                previous = lumas
                frames.append(["t": Self.round4(frame.time), "lit": Self.round4(frame.lit), "energy": Self.round4(frame.energy),
                               "boxW": Self.round4(frame.boxWidth), "boxH": Self.round4(frame.boxHeight),
                               "flat": Self.round4(frame.flat), "motion": Self.round4(frame.motion),
                               "glyph": Self.round4(Self.glyphShare(script, at: time))])
                time += Self.step
            }
            effects[id] = ["duration": Self.round4(script.duration), "release": release.contains(id), "frames": frames]
        }
        let file: [String: Any] = [
            "format": "halo-fx.frame-metrics",
            "version": 1,
            "$comment": "EffectFrameMetricsTests: seed 42, Dark, 390×844 read at 98×211, every 0.1 s. Gates: tools/spec-check/src/visual-gates.mjs.",
            "effects": effects,
        ]
        let data = try JSONSerialization.data(withJSONObject: file, options: [.sortedKeys, .withoutEscapingSlashes])
        try (data + Data("\n".utf8)).write(to: URL(fileURLWithPath: path))
    }
}
#endif
