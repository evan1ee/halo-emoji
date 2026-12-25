#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// How a glyph is bent out of its own shape (`emoji.flex`, registry revision 28, ADR-0046). Plain numbers between keys, so a pose
/// stays a pure function of time.
package struct CharacterFlex: Sendable, Equatable {
    /// Arches the glyph from its foot: 1 leans its top far right, −1 far left.
    package var bend = 0.0
    /// Puffs its middle out, or below 0 pinches it.
    package var bulge = 0.0
    /// Flattens it along `squashAngle` (radians) and widens it across, keeping its area; below 0 stretches it.
    package var squash = 0.0
    package var squashAngle = Double.pi / 2

    package init() {}

    /// The foot of a glyph in its square, which `bend` leaves where it is, and the height of the artwork above it.
    package static let foot = 0.89, height = 0.78
    /// Radians the top of the artwork has turned at `bend` 1.
    package static let arch = 1.25
    /// How much wider the middle is at `bulge` 1.
    package static let puff = 0.35

    /// Radians the glyph turns per side of its square, going up.
    package var curl: Double { bend * Self.arch / Self.height }

    /// Neither bent nor puffed: a squash alone is a plain transform (`squashed`).
    package var keepsShape: Bool { abs(bend) + abs(bulge) < 1e-3 }

    /// Room the drawn quad needs around the glyph's box, as a fraction of its side.
    package var margin: Double { abs(bend) * 0.4 + max(0, bulge) * 0.15 }

    /// Width of the row at `v` (0 top … 1 bottom of the square) as a multiple of its own.
    package func width(at v: Double) -> Double {
        1 + Self.puff * bulge * (abs(v - 0.5) < 0.5 ? cos(.pi * (v - 0.5)) : 0)
    }

    /// Folds the squash into a scale and a shear, which every renderer applies already: the shear about the glyph's middle first,
    /// then the scale.
    package func squashed(_ sx: inout Double, _ sy: inout Double, _ look: inout CharacterLook) {
        guard abs(squash) > 1e-4 else { return }
        let along = exp(-0.7 * squash), across = 1 / along, c = cos(squashAngle), s = sin(squashAngle)
        let a = along * c * c + across * s * s, b = (along - across) * c * s, d = along * s * s + across * c * c
        // [1 kx; ky 1] · [a b; b d], split again into a scale and a shear.
        let m11 = a + look.skewX * b, m12 = b + look.skewX * d, m21 = look.skewY * a + b, m22 = look.skewY * b + d
        guard abs(m11) > 0.05, abs(m22) > 0.05 else { return }
        (sx, sy) = (sx * m11, sy * m22)
        (look.skewX, look.skewY) = (m12 / m11, m21 / m22)
    }

    package func scaled(_ k: Double) -> Self {
        var out = self
        (out.bend, out.bulge, out.squash) = (bend * k, bulge * k, squash * k)
        return out
    }

    package static func mix(_ a: Self, _ b: Self, _ u: Double) -> Self {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * u }
        var out = Self()
        out.bend = m(a.bend, b.bend)
        out.bulge = m(a.bulge, b.bulge)
        out.squash = m(a.squash, b.squash)
        // A squash that fades in or out keeps its direction.
        out.squashAngle = abs(a.squash) < 1e-4 ? b.squashAngle : abs(b.squash) < 1e-4 ? a.squashAngle : m(a.squashAngle, b.squashAngle)
        return out
    }
}

/// A flex at a time, reached from the previous key with `ease`.
package struct CharacterFlexKey: Sendable, Equatable {
    package var time: Double
    package var flex: CharacterFlex
    package var ease: CharacterEase
}

/// How far a character's body is behind its feet (`emoji.jiggle`): a mass on a spring that follows the feet, worked out once when the
/// show is planned, so a frame needs no history.
package struct CharacterSway: Sendable, Equatable {
    package static let rate = 60.0
    /// How often the body swings a second, and the share of the critical damping that brings it to rest.
    static let frequency = 3.2, damping = 0.2
    /// Sides of the glyph's square the feet may move in a 240th of a second; more is a cut, which the body follows at once.
    static let cut = 0.5

    package var start: Double
    /// Body less feet, in sides of the glyph's square, `rate` times a second from `start`.
    package var offsets: [SIMD2<Float>]

    /// Follows the feet at `pose(t)`: where they are, and how large the glyph is, in the same unit. Only a move throws the body; growing
    /// on the spot does not.
    package init(from start: Double, to end: Double, pose: (Double) -> (feet: SIMD2<Double>, side: Double)) {
        let steps = 4, dt = 1 / (Self.rate * Double(steps)), w = 2 * Double.pi * Self.frequency
        let stiffness = w * w, drag = 2 * Self.damping * w
        var at = pose(start).feet, lag = SIMD2(0.0, 0.0), speed = SIMD2(0.0, 0.0), offsets = [SIMD2<Float>.zero]
        for i in 1...max(1, Int(((end - start) * Self.rate).rounded(.up)) * steps) {
            let next = pose(min(end, start + Double(i) * dt)), moved: SIMD2<Double> = (next.feet - at) / next.side
            at = next.feet
            if (moved * moved).sum() <= Self.cut * Self.cut {
                // In steps: Swift 6.3 cannot type-check it as one expression.
                lag -= moved
                let pull: SIMD2<Double> = lag * -stiffness
                let brake: SIMD2<Double> = (moved / dt - speed) * drag
                speed += (pull + brake) * dt
                lag += speed * dt
            }
            if i % steps == 0 { offsets.append(SIMD2<Float>(lag)) }
        }
        (self.start, self.offsets) = (start, offsets)
    }

    package func offset(at time: Double) -> SIMD2<Double> {
        let x = max(0, (time - start) * Self.rate), i = Int(x)
        guard i + 1 < offsets.count else { return offsets.last.map { SIMD2<Double>($0) } ?? .zero }
        let a = SIMD2<Double>(offsets[i]), b = SIMD2<Double>(offsets[i + 1])
        return a + (b - a) * (x - Double(i))
    }
}

extension CharacterTrack {
    /// The flex at `time`, from the flex keys.
    package func flex(at time: Double) -> CharacterFlex {
        guard let first = flexes.first else { return CharacterFlex() }
        if time <= first.time { return first.flex }
        for i in 1..<flexes.count where time < flexes[i].time {
            let a = flexes[i - 1], b = flexes[i]
            return .mix(a.flex, b.flex, b.ease.evaluate((time - a.time) / max(b.time - a.time, 1e-9)))
        }
        return flexes[flexes.count - 1].flex
    }

    /// Lets the body follow the feet as loosely as `amount` (0 … 1) says, on a stage of `size`. Once, when everything that moves the
    /// character is known.
    package mutating func loosen(_ amount: Double, on size: CGSize) {
        guard amount > 0 else { return }
        let side = max(1, CharacterPose.side(on: size))
        let still = self
        var swing = CharacterSway(from: start, to: end) { time in
            guard let pose = still.pose(at: time) else { return (.zero, side) }
            return (SIMD2(pose.x * size.width, pose.y * size.height), side * max(0.2, abs(pose.scaleY)))
        }
        for i in swing.offsets.indices { swing.offsets[i] *= Float(amount) }
        sway = swing
    }

    /// A body behind its feet: to the side it bends, up or down it stretches.
    func swing(_ flex: inout CharacterFlex, _ sx: inout Double, _ sy: inout Double, rotation: Double, flipped: Bool, at time: Double) {
        guard let sway else { return }
        let far = sway.offset(at: time), c = cos(rotation), s = sin(rotation)
        let side = (far.x * c + far.y * s) * (flipped ? -1 : 1), down = far.y * c - far.x * s
        flex.bend += 0.9 * tanh(1.6 * side)
        let k = 1 + 0.32 * tanh(1.6 * down)
        (sx, sy) = (sx * k, sy / k)
    }
}
