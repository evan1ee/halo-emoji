import SwiftUI
import HaloFXDraw

/// A portable path as the Canvas renderer draws it.
extension Path {
    package init(_ shape: ShapePath) {
        self.init()
        for element in shape.elements {
            switch element {
            case let .move(to): move(to: to)
            case let .line(to): addLine(to: to)
            case let .quadCurve(to, control): addQuadCurve(to: to, control: control)
            case let .curve(to, c1, c2): addCurve(to: to, control1: c1, control2: c2)
            case .closeSubpath: closeSubpath()
            }
        }
    }
}
