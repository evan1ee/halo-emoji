#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// What a particle of kind `.chain` draws: one jointed body (`visual.chains`, ADR-0038), already worked out.
extension EffectScript.Particle {
    package struct Chain: Sendable, Equatable {
        package enum Look: String, Sendable, CaseIterable {
            case string, rope, ribbon, links, tail

            /// Design points across, when the recipe does not say.
            package var width: Double {
                switch self {
                case .string: 1.6
                case .rope: 6
                case .ribbon: 13
                case .links: 9
                case .tail: 15
                }
            }
        }

        package var look: Look
        /// The colour at the free end; the particle's own is at the held end.
        package var tip: EffectColor
        package var width: Double
        package var tipWidth: Double
        /// Places of all joints, `joints` a sample, `ChainSolver.step` apart.
        package var points: [SIMD2<Float>]
        package var joints: Int
        /// How much of it shows, a sample each.
        package var opacity: [Float]

        /// The joints at `age`, from the held end.
        package func line(at age: Double) -> [CGPoint] {
            let last = points.count / joints - 1
            guard last >= 0 else { return [] }
            let u = min(max(age / ChainSolver.step, 0), Double(last)), i = min(Int(u), max(0, last - 1)), f = Float(u - Double(i)), j = min(i + 1, last)
            return (0..<joints).map { k in
                let a = points[i * joints + k], b = points[j * joints + k], p = a + (b - a) * f
                return CGPoint(x: Double(p.x), y: Double(p.y))
            }
        }

        /// `line` as a smooth curve: `parts` pieces a link. `links` keeps its corners, which are where it bends.
        package func curve(at age: Double, parts: Int = 3) -> [CGPoint] {
            let line = line(at: age)
            guard look != .links, line.count > 2, parts > 1 else { return line }
            var out: [CGPoint] = []
            out.reserveCapacity((line.count - 1) * parts + 1)
            for i in 0..<(line.count - 1) {
                let b = line[i], c = line[i + 1]
                let a = i > 0 ? line[i - 1] : CGPoint(x: 2 * b.x - c.x, y: 2 * b.y - c.y)
                let d = i + 2 < line.count ? line[i + 2] : CGPoint(x: 2 * c.x - b.x, y: 2 * c.y - b.y)
                for k in 0..<parts {
                    let u = Double(k) / Double(parts), u2 = u * u, u3 = u2 * u
                    func through(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                        0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u2 + (3 * b - a - 3 * c + d) * u3)
                    }
                    out.append(CGPoint(x: through(a.x, b.x, c.x, d.x), y: through(a.y, b.y, c.y, d.y)))
                }
            }
            out.append(line[line.count - 1])
            return out
        }

        package func shown(at age: Double) -> Double {
            guard !opacity.isEmpty else { return 1 }
            let u = min(max(age / ChainSolver.step, 0), Double(opacity.count - 1)), i = Int(u), j = min(i + 1, opacity.count - 1)
            return Double(opacity[i]) + (Double(opacity[j]) - Double(opacity[i])) * (u - Double(i))
        }
    }
}
