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

/// The part of SwiftUI's `Path` the drawn figures use, without SwiftUI (ADR-0040). Ellipses and rectangles produce the
/// same elements as `Path` does, so outlines flatten to the same points.
package struct ShapePath: Sendable, Equatable {
    package enum Element: Sendable, Equatable {
        case move(to: CGPoint)
        case line(to: CGPoint)
        case quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
        case closeSubpath
    }

    package private(set) var elements: [Element] = []

    package init() {}

    package init(_ rect: CGRect) {
        elements = [.move(to: CGPoint(x: rect.minX, y: rect.minY)), .line(to: CGPoint(x: rect.maxX, y: rect.minY)),
                    .line(to: CGPoint(x: rect.maxX, y: rect.maxY)), .line(to: CGPoint(x: rect.minX, y: rect.maxY)), .closeSubpath]
    }

    /// Four cubic arcs from the right-hand point, as Core Graphics draws an ellipse.
    package init(ellipseIn rect: CGRect) {
        let k = 0.5522847498307933
        let (cx, cy, rx, ry) = (rect.midX, rect.midY, rect.width / 2, rect.height / 2)
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: cx + x * rx, y: cy + y * ry) }
        elements = [
            .move(to: point(1, 0)),
            .curve(to: point(0, 1), control1: point(1, k), control2: point(k, 1)),
            .curve(to: point(-1, 0), control1: point(-k, 1), control2: point(-1, k)),
            .curve(to: point(0, -1), control1: point(-1, -k), control2: point(-k, -1)),
            .curve(to: point(1, 0), control1: point(k, -1), control2: point(1, -k)),
            .closeSubpath,
        ]
    }

    package mutating func move(to point: CGPoint) { elements.append(.move(to: point)) }
    package mutating func addLine(to point: CGPoint) { elements.append(.line(to: point)) }
    package mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
        elements.append(.quadCurve(to: point, control: control))
    }
    package mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        elements.append(.curve(to: point, control1: control1, control2: control2))
    }
    package mutating func closeSubpath() { elements.append(.closeSubpath) }

    package func applying(_ t: ShapeTransform) -> ShapePath {
        var copy = self
        copy.elements = elements.map { element in
            switch element {
            case let .move(to): .move(to: t.apply(to))
            case let .line(to): .line(to: t.apply(to))
            case let .quadCurve(to, control): .quadCurve(to: t.apply(to), control: t.apply(control))
            case let .curve(to, c1, c2): .curve(to: t.apply(to), control1: t.apply(c1), control2: t.apply(c2))
            case .closeSubpath: .closeSubpath
            }
        }
        return copy
    }
}

/// The part of `CGAffineTransform` the figures use; `rotated` and `scaledBy` apply before the existing transform, as there.
package struct ShapeTransform: Sendable, Equatable {
    package var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0

    package init() {}
    package init(translationX x: Double, y: Double) { (tx, ty) = (x, y) }
    package init(scaleX x: Double, y: Double) { (a, d) = (x, y) }

    package func rotated(by angle: Double) -> ShapeTransform {
        let (s, k) = (sin(angle), cos(angle))
        var out = self
        (out.a, out.b, out.c, out.d) = (k * a + s * c, k * b + s * d, -s * a + k * c, -s * b + k * d)
        return out
    }

    package func scaledBy(x: Double, y: Double) -> ShapeTransform {
        var out = self
        (out.a, out.b, out.c, out.d) = (a * x, b * x, c * y, d * y)
        return out
    }

    package func apply(_ p: CGPoint) -> CGPoint { CGPoint(x: a * p.x + c * p.y + tx, y: b * p.x + d * p.y + ty) }
}
