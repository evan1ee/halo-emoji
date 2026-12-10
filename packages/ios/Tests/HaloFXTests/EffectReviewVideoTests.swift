#if canImport(UIKit)
import AVFoundation
import SwiftUI
import Testing
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// The blind review kit (docs/quality/EFFECT_QUALITY_PROCESS.md, stage 4): each effect rendered to an H.264 video at
/// 60 FPS, 390×844 points at 2×, in Dark and Light, under an anonymous code so reviewers don't see its name. The code key
/// is written separately (`key.json`), to be opened only after scoring. Runs only when `HALO_REVIEW_DIR` is set
/// (`TEST_RUNNER_HALO_REVIEW_DIR` under xcodebuild). `HALO_REVIEW_EFFECTS` (comma list) defaults to the release
/// library; `HALO_REVIEW_SALT` changes the codes between review rounds; `HALO_REVIEW_FPS` lowers the frame rate for drafts.
@Suite("Effect review videos")
@MainActor
struct EffectReviewVideoTests {
    static let size = CGSize(width: 390, height: 844)
    static let scale = 2.0

    /// A stable anonymous code: FNV-1a of salt and id, as three letters and two digits (e.g. `KQT-38`).
    static func code(_ id: String, salt: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in (salt + "|" + id).utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01B3 }
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
        let a = letters[Int(h % 24)], b = letters[Int((h / 24) % 24)], c = letters[Int((h / 576) % 24)]
        return "\(a)\(b)\(c)-\(String(format: "%02d", Int((h / 13_824) % 100)))"
    }

    static func frame(_ script: EffectScript, at time: Double, light: Bool) throws -> CGImage {
        let view = Canvas { context, canvasSize in
            EffectRenderer.draw(script, at: time, in: &context, size: canvasSize, lightMode: light)
        }
        .frame(width: size.width, height: size.height)
        .background(light ? Color.white : Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    static func write(_ script: EffectScript, light: Bool, fps: Int, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let width = Int(size.width * scale), height = Int(size.height * scale)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        // Half a second of the empty page before and after, so the start and the end are seen.
        let lead = 0.5
        let frames = Int(((script.duration + 2 * lead) * Double(fps)).rounded(.up))
        for index in 0..<frames {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
            let time = Double(index) / Double(fps) - lead
            let image = try frame(script, at: min(max(time, 0), script.duration), light: light)
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let context = try #require(CGContext(data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height,
                                                 bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixels),
                                                 space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
            if time < 0 || time > script.duration {
                context.setFillColor(light ? CGColor(gray: 1, alpha: 1) : CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            } else {
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        #expect(writer.status == .completed, "\(writer.error.map { "\($0)" } ?? "")")
    }

    @Test("render the blind review kit when asked")
    func render() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["HALO_REVIEW_DIR"], !dir.isEmpty else { return }
        let ids = env["HALO_REVIEW_EFFECTS"].flatMap { $0.isEmpty ? nil : $0.split(separator: ",").map(String.init) }
            ?? EffectLibrary.standard.ids
        let salt = env["HALO_REVIEW_SALT"] ?? "round-1"
        let fps = Int(env["HALO_REVIEW_FPS"] ?? "") ?? 60
        let root = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var key: [String: String] = [:]
        for id in ids {
            let code = Self.code(id, salt: salt)
            #expect(key[code] == nil, "code collision: \(code)")
            key[code] = id
            let script = EffectScript(effect: id, seed: 42, size: Self.size)
            for light in [false, true] {
                try Self.write(script, light: light, fps: fps, to: root.appendingPathComponent("\(code)-\(light ? "light" : "dark").mp4"))
            }
        }
        let keyData = try JSONSerialization.data(withJSONObject: ["salt": salt, "codes": key], options: [.sortedKeys, .prettyPrinted])
        try keyData.write(to: root.appendingPathComponent("key.json"))
    }
}
#endif
