#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// One filled blade of something that opens: a petal, leaf, feather, fan panel or ice crystal (registry 23, `module.shapes.bloom`
/// and `.unfold`). Where it lies is a closed-form function of show time, so any moment can be drawn at once.
extension EffectScript.Particle {
    package struct Blade: Sendable, Equatable {
        package enum Form: String, Sendable, Decodable, CaseIterable {
            case petal, leaf, feather, panel, crystal

            /// Breadth as a share of the length, when the recipe does not say.
            package var breadth: Double {
                switch self {
                case .petal: 0.55
                case .leaf: 0.36
                case .feather: 0.17
                case .panel: 0.3
                case .crystal: 0.42
                }
            }

            /// Half the breadth at `u` (0 at the hinge, 1 at the tip), 1 at its widest. The compositor's shader has the same curves.
            package func profile(_ u: Double) -> Double {
                let u = min(max(u, 0), 1)
                switch self {
                case .petal: return 1.5 * pow(u, 0.7) * max(0, 1 - pow(u, 3.5)).squareRoot()
                case .leaf: return pow(max(0, sin(.pi * pow(u, 0.78))), 1.15)
                case .feather:
                    let s = min(max((u - 0.02) / 0.26, 0), 1)
                    return (0.12 + 0.88 * s * s * (3 - 2 * s)) * max(0, 1 - pow(u, 7)).squareRoot()
                case .panel: return u
                case .crystal: return min(min(0.3 + u * 1.1, 1), (1 - u) * 3.2)
                }
            }
        }

        package enum Hinge: Sendable, Equatable {
            /// Around a centre, seen from `tilt` radians off straight above. `lift` is how far it still rises when open.
            case bloom(around: Double, lift: Double, tilt: Double)
            /// In the plane of the screen, from heading `folded` to heading `open`. A wing's feathers sit `arm` points along the
            /// heading `armFolded` to `armOpen`.
            case unfold(folded: Double, open: Double, arm: Double, armFolded: Double, armOpen: Double)
        }

        package var form: Form
        package var hinge: Hinge
        /// The colour at the tip; the particle's own is at the hinge.
        package var tip: EffectColor
        package var length: Double
        package var breadth: Double
        /// Sideways curve of the middle, as a share of the length.
        package var bend: Double
        /// How far open over show time (0 closed, 1 open), read `lag` seconds late.
        package var open: EffectCurve
        package var lag: Double
        /// Beat of an open blade: radians (or lift) either way, and beats per second.
        package var flap: Double
        package var flapRate: Double
        package var flapPhase: Double

        /// Places relative to the hinge, points.
        package struct Pose: Sendable, Equatable {
            package var base: CGPoint
            package var middle: CGPoint
            package var tip: CGPoint
            package var halfBreadth: Double
            /// 1 lying open to the viewer, 0 seen edge on.
            package var facing: Double
            /// Toward the viewer, for the drawing order.
            package var depth: Double

            package init(base: CGPoint, middle: CGPoint, tip: CGPoint, halfBreadth: Double, facing: Double, depth: Double) {
                (self.base, self.middle, self.tip) = (base, middle, tip)
                (self.halfBreadth, self.facing, self.depth) = (halfBreadth, facing, depth)
            }
        }

        package func pose(at time: Double, age: Double) -> Pose {
            let o = min(max(open.value(at: time - lag), -0.1), 1.25)
            let beat = flap == 0 ? 0 : flap * sin(2 * .pi * flapRate * time - flapPhase) * min(max(o, 0), 1)
            let born = min(max(age / 0.25, 0), 1), grown = 1 - pow(1 - born, 3)
            let half = breadth / 2 * grown
            switch hinge {
            case let .bloom(around, lift, tilt):
                // Two straight halves: upright and leaning inward as a bud, then out and over.
                // Seen from the side they curl less: a petal curling over toward the viewer would fold onto itself.
                let curl = 0.35 * (1 - 0.75 * sin(tilt))
                let low = 1.5 + (lift + curl - 1.5) * o + beat, high = 1.9 + (lift - curl - 1.9) * o + beat * 1.6
                let l = length * grown / 2
                let mr = l * cos(low), mz = l * sin(low), tr = mr + l * cos(high), tz = mz + l * sin(high)
                func seen(_ r: Double, _ z: Double) -> (CGPoint, Double) {
                    let x = r * cos(around), y = r * sin(around)
                    return (CGPoint(x: x, y: y * cos(tilt) - z * sin(tilt)), y * sin(tilt) + z * cos(tilt))
                }
                let (m, depth) = seen(mr, mz), (t, _) = seen(tr, tz)
                let side = CGPoint(x: -sin(around), y: cos(around) * cos(tilt))
                // The bend is across the blade, so it turns with it.
                let middle = CGPoint(x: m.x + side.x * bend * length * grown, y: m.y + side.y * bend * length * grown)
                let flat = min(1, hypot(t.x, t.y) / max(length * grown, 1e-6))
                return Pose(base: .zero, middle: middle, tip: t, halfBreadth: half * (0.45 + 0.55 * min(max(o, 0), 1)), facing: flat, depth: depth)
            case let .unfold(folded, opened, arm, armFolded, armOpen):
                let heading = folded + (opened - folded) * o + beat, armHeading = armFolded + (armOpen - armFolded) * o + beat
                let l = length * grown * (0.55 + 0.45 * min(max(o, 0), 1))
                let reach = arm * grown * min(max(o, 0), 1)
                let base = CGPoint(x: cos(armHeading) * reach, y: sin(armHeading) * reach)
                let dx = cos(heading), dy = sin(heading)
                return Pose(base: base, middle: CGPoint(x: base.x + dx * l / 2 - dy * bend * l, y: base.y + dy * l / 2 + dx * bend * l),
                            tip: CGPoint(x: base.x + dx * l, y: base.y + dy * l), halfBreadth: half * (0.5 + 0.5 * min(max(o, 0), 1)),
                            facing: 1, depth: 0)
            }
        }

        /// It appears at once and fades over its last moments.
        package static func opacity(age: Double, life: Double) -> Double {
            min(1, max(0, age / 0.08)) * min(1, max(0, (life - age) / min(0.35, life * 0.25)))
        }
    }
}
