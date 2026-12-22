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

/// Outlines both the Canvas renderer and the figure shapes draw.
package enum ShapeOutlines {
    /// A heart `size` wide, its point down, centred on the origin.
    package static func heart(_ size: Double) -> ShapePath {
        let s = size / 2
        var path = ShapePath()
        path.move(to: CGPoint(x: 0, y: s * 0.95))
        path.addCurve(to: CGPoint(x: -s, y: -s * 0.15), control1: CGPoint(x: -s * 0.25, y: s * 0.65), control2: CGPoint(x: -s, y: s * 0.3))
        path.addCurve(to: CGPoint(x: 0, y: -s * 0.55), control1: CGPoint(x: -s, y: -s * 0.85), control2: CGPoint(x: -s * 0.15, y: -s * 0.95))
        path.addCurve(to: CGPoint(x: s, y: -s * 0.15), control1: CGPoint(x: s * 0.15, y: -s * 0.95), control2: CGPoint(x: s, y: -s * 0.85))
        path.addCurve(to: CGPoint(x: 0, y: s * 0.95), control1: CGPoint(x: s, y: s * 0.3), control2: CGPoint(x: s * 0.25, y: s * 0.65))
        path.closeSubpath()
        return path
    }

    /// The six-armed outline of a crystalline snowflake `side` in radius.
    package static func crystal(_ variant: EffectShapeVariants.Flake, side: Double) -> ShapePath {
        var crystal = ShapePath()
        switch variant {
        case .stellarPlate:
            // Hexagonal stellar plate: delicate inner hexagon + 6 slender tipped rays.
            for arm in 0..<6 {
                let a0 = Double(arm) * .pi / 3
                let a1 = Double(arm + 1) * .pi / 3
                let hexR = side * 0.42
                crystal.move(to: CGPoint(x: cos(a0) * hexR, y: sin(a0) * hexR))
                crystal.addLine(to: CGPoint(x: cos(a1) * hexR, y: sin(a1) * hexR))
                crystal.move(to: .zero)
                crystal.addLine(to: CGPoint(x: cos(a0) * side, y: sin(a0) * side))
                let tipBase = CGPoint(x: cos(a0) * side * 0.74, y: sin(a0) * side * 0.74)
                let tipLen = side * 0.22
                for branchSide in [-1.0, 1.0] {
                    let bAngle = a0 + branchSide * 0.58
                    crystal.move(to: tipBase)
                    crystal.addLine(to: CGPoint(x: tipBase.x + cos(bAngle) * tipLen, y: tipBase.y + sin(bAngle) * tipLen))
                }
            }
        case .fern:
            // Fern-like 6-arm crystal with dual branch tiers.
            for arm in 0..<6 {
                let angle = Double(arm) * .pi / 3
                crystal.move(to: .zero)
                crystal.addLine(to: CGPoint(x: cos(angle) * side, y: sin(angle) * side))
                for (frac, bScale) in [(0.44, 0.28), (0.74, 0.21)] {
                    let base = CGPoint(x: cos(angle) * side * frac, y: sin(angle) * side * frac)
                    let bLen = side * bScale
                    for branchSide in [-1.0, 1.0] {
                        let bAngle = angle + branchSide * 0.62
                        crystal.move(to: base)
                        crystal.addLine(to: CGPoint(x: base.x + cos(bAngle) * bLen, y: base.y + sin(bAngle) * bLen))
                    }
                }
            }
        case .dendrite:
            // Classic 6-arm dendrite with angled chevron branches.
            for arm in 0..<6 {
                let angle = Double(arm) * .pi / 3
                let tip = CGPoint(x: cos(angle) * side, y: sin(angle) * side)
                crystal.move(to: .zero)
                crystal.addLine(to: tip)
                let mid = CGPoint(x: cos(angle) * side * 0.58, y: sin(angle) * side * 0.58)
                let branchLen = side * 0.34
                for branchSide in [-1.0, 1.0] {
                    let bAngle = angle + branchSide * 0.62
                    crystal.move(to: mid)
                    crystal.addLine(to: CGPoint(x: mid.x + cos(bAngle) * branchLen, y: mid.y + sin(bAngle) * branchLen))
                }
            }
        }
        return crystal
    }
}
