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

/// GPU instance struct for shapes/particles (80 bytes, 16-byte aligned).
package struct ShapeInstance {
    package var from: SIMD2<Float>
    package var to: SIMD2<Float>
    package var radius: Float
    package var kind: Float       // 0 solid, 1 radial, 2 profile, 3 night, 4 polygon, 5 puff, 6 ring, 7 star, 8 flame, 9 gradient polygon, 10–14 elemental materials, 15 blade, 16 chain
    package var pad: SIMD2<Float> // polyline (start, count) OR (rotation, aspect/frame)
    package var inner: SIMD4<Float>
    package var mid: SIMD4<Float>
    package var extra: SIMD4<Float> // (hdrGain, a `lapping` puff's reach, lit, its strength: 0 for others)

    package init(from: SIMD2<Float>, to: SIMD2<Float>, radius: Float, kind: Float, pad: SIMD2<Float>, inner: SIMD4<Float>, mid: SIMD4<Float>, extra: SIMD4<Float>) {
        self.from = from
        self.to = to
        self.radius = radius
        self.kind = kind
        self.pad = pad
        self.inner = inner
        self.mid = mid
        self.extra = extra
    }
}
