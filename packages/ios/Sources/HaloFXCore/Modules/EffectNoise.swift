#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// The one noise every module and pass uses, so turbulence looks the same in a flow field, a growth pattern and a shader,
/// and the Web port has one function to match. `EffectPasses.metal` has the float32 twin (`haloValueNoise`).
package enum EffectNoise {
    /// Smooth 3-D value noise in about [−1, 1]: hashed lattice values, quintic fade. Pure.
    package static func value(_ x: Double, _ y: Double, _ z: Double, _ seed: UInt64) -> Double {
        let xi = floor(x), yi = floor(y), zi = floor(z)
        let fx = x - xi, fy = y - yi, fz = z - zi
        func fade(_ t: Double) -> Double { t * t * t * (t * (t * 6 - 15) + 10) }
        let u = fade(fx), v = fade(fy), w = fade(fz)
        func lattice(_ i: Double, _ j: Double, _ k: Double) -> Double {
            var h = seed ^ UInt64(bitPattern: Int64(i)) &* 0x9E37_79B9_7F4A_7C15
            h ^= UInt64(bitPattern: Int64(j)) &* 0xC2B2_AE3D_27D4_EB4F
            h ^= UInt64(bitPattern: Int64(k)) &* 0x1656_67B1_9E37_79F9
            h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
            h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
            h ^= h >> 31
            return Double(h >> 11) / Double(UInt64(1) << 52) - 1
        }
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        let x00 = mix(lattice(xi, yi, zi), lattice(xi + 1, yi, zi), u)
        let x10 = mix(lattice(xi, yi + 1, zi), lattice(xi + 1, yi + 1, zi), u)
        let x01 = mix(lattice(xi, yi, zi + 1), lattice(xi + 1, yi, zi + 1), u)
        let x11 = mix(lattice(xi, yi + 1, zi + 1), lattice(xi + 1, yi + 1, zi + 1), u)
        return mix(mix(x00, x10, v), mix(x01, x11, v), w)
    }

    /// Fractal sum of `octaves` noise layers, each twice the frequency and half the amplitude; about [−1, 1].
    package static func fbm(_ x: Double, _ y: Double, _ z: Double, _ seed: UInt64, octaves: Int = 4) -> Double {
        var sum = 0.0, amp = 0.5, freq = 1.0, norm = 0.0
        for octave in 0..<max(1, octaves) {
            sum += amp * value(x * freq, y * freq, z * freq, seed &+ UInt64(octave))
            norm += amp
            amp *= 0.5
            freq *= 2
        }
        return sum / norm
    }

    /// A 32-bit seed for shaders and per-block streams derived from a show seed without drawing from its random stream.
    package static func derive(_ seed: UInt64, _ salt: UInt64) -> UInt64 {
        var h = seed ^ (salt &* 0x9E37_79B9_7F4A_7C15)
        h = (h ^ (h >> 30)) &* 0xBF58_476D_1CE4_E5B9
        h = (h ^ (h >> 27)) &* 0x94D0_49BB_1331_11EB
        return h ^ (h >> 31)
    }
}
