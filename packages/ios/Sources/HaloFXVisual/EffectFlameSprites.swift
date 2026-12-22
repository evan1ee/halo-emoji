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

    private static func image(_ px: [UInt8]) -> Image {
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return Image(systemName: "flame") }
        return Image(decorative: image, scale: 1)
    }

    package static var rawFrames: [(envelope: [UInt8], core: [UInt8])] { SpriteTextures.flameFrames }

    /// `(envelope, core)` for each frame. The tongue's root sits at the bottom centre, its tip at the top.
    package static let images: [(envelope: Image, core: Image)] = rawFrames.map { (image($0.envelope), image($0.core)) }
}
