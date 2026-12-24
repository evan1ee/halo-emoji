import SwiftUI
import HaloFXCore
import HaloFXDraw

/// Soft shapes on Canvas.
extension EffectSoftShape {
    /// Draws exactly what the Canvas renderer drew before shapes existed (same paths, styles and gradients).
    package static func draw(_ shapes: [Self], in context: GraphicsContext) {
        for shape in shapes {
            if case let .fade(stop) = shape.fill, let first = shape.points.first {
                // Four strokes, one inside the other, add up to about the falloff the GPU evaluates.
                var path = Path()
                path.move(to: first)
                for point in shape.points.dropFirst() { path.addLine(to: point) }
                for (width, share) in [(0.85, 0.1), (0.6, 0.2), (0.38, 0.3), (0.18, 0.4)] {
                    context.stroke(path, with: .color(stop.color.swiftUI.opacity(stop.alpha * share)),
                                   style: StrokeStyle(lineWidth: shape.radius * 2 * width, lineCap: .round, lineJoin: .round))
                }
                continue
            }
            if let first = shape.points.first, case let .solid(stop) = shape.fill {
                var path = Path()
                path.move(to: first)
                for point in shape.points.dropFirst() { path.addLine(to: point) }
                if shape.closed, let ramp = shape.ramp {
                    path.closeSubpath()
                    let base = stop.color.swiftUI.opacity(stop.alpha)
                    let gradient = Gradient(stops: [
                        .init(color: base.opacity(ramp.alpha0), location: 0),
                        .init(color: base.opacity(ramp.alpha1), location: max(0.001, ramp.at1)),
                        .init(color: base.opacity(ramp.alpha2), location: max(ramp.at1 + 0.001, ramp.at2)),
                        .init(color: base.opacity(0), location: 1),
                    ])
                    if ramp.radial {
                        context.fill(path, with: .radialGradient(gradient, center: ramp.from, startRadius: 0,
                                                                 endRadius: hypot(ramp.to.x - ramp.from.x, ramp.to.y - ramp.from.y)))
                    } else {
                        context.fill(path, with: .linearGradient(gradient, startPoint: ramp.from, endPoint: ramp.to))
                    }
                    continue
                }
                if shape.closed {
                    path.closeSubpath()
                    context.fill(path, with: .color(stop.color.swiftUI.opacity(stop.alpha)))
                    continue
                }
                context.stroke(path, with: .color(stop.color.swiftUI.opacity(stop.alpha)),
                               style: StrokeStyle(lineWidth: shape.radius * 2, lineCap: .round, lineJoin: .round))
                continue
            }
            switch shape.fill {
            case let .solid(stop):
                if shape.isDisc {
                    context.fill(circle(shape.from, shape.radius), with: .color(stop.color.swiftUI.opacity(stop.alpha)))
                } else {
                    var path = Path()
                    path.move(to: shape.from)
                    path.addLine(to: shape.to)
                    context.stroke(path, with: .color(stop.color.swiftUI.opacity(stop.alpha)),
                                   style: StrokeStyle(lineWidth: shape.radius * 2, lineCap: .round))
                }
            case let .radial(inner, mid):
                let gradient = Gradient(colors: [inner.color.swiftUI.opacity(inner.alpha), mid.color.swiftUI.opacity(mid.alpha), mid.color.swiftUI.opacity(0)])
                context.fill(circle(shape.from, shape.radius),
                             with: .radialGradient(gradient, center: shape.from, startRadius: 0, endRadius: shape.radius))
            case let .soft(stop, billow):
                EffectAdvanced.softDisc(shape.from, radius: shape.radius, color: stop.color.swiftUI, alpha: stop.alpha, mid: billow ? 0.5 : nil,
                                        in: context)
            case let .night(stop):
                let a = stop.alpha
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: stop.color.swiftUI.opacity(a * EffectSoftShape.nightStops.0), location: 0.0),
                        .init(color: stop.color.swiftUI.opacity(a * EffectSoftShape.nightStops.1), location: 0.55),
                        .init(color: stop.color.swiftUI.opacity(a * EffectSoftShape.nightStops.2), location: 0.88),
                        .init(color: stop.color.swiftUI.opacity(a * EffectSoftShape.nightStops.3), location: 1.0),
                    ]),
                    center: shape.from, startRadius: shape.radius * 0.08, endRadius: shape.radius))
            case let .fade(stop):
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(colors: [stop.color.swiftUI.opacity(stop.alpha), stop.color.swiftUI.opacity(0)]),
                    center: shape.from, startRadius: 0, endRadius: shape.radius))
            case let .puff(stop, sprite, rotation, _, _):
                var puff = context
                puff.opacity *= stop.alpha
                puff.addFilter(.colorMultiply(stop.color.swiftUI))
                puff.translateBy(x: shape.from.x, y: shape.from.y)
                puff.rotate(by: .radians(rotation))
                let r = shape.radius
                puff.draw(EffectPuffSprites.images[SpriteSheets.puffLayer(sprite)], in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
            case let .lens(stop):
                let a = stop.alpha
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: stop.color.swiftUI.opacity(a * 0.65), location: 0.0),
                        .init(color: stop.color.swiftUI.opacity(a * 0.50), location: 0.58),
                        .init(color: stop.color.swiftUI.opacity(a * 0.16), location: 0.84),
                        .init(color: stop.color.swiftUI.opacity(0), location: 1.0),
                    ]),
                    center: shape.from, startRadius: 0, endRadius: shape.radius))
            }
        }
    }

    package static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
