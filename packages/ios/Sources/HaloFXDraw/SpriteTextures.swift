#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import HaloFXCore

/// The pixels of the generated textures. Every backend uploads these bytes, so a puff, a flame and the noise are the same
/// everywhere.
package enum SpriteTextures {
    package static let puffSide = 128
    package static let flameWidth = 64
    package static let flameHeight = 128
    package static let noiseSide = 64

    private static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Premultiplied RGBA8, `count` sprites of `side`², top row first. Colour is grey light (lit top, darker base); the
    /// shape's colour multiplies it.
    package static let puffs: [UInt8] = {
        let count = SpriteSheets.puffCount, side = puffSide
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
    package static let puffNormals: [UInt8] = {
        let count = SpriteSheets.puffCount, side = puffSide
        var out = [UInt8](repeating: 0, count: count * side * side * 4)
        for sprite in 0..<count {
            let base = sprite * side * side * 4
            func alpha(_ x: Int, _ y: Int) -> Double {
                let cx = min(max(x, 0), side - 1), cy = min(max(y, 0), side - 1)
                return Double(puffs[base + (cy * side + cx) * 4 + 3]) / 255.0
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

    /// Raw premultiplied RGBA8 `(envelope, core)` byte buffers for each frame (shared by every backend).
    package static let flameFrames: [(envelope: [UInt8], core: [UInt8])] = (0..<SpriteSheets.flameFrames).map { frame in
        let width = flameWidth, height = flameHeight
        // The loop: the turbulence rises through the frames and the last frame's field continues into the first's.
        let z = Double(frame) / Double(SpriteSheets.flameFrames)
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

    /// Tileable RGBA8 noise, `noiseSide`² texels.
    package static let noise: [UInt8] = {
        let side = noiseSide
        var r = [UInt8](repeating: 0, count: side * side)
        var state: UInt64 = 0x9e37_79b9_7f4a_7c15
        for i in 0..<r.count {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            z = z ^ (z >> 31)
            r[i] = UInt8(truncatingIfNeeded: z >> 24)
        }
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let idx = y * side + x
                // Offset channels by coprime shifts so a single hardware bilinear sample interpolates Z slices.
                let idxG = ((y + 17) & 63) * side + ((x + 37) & 63)
                let idxB = ((y + 41) & 63) * side + ((x + 13) & 63)
                let idxA = ((y + 53) & 63) * side + ((x + 29) & 63)
                rgba[idx * 4 + 0] = r[idx]
                rgba[idx * 4 + 1] = r[idxG]
                rgba[idx * 4 + 2] = r[idxB]
                rgba[idx * 4 + 3] = r[idxA]
            }
        }
        return rgba
    }()
}
