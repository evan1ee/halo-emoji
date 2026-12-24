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

// The uniform blocks a GPU reads, one layout for every backend.

/// GPU representation of one 2D dynamic point light (48 bytes, 16-byte aligned).
package struct PointLightGPU {
    package var posRadius: SIMD4<Float>      // (x, y, radius, falloff)
    package var colorIntensity: SIMD4<Float> // (r, g, b, intensity)
    package var rimPad: SIMD4<Float>         // (rim, 0, 0, 0)

    package init(posRadius: SIMD4<Float>, colorIntensity: SIMD4<Float>, rimPad: SIMD4<Float>) {
        self.posRadius = posRadius
        self.colorIntensity = colorIntensity
        self.rimPad = rimPad
    }
}

/// Fixed-size uniform block for up to 8 active 2D point lights per frame.
package struct LightUniforms {
    package var count: UInt32 = 0
    package var pad0: UInt32 = 0
    package var pad1: UInt32 = 0
    package var pad2: UInt32 = 0
    package var l0 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l1 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l2 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l3 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l4 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l5 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l6 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)
    package var l7 = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)

    package init(count: UInt32 = 0, pad0: UInt32 = 0, pad1: UInt32 = 0, pad2: UInt32 = 0, l0: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l1: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l2: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l3: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l4: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l5: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l6: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero), l7: PointLightGPU = PointLightGPU(posRadius: .zero, colorIntensity: .zero, rimPad: .zero)) {
        self.count = count
        self.pad0 = pad0
        self.pad1 = pad1
        self.pad2 = pad2
        self.l0 = l0
        self.l1 = l1
        self.l2 = l2
        self.l3 = l3
        self.l4 = l4
        self.l5 = l5
        self.l6 = l6
        self.l7 = l7
    }
}

/// GPU uniform struct for emoji sprite / UV-clipped shatter fragment quad.
package struct SpriteUniforms {
    package var viewport: SIMD2<Float>
    package var center: SIMD2<Float>
    package var size: SIMD2<Float>
    package var anchor: SIMD2<Float>
    package var scale: SIMD2<Float>
    package var rotation: Float
    package var opacity: Float
    package var tint: SIMD4<Float>
    package var uvRect: SIMD4<Float> // (uMin, vMin, uMax, vMax)
    /// `CharacterLook` (registry revision 19): (skewX, skewY, margin, time), (tintAmount, glow, blur, wave),
    /// (melt, `CharacterFlex.curl`, bulge, 0), tint colour, aura colour. All zero draws the plain glyph.
    package var look0: SIMD4<Float> = .zero
    package var look1: SIMD4<Float> = .zero
    package var look2: SIMD4<Float> = .zero
    package var tintColor: SIMD4<Float> = .zero
    package var glowColor: SIMD4<Float> = .zero
    /// The streak of a fast glyph (`CharacterShutter`): how far its picture moves while the shutter is open, at its corner and more
    /// per unit of u and of v, in units of the picture; then its length in pixels and how far the quad grows. All zero: none.
    package var smear0: SIMD4<Float> = .zero // (at, per u)
    package var smear1: SIMD4<Float> = .zero // (per v, pixels, growth)

    package mutating func apply(_ look: CharacterLook, time: Double) {
        guard !look.isPlain else { return }
        look0 = SIMD4(Float(look.skewX), Float(look.skewY), Float(look.margin), Float(time.truncatingRemainder(dividingBy: 600)))
        look1 = SIMD4(Float(look.tintAmount), Float(look.glow), Float(look.blur), Float(look.wave))
        look2.x = Float(look.melt)
        tintColor = SIMD4(Float(look.tint.red), Float(look.tint.green), Float(look.tint.blue), Float(look.tint.opacity))
        glowColor = SIMD4(Float(look.glowColor.red), Float(look.glowColor.green), Float(look.glowColor.blue),
                          Float(look.glowColor.opacity))
    }

    package mutating func apply(_ flex: CharacterFlex) {
        guard !flex.keepsShape else { return }
        look0.z += Float(flex.margin)
        look2.y = Float(flex.curl)
        look2.z = Float(flex.bulge)
    }

    package init(viewport: SIMD2<Float>, center: SIMD2<Float>, size: SIMD2<Float>, anchor: SIMD2<Float>, scale: SIMD2<Float>, rotation: Float, opacity: Float, tint: SIMD4<Float>, uvRect: SIMD4<Float>, look0: SIMD4<Float> = .zero, look1: SIMD4<Float> = .zero, look2: SIMD4<Float> = .zero, tintColor: SIMD4<Float> = .zero, glowColor: SIMD4<Float> = .zero) {
        self.viewport = viewport
        self.center = center
        self.size = size
        self.anchor = anchor
        self.scale = scale
        self.rotation = rotation
        self.opacity = opacity
        self.tint = tint
        self.uvRect = uvRect
        self.look0 = look0
        self.look1 = look1
        self.look2 = look2
        self.tintColor = tintColor
        self.glowColor = glowColor
    }
}

/// GPU uniform struct for generator / distortion / color passes.
package struct PassUniforms {
    package var viewport: SIMD2<Float>
    package var center: SIMD2<Float>
    package var kind: Float
    package var radius: Float
    package var strength: Float
    package var width: Float
    package var time: Float
    package var seed: Float
    package var scale: Float
    package var pad0: Float
    package var colorA: SIMD4<Float>
    package var colorB: SIMD4<Float>

    package init(viewport: SIMD2<Float>, center: SIMD2<Float>, kind: Float, radius: Float, strength: Float, width: Float, time: Float, seed: Float, scale: Float, pad0: Float, colorA: SIMD4<Float>, colorB: SIMD4<Float>) {
        self.viewport = viewport
        self.center = center
        self.kind = kind
        self.radius = radius
        self.strength = strength
        self.width = width
        self.time = time
        self.seed = seed
        self.scale = scale
        self.pad0 = pad0
        self.colorA = colorA
        self.colorB = colorB
    }
}
