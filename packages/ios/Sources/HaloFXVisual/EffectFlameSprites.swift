import SwiftUI
import HaloFXCore
import HaloFXDraw

/// The fire of capability C4 ([V1 redesign briefs](docs/catalogue/V1_REDESIGN_BRIEFS.md)): a short loop of flame frames,
/// each a soft tongue whose edge and tip are broken by seeded fbm turbulence rising through it. A combustion flame
/// cross-fades between neighbouring frames, so it licks instead of reading as nested vector teardrops. Two sets: the
/// envelope (grey, multiplied by the flame's colour) and the hot core (baked yellow-to-white). Generated once,
/// deterministically, from `EffectNoise`.
package enum EffectFlameSprites {
    package static let frames = SpriteSheets.flameFrames
    package static let width = 64
    package static let height = 128

    private static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func image(_ px: [UInt8]) -> Image {
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return Image(systemName: "flame") }
        return Image(decorative: image, scale: 1)
    }

    /// Raw premultiplied RGBA8 `(envelope, core)` byte buffers for each frame (shared by Canvas and Metal compositor).
    package static let rawFrames: [(envelope: [UInt8], core: [UInt8])] = (0..<frames).map { frame in
        // The loop: the turbulence rises through the frames and the last frame's field continues into the first's.
        let z = Double(frame) / Double(frames)
        var envelope = [UInt8](repeating: 0, count: width * height * 4), core = envelope
        for y in 0..<height {
            for x in 0..<width {
                let u = (Double(x) + 0.5) / Double(width) * 2 - 1
                let t = 1 - (Double(y) + 0.5) / Double(height)  // 0 at the root, 1 at the top
                let rise = t * 2.2 - z * 2.2
                // Rising turbulence, sampled on a circle in the fourth dimension's place so the loop is seamless.
                let a = z * 2 * .pi
                let n1 = EffectNoise.fbm(u * 1.6 + cos(a) * 0.6, rise, sin(a) * 0.6, 0xF1A3E, octaves: 4)
                let n2 = EffectNoise.fbm(u * 2.8 + 5 + cos(a) * 0.8, rise * 1.6, sin(a) * 0.8, 0xF1A3F, octaves: 3)
                let lean = 0.32 * t * t * n1
                // A rounded root (a half-disc over the bottom fifth), then a taper to the tip.
                let profile = t < 0.2 ? (1 - pow((0.2 - t) / 0.2, 2)).squareRoot() : pow(max(0, (1 - t) / 0.8), 0.75)
                let half = 0.92 * profile * (1 + 0.35 * n2 * t)
                let across = abs(u - lean) / max(half, 1e-3)
                var density = 1 - smoothstep(0.45, 1, across)
                density *= smoothstep(1.05, 0.55 + 0.25 * n2, t)
                density = max(0, min(1, density))
                let heat = max(0, min(1, density * (1.15 - 0.95 * t) * (1 - 0.45 * across)))
                let i = (y * width + x) * 4
                let ea = (density * 0.8 * 255).rounded()
                envelope[i] = UInt8(ea); envelope[i + 1] = UInt8(ea); envelope[i + 2] = UInt8(ea); envelope[i + 3] = UInt8(ea)
                let ca = smoothstep(0.32, 0.8, heat)
                let g = 0.62 + 0.36 * smoothstep(0.5, 1, heat), b = 0.16 + 0.7 * smoothstep(0.7, 1, heat)
                core[i] = UInt8((ca * 255).rounded()); core[i + 1] = UInt8((ca * g * 255).rounded())
                core[i + 2] = UInt8((ca * b * 255).rounded()); core[i + 3] = UInt8((ca * 255).rounded())
            }
        }
        return (envelope, core)
    }

    /// `(envelope, core)` for each frame. The tongue's root sits at the bottom centre, its tip at the top.
    package static let images: [(envelope: Image, core: Image)] = rawFrames.map { (image($0.envelope), image($0.core)) }
}
