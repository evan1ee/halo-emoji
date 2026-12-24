#if canImport(SwiftUI) && canImport(CoreGraphics)
import Foundation
import HaloFXCore
import HaloFXTestSupport
import SwiftUI
import Testing
@testable import HaloFXVisual

/// ADR-0033: which plan changes of the expressive probes a viewer can see. `ExpressiveConformanceTests` shows that a field
/// reaches the plan; this draws both sides with the player's own backend and records the ones whose frames stay the same
/// (`spec/conformance/expressive/unseen.json`). Frames are compared as box averages with a tolerance, as `RenderDigestTests`
/// does, because the rasteriser is not bit-stable. `HALO_WRITE_EXPRESSIVE=1` records it.
@Suite("Expressive pixels", .serialized)
@MainActor
struct ExpressivePixelTests {
    /// One file per part, so the parts can run and record in parallel (`--filter fieldPixels`, `--filter capabilityPixels`).
    static func url(_ part: String) -> URL { ExpressiveProbes.directory.appendingPathComponent("unseen-\(part).json") }
    static let scale = 0.25, block = 2, tolerance = 5.0
    static let drawn: Set<String> = ["back", "light", "front", "flashes", "shakes", "vignettes", "lights", "pointLights", "loop", "characters", "emojiFragments",
                                     "camera", "backdrop", "backdropDelay", "backdropFadeIn", "backdropHoldEnd", "passes", "textParticles", "glyphs"]

    struct Unseen: Codable, Equatable {
        var comment = "Recorded by ExpressivePixelTests (HALO_WRITE_EXPRESSIVE=1); do not edit. Probes that change drawn parts of the plan but no frame."
        var sampled = 0
        var unseen: [String] = []
        enum CodingKeys: String, CodingKey { case comment = "$comment", sampled, unseen }
    }

    /// Box-averaged RGB of the frame at `play` seconds after the start.
    static func blocks(_ show: EffectScript, at play: Double, backend: EffectBackend) -> [Double]? {
        let (script, time) = EffectPlayback(show).frame(at: play)
        guard let image = EffectFrameImage.render(script, at: time, size: ExpressiveProbes.size, scale: scale, lightMode: false, backend: backend) else { return nil }
        let width = image.width / block, height = image.height / block
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixels.enumerated().compactMap { $0.offset % 4 == 3 ? nil : Double($0.element) }
    }

    static func isSeen(_ a: EffectScript, _ b: EffectScript, end: Double? = nil) throws -> Bool {
        let x = EffectFrameImage.playerBackend(a), y = EffectFrameImage.playerBackend(b)
        let end = end ?? max(a.playLength, b.playLength)
        // The likeliest moments first; every further one is paid only by a pair that still looks the same.
        for fraction in [0.25, 0.45, 0.14, 0.65, 0.85, 0.05, 0.18, 0.35, 0.55, 0.75, 0.95, 0.1, 0.22, 0.3, 0.4, 0.5] {
            let left = try #require(blocks(a, at: fraction * end, backend: x)), right = try #require(blocks(b, at: fraction * end, backend: y))
            if zip(left, right).contains(where: { abs($0 - $1) > tolerance }) { return true }
        }
        return false
    }

    /// What a show answers to its first gesture at `finger`, as `ExperienceSession.interact` composes it; nothing without one.
    static func answer(_ script: EffectScript, at finger: CGPoint = CGPoint(x: 195, y: 422)) -> EffectScript {
        script.interactions.first?.respond(at: finger, strength: 1, start: 0, index: 0, seed: script.seed, size: ExpressiveProbes.size, tier: script.tier).script ?? EffectScript()
    }

    @Test("a tap, a long press and a drag are each answered where the finger is", .enabled(if: hasGPU, "needs a GPU: the player's own backend draws the evidence"),
          arguments: ["tap", "longPress", "drag"])
    func gestures(_ name: String) throws {
        let book = try ExpressiveProbes.Book()
        let probe = try #require(book.probes.first { $0.key == "capabilities/interaction.\(name)" })
        let script = try book.script(probe, "b")
        #expect(script.interactions.map(\.gesture.rawValue) == [name], "only the gesture it names")
        for finger in [CGPoint(x: 100, y: 200), CGPoint(x: 300, y: 650)] {
            let answer = Self.answer(script, at: finger)
            let frame = try #require(Self.blocks(answer, at: 0.5, backend: EffectFrameImage.playerBackend(answer)))
            let empty = try #require(Self.blocks(EffectScript(), at: 0.5, backend: EffectFrameImage.playerBackend(EffectScript())))
            // Blocks are 8 points wide; the sparks have flown for at most 0.3 s at 120 points a second.
            let width = frame.count / 3 / (Int(ExpressiveProbes.size.height * Self.scale) / Self.block)
            var lit: [Double] = []
            for (i, level) in frame.enumerated() where abs(level - empty[i]) > Self.tolerance {
                let x = (Double(i / 3 % width) + 0.5) * 8, y = (Double(i / 3 / width) + 0.5) * 8
                lit.append(hypot(x - finger.x, y - finger.y))
            }
            #expect(!lit.isEmpty, "\(name) draws nothing")
            #expect(lit.allSatisfy { $0 < 80 }, "\(name) drew \(lit.max() ?? 0) points from the finger")
        }
    }

    nonisolated static let hasGPU = EffectMetalCompositor.shared != nil

    @Test("every field a viewer should see is drawn", .enabled(if: hasGPU, "needs a GPU: the player's own backend draws the evidence"))
    func fieldPixels() throws { try Self.check("fields", sections: ["fields"]) }

    @Test("every capability and parameter a viewer should see is drawn", .enabled(if: hasGPU, "needs a GPU: the player's own backend draws the evidence"))
    func capabilityPixels() throws { try Self.check("capabilities", sections: ["params", "capabilities"]) }

    static func check(_ part: String, sections: Set<String>) throws {
        let book = try ExpressiveProbes.Book()
        var found = Unseen()
        for probe in book.probes where sections.contains(probe.section) {
            var drew = false, seen = false
            // A gesture's answer is not in the show: touch both sides and compare what they answer.
            if probe.section == "capabilities", let b = try? book.script(probe, "b"), !b.interactions.isEmpty {
                drew = true
                seen = try Self.isSeen(Self.answer(try book.script(probe, "a")), Self.answer(b), end: 1.6)
            }
            for seed in probe.varies ? [7, 8, 9, 10] : [7] as [UInt64] where !seen {
                let a = try book.script(probe, "a", seed: seed)
                guard let b = try? book.script(probe, "b", seed: seed), !drawn.isDisjoint(with: ExpressiveProbes.changes(a, b)) else { continue }
                drew = true
                seen = try isSeen(a, b)
            }
            guard drew else { continue }
            found.sampled += 1
            if !seen { found.unseen.append(probe.key) }
        }
        found.unseen.sort()
        if ProcessInfo.processInfo.environment["HALO_WRITE_EXPRESSIVE"] == "1" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try (encoder.encode(found) + Data("\n".utf8)).write(to: url(part))
            return
        }
        let recorded = try JSONDecoder().decode(Unseen.self, from: Data(contentsOf: url(part)))
        #expect(found.sampled == recorded.sampled)
        #expect(Set(found.unseen).subtracting(recorded.unseen).isEmpty, "no longer visible: \(Set(found.unseen).subtracting(recorded.unseen).sorted())")
    }
}
#endif
