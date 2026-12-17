import SwiftUI
import HaloFXCore

/// The smoke puff sprites of capability C4 ([V1 redesign briefs](docs/catalogue/V1_REDESIGN_BRIEFS.md)): a soft round
/// falloff eaten into by seeded fbm noise, so a puff has a ragged edge and inner structure, and lit from above. Generated
/// once, deterministically, from `EffectNoise`; the Canvas draws them as images and the Metal renderer samples the same
/// bytes as a texture array, so both renderers draw one definition.
package enum EffectPuffSprites {
    package static let count = 4
    package static let side = 128

    /// Premultiplied RGBA8, `count` sprites of `side`², top row first. Colour is grey light (lit top, darker base); the
    /// shape's colour multiplies it.
    package static let bytes: [UInt8] = {
        var px = [UInt8](repeating: 0, count: count * side * side * 4)
        for sprite in 0..<count {
            let seed = UInt64(0x5A0C + sprite)
            for y in 0..<side {
                for x in 0..<side {
                    let u = (Double(x) + 0.5) / Double(side) * 2 - 1, v = (Double(y) + 0.5) / Double(side) * 2 - 1
                    let r = (u * u + v * v).squareRoot()
                    let n = EffectNoise.fbm(u * 2.2 + 10, v * 2.2 + 10, 0.5, seed, octaves: 5)
                    let falloff = max(0, 1 - r)
                    let density = max(0, min(1, falloff * falloff * (1.1 + 1.6 * n) * 1.3))
                    let light = max(0, min(1, 0.8 + 0.2 * (-v) + 0.12 * n))
                    let a = (density * 255).rounded()
                    let g = (light * a).rounded()
                    let i = ((sprite * side + y) * side + x) * 4
                    px[i] = UInt8(g); px[i + 1] = UInt8(g); px[i + 2] = UInt8(g); px[i + 3] = UInt8(a)
                }
            }
        }
        return px
    }()

    /// Tangent-space normal + thickness maps (`count` × `side`² RGBA8: RGB = encoded normal `(n * 0.5 + 0.5)`, A = thickness).
    /// Computed deterministically from the puff density gradient so dynamic 2D point lights illuminate smoke plumes from any angle.
    package static let normalBytes: [UInt8] = {
        var out = [UInt8](repeating: 0, count: count * side * side * 4)
        for sprite in 0..<count {
            let base = sprite * side * side * 4
            func alpha(_ x: Int, _ y: Int) -> Double {
                let cx = min(max(x, 0), side - 1), cy = min(max(y, 0), side - 1)
                return Double(bytes[base + (cy * side + cx) * 4 + 3]) / 255.0
            }
            for y in 0..<side {
                for x in 0..<side {
                    let gx = (alpha(x + 1, y) - alpha(x - 1, y)) * 2.4
                    let gy = (alpha(x, y + 1) - alpha(x, y - 1)) * 2.4
                    let thickness = alpha(x, y)
                    let nx = -gx
                    let ny = -gy
                    let nz = max(0.25, 1.0 - min(0.75, hypot(nx, ny)))
                    let invLen = 1.0 / max(sqrt(nx * nx + ny * ny + nz * nz), 1e-6)
                    let i = base + (y * side + x) * 4
                    out[i] = UInt8(max(0, min(255, ((nx * invLen * 0.5 + 0.5) * 255).rounded())))
                    out[i + 1] = UInt8(max(0, min(255, ((ny * invLen * 0.5 + 0.5) * 255).rounded())))
                    out[i + 2] = UInt8(max(0, min(255, ((nz * invLen * 0.5 + 0.5) * 255).rounded())))
                    out[i + 3] = UInt8(max(0, min(255, (thickness * 255).rounded())))
                }
            }
        }
        return out
    }()

    /// Sprite `index` wrapped into 0..<count (any integer, negative included).
    package static func layer(_ index: Int) -> Int { ((index % count) + count) % count }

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
