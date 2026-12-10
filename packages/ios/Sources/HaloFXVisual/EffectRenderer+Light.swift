import SwiftUI
import HaloFXCore

/// The back and light layers' drawn shapes: sun rays, aurora curtains, light beams, luminous arcs and lightning.
extension EffectRenderer {
    /// Soft beams fanning out from a sun, turning slowly.
    static func drawRays(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, in context: GraphicsContext) {
        let alpha = 0.28 * pow(sin(progress * .pi), 0.7)
        let count = max(Int(particle.trail), 1)
        var beams = Path()
        for index in 0..<count {
            let angle = Double(index) / Double(count) * 2 * .pi + particle.spin * age + particle.phase
            let width = 0.07 + 0.04 * sin(Double(index) * 1.7)
            beams.move(to: center)
            beams.addLine(to: CGPoint(x: center.x + cos(angle - width) * particle.size, y: center.y + sin(angle - width) * particle.size))
            beams.addLine(to: CGPoint(x: center.x + cos(angle + width) * particle.size, y: center.y + sin(angle + width) * particle.size))
            beams.closeSubpath()
        }
        context.fill(beams, with: .radialGradient(Gradient(colors: [particle.color.swiftUI.opacity(alpha), particle.color.swiftUI.opacity(0)]),
                                                  center: center, startRadius: 0, endRadius: particle.size))
    }

    /// An aurora curtain: a wavy band across the whole sky (at the particle's height) that fades downwards and ripples as it glows and fades.
    static func drawRibbon(_ particle: EffectScript.Particle, age: Double, progress: Double, width: Double, in context: GraphicsContext) {
        let alpha = 0.6 * pow(sin(progress * .pi), 1.2)
        guard alpha > 0.01 else { return }
        let base = particle.position(at: age)
        let wave = particle.sway, rate = particle.swayRate, depth = particle.size
        var band = Path()
        var top: [CGPoint] = []
        var x = -width * 0.1
        while x <= width * 1.1 {
            let y = base.y + wave * sin(x / width * 5.5 + age * rate + particle.phase) + wave * 0.4 * sin(x / width * 13 - age * rate * 1.6)
            top.append(CGPoint(x: x, y: y))
            x += width / 24
        }
        band.addLines(top)
        for point in top.reversed() { band.addLine(to: CGPoint(x: point.x, y: point.y + depth)) }
        band.closeSubpath()
        let minimum = base.y - wave * 1.4
        if particle.twinkle {
            // Vertical shimmering polar aurora curtain rays (only when twinkle is set, leaving ocean_wave & sunset_glow intact).
            context.fill(band, with: .linearGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0), particle.color.swiftUI.opacity(alpha * 0.24),
                                  particle.color.swiftUI.opacity(alpha * 0.08), particle.color.swiftUI.opacity(0)]),
                startPoint: CGPoint(x: 0, y: minimum), endPoint: CGPoint(x: 0, y: minimum + depth + wave * 2.8)
            ))
            let rayCols = 44
            let colW = (width * 1.12) / Double(rayCols)
            let upperViolet = Color(red: 0.42, green: 0.14, blue: 0.88)
            for idx in 0..<rayCols {
                let rx = -width * 0.06 + Double(idx) * colW
                let w1 = sin(rx / width * 5.5 + age * rate + particle.phase)
                let w2 = sin(rx / width * 13 - age * rate * 1.6)
                let fold = 0.5 + 0.5 * sin(Double(idx) * 0.58 + age * rate * 1.25 + particle.phase * 1.7)
                let fine = 0.65 + 0.35 * sin(Double(idx) * 1.85 - age * rate * 2.1 + particle.phase)
                let env = sin((Double(idx) + 0.5) / Double(rayCols) * .pi)
                let rayA = alpha * (0.20 + 0.72 * fold * fine) * (0.35 + 0.65 * env)
                guard rayA > 0.015 else { continue }
                let ryBase = base.y + wave * w1 + wave * 0.4 * w2 + depth * 0.52
                let rayH = depth * (1.15 + 0.55 * fold)
                let rect = CGRect(x: rx - colW * 0.26, y: ryBase - rayH, width: colW * 1.54, height: rayH + depth * 0.10)
                context.fill(Path(rect), with: .linearGradient(
                    Gradient(stops: [
                        .init(color: particle.color.swiftUI.opacity(0), location: 0.0),
                        .init(color: .white.opacity(rayA * 0.42), location: 0.10),
                        .init(color: particle.color.swiftUI.opacity(rayA * 0.72), location: 0.28),
                        .init(color: upperViolet.opacity(rayA * 0.28), location: 0.72),
                        .init(color: upperViolet.opacity(0), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: 0, y: ryBase + depth * 0.10),
                    endPoint: CGPoint(x: 0, y: ryBase - rayH)
                ))
            }
            return
        }
        context.fill(band, with: .linearGradient(Gradient(colors: [particle.color.swiftUI.opacity(0), particle.color.swiftUI.opacity(alpha),
                                                                   particle.color.swiftUI.opacity(alpha * 0.35), particle.color.swiftUI.opacity(0)]),
                                                 startPoint: CGPoint(x: 0, y: minimum), endPoint: CGPoint(x: 0, y: minimum + depth + wave * 2.8)))
    }

    /// A directional light cone with soft concentric lateral falloff (spotlight, tractor beam, prism ray, siren sweep).
    static func drawBeam(_ particle: EffectScript.Particle, age: Double, progress: Double, origin: CGPoint,
                                 in context: GraphicsContext) {
        let alpha = 0.42 * pow(sin(progress * .pi), 0.65)
        guard alpha > 0.01 else { return }
        let baseAngle = (particle.velocity.dx == 0 && particle.velocity.dy == 0)
            ? (particle.sway == 0 ? particle.phase : (.pi / 2))
            : atan2(particle.velocity.dy, particle.velocity.dx)
        let angle = baseAngle + particle.spin * age + (particle.sway != 0 ? particle.sway * sin(particle.swayRate * age + particle.phase) : 0)
        let spread = particle.trail > 0 ? particle.trail : 0.22
        let length = particle.size
        let tip = CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
        for (spreadMul, alphaMul) in [(1.48, 0.18), (1.0, 0.46), (0.52, 0.38)] {
            let s = spread * spreadMul
            let a = alpha * alphaMul
            let p1 = CGPoint(x: origin.x + cos(angle - s) * length, y: origin.y + sin(angle - s) * length)
            let p2 = CGPoint(x: origin.x + cos(angle + s) * length, y: origin.y + sin(angle + s) * length)
            var cone = Path()
            cone.move(to: origin)
            cone.addLine(to: p1)
            cone.addLine(to: p2)
            cone.closeSubpath()
            context.fill(cone, with: .linearGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(a), particle.color.swiftUI.opacity(a * 0.45), particle.color.swiftUI.opacity(0)]),
                startPoint: origin, endPoint: tip
            ))
        }
    }

    /// A glowing luminous curved arc (rainbow band, solar eclipse corona, protective shield arc, cosmic halo).
    static func drawArc(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                                in context: GraphicsContext) {
        let alpha = 0.72 * pow(sin(progress * .pi), 0.75)
        guard alpha > 0.01 else { return }
        let radius = particle.size * (0.9 + 0.1 * sin(progress * .pi))
        let isThicknessRatio = particle.trail > 0 && particle.trail < 0.5
        let span = isThicknessRatio ? (.pi * 0.85) : (particle.trail > 0 ? particle.trail : .pi)
        let centerAngle = (isThicknessRatio ? -.pi / 2 : 0) + particle.phase + particle.spin * age
        let startAngle = centerAngle - span / 2
        let endAngle = startAngle + span
        let thickness = max(2, particle.sway > 0 ? particle.sway : (isThicknessRatio ? radius * particle.trail * 0.35 : radius * 0.08))
        var arc = Path()
        arc.addArc(center: center, radius: radius, startAngle: .radians(startAngle), endAngle: .radians(endAngle), clockwise: false)
        context.stroke(arc, with: .color(particle.color.swiftUI.opacity(alpha * 0.35)),
                       style: StrokeStyle(lineWidth: thickness * 2.2, lineCap: .round))
        context.stroke(arc, with: .color(particle.color.swiftUI.opacity(alpha)),
                       style: StrokeStyle(lineWidth: thickness, lineCap: .round))
    }

    /// A lightning bolt along `points`: bright at once, then flickering out.
    static func drawBolt(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        let flicker = progress < 0.2 ? 1 : (sin(age * 70 + particle.phase) > -0.2 ? 1 - progress : 0.15 * (1 - progress))
        // Tapered from its origin to its tip (capability C3), so a branch reads as discharge rather than a drawn line.
        func band(_ width: Double) -> Path {
            var path = Path()
            path.addLines(EffectSoftShape.taperedOutline(particle.points, halfWidth: width / 2) { u in 1 - 0.7 * u })
            path.closeSubpath()
            return path
        }
        var glow = context
        glow.addFilter(.blur(radius: particle.size * 1.2))
        glow.fill(band(particle.size * 5), with: .color(particle.color.swiftUI.opacity(0.35 * flicker)))
        context.fill(band(particle.size * 1.8), with: .color(particle.color.swiftUI.opacity(0.8 * flicker)))
        context.fill(band(particle.size * 0.7), with: .color(.white.opacity(flicker)))
    }
}
