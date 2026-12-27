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

/// The streak an emoji leaves on one frame: how far its picture moves on screen while a shutter is open (ADR-0045). Worked out
/// from the plan alone, so a frame is still a function of plan and time, whatever frames were drawn before it.
package enum CharacterShutter {
    /// How long the shutter is open, half before the frame's time and half after: one frame at 60 a second, so the streaks of two
    /// frames in a row meet.
    package static let open = 1.0 / 60
    /// Points an emoji moves in that time before it streaks at all, and from which it does so in full. The eye follows anything
    /// slower, and it must stay crisp.
    package static let slow = 3.0, fast = 9.0
    /// A move with more than this share of its way in a quarter of the time is a cut: it leaves no streak.
    package static let cut = 0.85

    /// `p` goes to `x * p.x + y * p.y + at`.
    struct Affine {
        var x = SIMD2(1.0, 0.0), y = SIMD2(0.0, 1.0), at = SIMD2(0.0, 0.0)

        func callAsFunction(_ p: SIMD2<Double>) -> SIMD2<Double> { turned(p) + at }
        /// Without the shift.
        func turned(_ p: SIMD2<Double>) -> SIMD2<Double> { x * p.x + y * p.y }
        /// `self` after `first`.
        func after(_ first: Affine) -> Affine { Affine(x: turned(first.x), y: turned(first.y), at: self(first.at)) }
        /// Undoes `turned`; nil when flat.
        var back: Affine? {
            let d = x.x * y.y - x.y * y.x
            guard abs(d) > 1e-9 else { return nil }
            return Affine(x: SIMD2(y.y / d, -x.y / d), y: SIMD2(-y.x / d, x.x / d))
        }
    }

    /// From the stage to the screen, in pixels: the parallax of the thing's plane, then the camera. Shake is left out: it is meant to jolt.
    static func view(_ script: EffectScript, _ depth: Double?, at time: Double, size: CGSize, scale: Double) -> Affine {
        var out = Affine()
        if let place = EffectScript.Parallax(script.camera, at: time, size: size)?.place(depth) {
            out = Affine(x: SIMD2(place.scale, 0), y: SIMD2(0, place.scale), at: SIMD2(place.offset.dx, place.offset.dy) * scale)
        }
        guard let camera = script.camera else { return out }
        let zoom = max(0.25, camera.zoom.value(at: time)), roll = camera.roll.value(at: time)
        let middle = SIMD2(size.width, size.height) * (scale / 2)
        let pan = SIMD2(camera.panX.value(at: time) * size.width, camera.panY.value(at: time) * size.height) * scale
        var seen = Affine(x: SIMD2(cos(roll), sin(roll)) * zoom, y: SIMD2(-sin(roll), cos(roll)) * zoom)
        seen.at = middle - seen.turned(middle + pan)
        return seen.after(out)
    }

    /// From a place in the glyph's picture, 0 to 1, to the stage in pixels: what the sprite's vertex shader does.
    static func quad(_ u: SpriteUniforms) -> Affine {
        let size = SIMD2<Double>(u.size), scale = SIMD2<Double>(u.scale), skew = SIMD2(Double(u.look0.x), Double(u.look0.y))
        let c = cos(Double(u.rotation)), s = sin(Double(u.rotation))
        let turn = Affine(x: SIMD2(c, s), y: SIMD2(-s, c), at: SIMD2<Double>(u.center))
        var box = Affine(x: SIMD2(size.x, skew.y * size.x) * scale, y: SIMD2(skew.x * size.y, size.y) * scale)
        let middle = (SIMD2(0.5, 0.5) - SIMD2<Double>(u.anchor)) * size * scale
        box.at = middle - box.turned(SIMD2(0.5, 0.5))
        return turn.after(box)
    }

    /// The middle and the outline of a glyph, where its movement is judged.
    static let marks = [SIMD2(0.5, 0.5), SIMD2(0.11, 0.5), SIMD2(0.89, 0.5), SIMD2(0.5, 0.11), SIMD2(0.5, 0.89)]

    /// The way of one glyph through the shutter, from its places on screen at even moments. `pixels`: the longest way of a mark.
    static func way(_ places: [Affine]) -> (pixels: Double, isCut: Bool) {
        func far(_ a: Affine, _ b: Affine) -> Double {
            marks.map { let d = b($0) - a($0); return (d.x * d.x + d.y * d.y).squareRoot() }.max() ?? 0
        }
        let whole = far(places[0], places[places.count - 1])
        let most = zip(places, places.dropFirst()).map { far($0, $1) }.max() ?? 0
        return (whole, most > cut * whole)
    }

    /// The share of a move of `points` that shows as a streak.
    package static func share(_ points: Double) -> Double {
        let t = min(1, max(0, (points - slow) / (fast - slow)))
        return t * t * (3 - 2 * t)
    }

    /// Gives `u` its streak. `at`: the same glyph's uniforms and view at a time, nil while it is not there.
    static func smear(_ u: inout SpriteUniforms, view: Affine, at time: Double, scale: Double,
                      _ at: (Double) -> (uniforms: SpriteUniforms, view: Affine)?) {
        let now = view.after(quad(u))
        func place(_ share: Double) -> Affine {
            guard var there = at(time + share * open) else { return now }
            // A glyph turned over between two frames does not pass through its mirror image.
            for i in 0..<2 where (there.uniforms.scale[i] < 0) != (u.scale[i] < 0) { there.uniforms.scale[i] *= -1 }
            return there.view.after(quad(there.uniforms))
        }
        let first = place(-0.5), last = place(0.5)
        guard way([first, last]).pixels > slow * scale, let back = now.back else { return }
        let (pixels, isCut) = way([first, place(-0.25), now, place(0.25), last])
        let share = share(pixels / scale)
        guard !isCut, share > 0.01 else { return }
        // Where the picture's point now under a pixel came from and goes to, in the picture's own measure.
        func moved(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> SIMD2<Float> { SIMD2<Float>(back.turned(b - a) * -share) }
        let (at, x, y) = (moved(first.at, last.at), moved(first.x, last.x), moved(first.y, last.y))
        u.smear0 = SIMD4(at.x, at.y, x.x, x.y)
        // The quad grows by half the streak, so no end of it is cut off.
        let reach = [SIMD2<Float>(0, 0), SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1)].map { p -> Float in
            let d = at + x * p.x + y * p.y
            return max(abs(d.x), abs(d.y))
        }.max() ?? 0
        u.smear1 = SIMD4(y.x, y.y, Float(pixels * share), min(reach / 2, 2))
    }

    /// The length of the streak a character leaves on the frame at `time`, points; 0 for none.
    package static func streak(_ track: CharacterTrack, in script: EffectScript, at time: Double, size: CGSize) -> Double {
        var plain = script
        plain.characters = [track]
        plain.characters[0].ghost = nil
        (plain.lights, plain.emojiFragments) = ([], [])
        let drawn = FrameRules.sprites(plain, at: time, size: size, offset: .zero, scale: 1, viewport: SIMD2(1, 1), shutter: true)
        return Double(drawn.first { !$0.unlit }?.uniforms.smear1.z ?? 0)
    }
}
