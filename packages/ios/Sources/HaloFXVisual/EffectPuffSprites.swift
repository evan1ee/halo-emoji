import SwiftUI
import HaloFXCore
import HaloFXDraw

/// The smoke puff sprites of capability C4 ([V1 redesign briefs](docs/catalogue/V1_REDESIGN_BRIEFS.md)): a soft round
/// falloff eaten into by seeded fbm noise, so a puff has a ragged edge and inner structure, and lit from above. Generated
/// once, deterministically, from `EffectNoise`; the Canvas draws them as images and the Metal renderer samples the same
/// bytes as a texture array, so both renderers draw one definition.
package enum EffectPuffSprites {
    package static let count = SpriteSheets.puffCount
    package static let side = 128

    package static var bytes: [UInt8] { SpriteTextures.puffs }
    package static var normalBytes: [UInt8] { SpriteTextures.puffNormals }

    /// The sprites as images, for the Canvas.
    package static let images: [Image] = (0..<count).map { sprite in
        let length = side * side * 4
        let slice = Data(bytes[(sprite * length)..<((sprite + 1) * length)])
        guard let provider = CGDataProvider(data: slice as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return Image(systemName: "circle") }
        return Image(decorative: image, scale: 1)
    }
}
