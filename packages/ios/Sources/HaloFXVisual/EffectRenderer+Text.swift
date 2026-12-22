import SwiftUI
import HaloFXCore
import HaloFXDraw

/// Element-formed text (style A): the particles that assemble a message.
extension EffectRenderer {
    package static func drawTextParticle(_ particle: EffectScript.TextParticle, at time: TimeInterval, in context: GraphicsContext) {
        guard let current = particle.state(at: time), current.alpha > 0.01 else { return }
        let pos = current.position
        let prev = current.previous
        let side = particle.size * current.scale
        let alpha = current.alpha
        let age = time - particle.delay

        switch particle.shape {
        case .spark, .firefly:
            let dx = pos.x - prev.x, dy = pos.y - prev.y
            if dx * dx + dy * dy > 1.2 {
                var tail = Path()
                tail.move(to: prev)
                tail.addLine(to: pos)
                context.stroke(tail, with: .color(particle.color.swiftUI.opacity(alpha * 0.6)),
                               style: StrokeStyle(lineWidth: side * 0.72, lineCap: .round))
            }
            let glowRadius = side * 1.65
            let coreColor = age < 0.22 ? Color.white : particle.color.swiftUI
            context.fill(
                circle(pos, glowRadius),
                with: .radialGradient(
                    Gradient(colors: [coreColor.opacity(alpha), particle.color.swiftUI.opacity(alpha * 0.40), particle.color.swiftUI.opacity(0)]),
                    center: pos, startRadius: 0, endRadius: glowRadius
                )
            )
            context.fill(circle(pos, side * 0.55), with: .color(Color.white.opacity(alpha * 0.85)))

        case .balloon:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.rotate(by: .radians(0.10 * sin(time * 3 + particle.phase)))
            local.opacity = alpha
            let height = side * 1.22
            var string = Path()
            string.move(to: CGPoint(x: 0, y: height / 2))
            string.addQuadCurve(to: CGPoint(x: 0, y: height / 2 + side * 0.95),
                                control: CGPoint(x: side * 0.22, y: height / 2 + side * 0.48))
            local.stroke(string, with: .color(Color.white.opacity(0.35)), lineWidth: 0.75)
            local.fill(Path(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height)), with: .color(particle.color.swiftUI))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.28, y: -height * 0.34, width: side * 0.22, height: height * 0.30)),
                       with: .color(.white.opacity(0.45)))

        case .heart:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let beat = 1 + 0.07 * sin(time * 5 + particle.phase)
            local.scaleBy(x: beat, y: beat)
            let heart = Path(ShapeOutlines.heart(side * 1.15))
            local.fill(heart, with: .color(particle.color.swiftUI))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.32, y: -side * 0.28, width: side * 0.20, height: side * 0.13)),
                       with: .color(.white.opacity(0.42)))

        case .confetti:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            let flip = max(0.22, abs(cos(time * 6 + particle.phase)))
            local.scaleBy(x: 1, y: flip)
            local.fill(Path(CGRect(x: -side * 0.6, y: -side * 0.4, width: side * 1.2, height: side * 0.8)), with: .color(particle.color.swiftUI))

        case .petal:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * 0.35 * age + particle.phase))
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: -side * 0.72))
            petal.addQuadCurve(to: CGPoint(x: 0, y: side * 0.72), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            petal.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.72), control: CGPoint(x: -side * 0.75, y: -side * 0.1))
            local.fill(petal, with: .color(particle.color.swiftUI))

        case .leaf:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * 0.4 * age + particle.phase))
            var leaf = Path()
            leaf.move(to: CGPoint(x: 0, y: -side * 0.95))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: side * 0.95), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.95), control: CGPoint(x: -side * 0.75, y: side * 0.1))
            local.fill(leaf, with: .color(particle.color.swiftUI))

        case .flake:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(time * 0.8 + particle.phase))
            let radius = side * 0.78
            for arm in 0..<3 {
                var armContext = local
                armContext.rotate(by: .radians(Double(arm) * .pi / 3))
                var bar = Path()
                bar.move(to: CGPoint(x: -radius, y: 0))
                bar.addLine(to: CGPoint(x: radius, y: 0))
                armContext.stroke(bar, with: .color(particle.color.swiftUI), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
            local.fill(circle(.zero, radius * 0.28), with: .color(.white))

        case .star:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha * (0.65 + 0.35 * sin(time * particle.twinkleRate + particle.phase))
            local.rotate(by: .radians(particle.spin * 0.25 * age + particle.phase))
            var star = Path()
            for corner in 0..<8 {
                let angle = Double(corner) * .pi / 4 - .pi / 2
                let reach = corner.isMultiple(of: 2) ? side : side * 0.30
                let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                if corner == 0 { star.move(to: vertex) } else { star.addLine(to: vertex) }
            }
            star.closeSubpath()
            local.fill(star, with: .color(particle.color.swiftUI))
            local.fill(circle(.zero, side * 0.2), with: .color(.white.opacity(0.9)))

        case .bubble:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let radius = side * 0.85
            let ball = circle(.zero, radius)
            local.fill(ball, with: .color(particle.color.swiftUI.opacity(0.16)))
            local.stroke(ball, with: .color(particle.color.swiftUI.opacity(0.75)), lineWidth: 1)
            local.fill(Path(ellipseIn: CGRect(x: -radius * 0.55, y: -radius * 0.58, width: radius * 0.40, height: radius * 0.26)),
                       with: .color(.white.opacity(0.8)))

        case .butterfly:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let flap = 0.28 + 0.72 * abs(sin(time * 9 + particle.phase))
            var wings = local
            wings.scaleBy(x: flap, y: 1)
            for dir in [-1.0, 1.0] {
                let wing = Path(ellipseIn: CGRect(x: dir < 0 ? -side : 0, y: -side * 0.72, width: side, height: side * 1.15))
                wings.fill(wing, with: .color(particle.color.swiftUI))
            }

        case .drop:
            var drop = Path()
            drop.move(to: CGPoint(x: pos.x, y: pos.y - side * 1.5))
            drop.addLine(to: CGPoint(x: pos.x, y: pos.y + side * 1.5))
            context.stroke(drop, with: .color(particle.color.swiftUI.opacity(alpha)), style: StrokeStyle(lineWidth: side * 0.85, lineCap: .round))

        case .crystal:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * 0.18 * age + particle.phase * 0.35))
            var diamond = Path()
            diamond.move(to: CGPoint(x: 0, y: -side * 1.15))
            diamond.addLine(to: CGPoint(x: side * 0.68, y: 0))
            diamond.addLine(to: CGPoint(x: 0, y: side * 1.15))
            diamond.addLine(to: CGPoint(x: -side * 0.68, y: 0))
            diamond.closeSubpath()
            local.fill(diamond, with: .color(particle.color.swiftUI.opacity(0.88)))
            local.stroke(diamond, with: .color(.white.opacity(0.75)), lineWidth: 0.8)

        case .pixel:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let rect = CGRect(x: -side * 0.62, y: -side * 0.62, width: side * 1.24, height: side * 1.24)
            local.fill(Path(rect), with: .color(particle.color.swiftUI))
            local.fill(Path(CGRect(x: -side * 0.3, y: -side * 0.3, width: side * 0.6, height: side * 0.32)),
                       with: .color(.white.opacity(0.45)))

        case .ember:
            let glowRadius = side * 1.8
            context.fill(
                circle(pos, glowRadius),
                with: .radialGradient(
                    Gradient(colors: [Color.white.opacity(alpha * 0.9), particle.color.swiftUI.opacity(alpha * 0.55), particle.color.swiftUI.opacity(0)]),
                    center: pos, startRadius: 0, endRadius: glowRadius
                )
            )
            var flame = Path()
            flame.move(to: CGPoint(x: pos.x, y: pos.y - side * 1.15))
            flame.addQuadCurve(to: CGPoint(x: pos.x, y: pos.y + side * 0.85), control: CGPoint(x: pos.x + side * 0.72, y: pos.y + side * 0.15))
            flame.addQuadCurve(to: CGPoint(x: pos.x, y: pos.y - side * 1.15), control: CGPoint(x: pos.x - side * 0.72, y: pos.y + side * 0.15))
            context.fill(flame, with: .color(particle.color.swiftUI.opacity(alpha)))

        case .wisp:
            let radius = side * 1.55
            context.fill(
                circle(pos, radius),
                with: .radialGradient(
                    Gradient(colors: [particle.color.swiftUI.opacity(alpha * 0.78), particle.color.swiftUI.opacity(alpha * 0.28), particle.color.swiftUI.opacity(0)]),
                    center: pos, startRadius: 0, endRadius: radius
                )
            )

        case .coin:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let flip = max(0.22, abs(cos(time * 5.5 + particle.phase)))
            local.scaleBy(x: flip, y: 1)
            let disc = circle(.zero, side * 0.82)
            local.fill(disc, with: .color(particle.color.swiftUI))
            local.stroke(disc, with: .color(.white.opacity(0.75)), lineWidth: 0.9)

        case .wing:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let flap = sin(time * 10 + particle.phase) * side * 0.55
            var path = Path()
            path.move(to: CGPoint(x: -side * 1.05, y: -flap))
            path.addQuadCurve(to: .zero, control: CGPoint(x: -side * 0.45, y: -side * 0.65 - flap * 0.4))
            path.addQuadCurve(to: CGPoint(x: side * 1.05, y: -flap), control: CGPoint(x: side * 0.45, y: -side * 0.65 - flap * 0.4))
            local.stroke(path, with: .color(particle.color.swiftUI), style: StrokeStyle(lineWidth: max(1.3, side * 0.34), lineCap: .round, lineJoin: .round))
        }
    }
}
