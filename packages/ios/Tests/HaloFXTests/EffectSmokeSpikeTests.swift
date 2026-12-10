#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXVisual

/// Design spike for capability C4 (docs/catalogue/V1_REDESIGN_BRIEFS.md), not an assertion and not shipped code: today's
/// billow smoke beside the same lobes drawn as seeded fbm-noise puff sprites. Writes a PNG when `HALO_SMOKE_SPIKE` names
/// one (`TEST_RUNNER_HALO_SMOKE_SPIKE` under xcodebuild).
@Suite("Smoke spike")
@MainActor
struct EffectSmokeSpikeTests {
    static let phone = CGSize(width: 390, height: 844)

    /// A puff sprite: a soft round falloff eaten into by fbm noise, so its edge is ragged and its body has structure.
    static func sprite(_ seed: UInt64, side: Int = 128) -> CGImage? {
        var px = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let u = (Double(x) + 0.5) / Double(side) * 2 - 1, v = (Double(y) + 0.5) / Double(side) * 2 - 1
                let r = (u * u + v * v).squareRoot()
                let n = EffectNoise.fbm(u * 2.2 + 10, v * 2.2 + 10, 0.5, seed, octaves: 5)  // about −1…1
                let falloff = max(0, 1 - r)
                let density = max(0, min(1, falloff * falloff * (1.1 + 1.6 * n) * 1.3))
                // Lit from above: the top of the puff is brighter, the base darker.
                let light = 0.78 + 0.22 * (-v) + 0.12 * n
                let g = UInt8(max(0, min(255, 200 * light)))
                let a = UInt8(density * 255)
                let i = (y * side + x) * 4
                // Premultiplied.
                px[i] = UInt8(Int(g) * Int(a) / 255); px[i + 1] = px[i]; px[i + 2] = UInt8(min(255, Int(Double(px[i]) * 1.04))); px[i + 3] = a
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    @Test("write the smoke comparison when asked")
    func spike() throws {
        guard let path = ProcessInfo.processInfo.environment["HALO_SMOKE_SPIKE"], !path.isEmpty else { return }
        let sprites = (0..<4).compactMap { Self.sprite(UInt64(0x5A0C + $0)) }.map { Image(decorative: $0, scale: 1) }
        #expect(sprites.count == 4)
        let cases: [(String, Double)] = [("rocket_launch", 2.4), ("firecracker_burst", 2.4), ("bomb_explosion", 2.6)]
        let shows: [(script: EffectScript, noSmoke: EffectScript, time: Double)] = cases.map { effect, time in
            let script = EffectScript(effect: effect, seed: 42, size: Self.phone)
            var noSmoke = script
            noSmoke.back.removeAll { $0.kind == .smoke }
            return (script, noSmoke, time)
        }
        let view = VStack(spacing: 4) {
            ForEach(shows.indices, id: \.self) { i in
                let (script, noSmoke, time) = shows[i]
                HStack(spacing: 4) {
                    Canvas { context, size in EffectRenderer.draw(script, at: time, in: &context, size: size) }
                        .frame(width: Self.phone.width, height: Self.phone.height).background(Color.black)
                    Canvas { context, size in
                        EffectRenderer.draw(noSmoke, at: time, in: &context, size: size)
                        for (index, particle) in script.back.enumerated() where particle.kind == .smoke {
                            let age = time - particle.delay
                            guard age >= 0, age < particle.life else { continue }
                            let progress = age / particle.life
                            let center = particle.position(at: age)
                            let lobes = EffectAdvanced.billowLobes(particle, age: age, progress: progress, center: center, lightMode: false)
                            for (k, lobe) in lobes.enumerated() {
                                guard case let .soft(stop, _) = lobe.fill else { continue }
                                var puff = context
                                puff.opacity = min(1, stop.alpha * 4.5)
                                puff.translateBy(x: lobe.from.x, y: lobe.from.y)
                                puff.rotate(by: .radians(Double(index * 7 + k) * 1.3 + age * 0.25))
                                let r = lobe.radius * 1.25
                                puff.draw(sprites[(index + k) % sprites.count], in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
                            }
                        }
                    }
                    .frame(width: Self.phone.width, height: Self.phone.height).background(Color.black)
                }
            }
        }
        .background(Color.gray)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.uiImage)
        try #require(image.pngData()).write(to: URL(fileURLWithPath: path))
    }
}
#endif
