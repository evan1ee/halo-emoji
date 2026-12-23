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

/// The light kinds (sun rays, light beams, luminous arcs, aurora curtains) as outlines both renderers fill: closed polygons
/// whose alpha follows a `Ramp` (shape kind 9 on the GPU) and round-capped polylines. `EffectRenderer` draws these same
/// shapes, so a show looks the same on Canvas and on the compositor.
extension EffectSoftShape {
    /// The kinds `light` draws.
    package static let lightKinds: Set<EffectScript.Particle.Kind> = [.ray, .beam, .arc, .ribbon]

    /// `particle` at `age`; `width` is the stage width (a ribbon spans it). Empty for a kind outside `lightKinds`.
    package static func light(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                              width: Double) -> [Self] {
        switch particle.kind {
        case .ray: rays(particle, age: age, progress: progress, center: center)
        case .beam: beam(particle, age: age, progress: progress, origin: center)
        case .arc: arc(particle, age: age, progress: progress, center: center)
        case .ribbon: ribbon(particle, age: age, progress: progress, width: width)
        default: []
        }
    }

    /// Soft beams fanning out from a sun, turning slowly; each fades with distance from the centre.
    package static func rays(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint) -> [Self] {
        let alpha = 0.28 * pow(sin(progress * .pi), 0.7)
        guard alpha > 0.002, particle.size > 0.5 else { return [] }
        let count = max(Int(particle.trail), 1)
        let color = particle.color
        let edge = CGPoint(x: center.x + particle.size, y: center.y)
        return (0..<count).map { index in
            let angle = Double(index) / Double(count) * 2 * .pi + particle.spin * age + particle.phase
            let width = 0.07 + 0.04 * sin(Double(index) * 1.7)
            let outline = [center,
                           CGPoint(x: center.x + cos(angle - width) * particle.size, y: center.y + sin(angle - width) * particle.size),
                           CGPoint(x: center.x + cos(angle + width) * particle.size, y: center.y + sin(angle + width) * particle.size)]
            return .ramped(outline, color, Ramp(radial: true, from: center, to: edge, alpha0: alpha, at1: 0.5, alpha1: alpha * 0.5,
                                                at2: 0.999, alpha2: 0))
        }
    }

    /// A directional light cone with soft lateral falloff (spotlight, tractor beam, prism ray, siren sweep).
    package static func beam(_ particle: EffectScript.Particle, age: Double, progress: Double, origin: CGPoint) -> [Self] {
        let alpha = 0.42 * pow(sin(progress * .pi), 0.65)
        guard alpha > 0.01 else { return [] }
        let baseAngle = (particle.velocity.dx == 0 && particle.velocity.dy == 0)
            ? (particle.sway == 0 ? particle.phase : (.pi / 2))
            : atan2(particle.velocity.dy, particle.velocity.dx)
        let angle = baseAngle + particle.spin * age
            + (particle.sway != 0 ? particle.sway * sin(particle.swayRate * age + particle.phase) : 0)
        let spread = particle.trail > 0 ? particle.trail : 0.22
        let length = particle.size
        let tip = CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
        let color = particle.color
        // Cones inside cones, so the light falls off sideways in steps too small to see.
        return [(1.6, 0.13), (1.15, 0.22), (0.78, 0.26), (0.46, 0.24), (0.2, 0.17)].map { spreadMul, alphaMul in
            let s = spread * spreadMul, a = alpha * alphaMul
            let outline = [origin,
                           CGPoint(x: origin.x + cos(angle - s) * length, y: origin.y + sin(angle - s) * length),
                           CGPoint(x: origin.x + cos(angle + s) * length, y: origin.y + sin(angle + s) * length)]
            return .ramped(outline, color, Ramp(radial: false, from: origin, to: tip, alpha0: a, at1: 0.5, alpha1: a * 0.45,
                                                at2: 0.999, alpha2: 0))
        }
    }

    /// A glowing curved arc (rainbow band, eclipse corona, shield arc, halo).
    package static func arc(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint) -> [Self] {
        let alpha = 0.72 * pow(sin(progress * .pi), 0.75)
        guard alpha > 0.01 else { return [] }
        let radius = particle.size * (0.9 + 0.1 * sin(progress * .pi))
        let isThicknessRatio = particle.trail > 0 && particle.trail < 0.5
        let span = isThicknessRatio ? (.pi * 0.85) : (particle.trail > 0 ? particle.trail : .pi)
        let centerAngle = (isThicknessRatio ? -.pi / 2 : 0) + particle.phase + particle.spin * age
        let start = centerAngle - span / 2
        let thickness = max(2, particle.sway > 0 ? particle.sway : (isThicknessRatio ? radius * particle.trail * 0.35 : radius * 0.08))
        let steps = max(8, Int(span / (.pi / 24)))
        let line = (0...steps).map { k -> CGPoint in
            let a = start + span * Double(k) / Double(steps)
            return CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
        }
        let color = particle.color
        return [.glowLine(line, thickness * 2.2, Stop(color: color, alpha: alpha * 0.55)),
                .polyline(line, thickness * 0.36, Stop(color: color, alpha: alpha))]
    }

    /// An aurora curtain or sea band: a wavy band across the whole sky that fades downwards and ripples; with `twinkle`,
    /// shimmering vertical curtain rays.
    package static func ribbon(_ particle: EffectScript.Particle, age: Double, progress: Double, width: Double) -> [Self] {
        let alpha = 0.6 * pow(sin(progress * .pi), 1.2)
        guard alpha > 0.01, width > 1 else { return [] }
        let base = particle.position(at: age)
        let wave = particle.sway, rate = particle.swayRate, depth = particle.size
        var top: [CGPoint] = []
        var x = -width * 0.1
        while x <= width * 1.1 {
            let y = base.y + wave * sin(x / width * 5.5 + age * rate + particle.phase) + wave * 0.4 * sin(x / width * 13 - age * rate * 1.6)
            top.append(CGPoint(x: x, y: y))
            x += width / 24
        }
        let band = top + top.reversed().map { CGPoint(x: $0.x, y: $0.y + depth) }
        let minimum = base.y - wave * 1.4
        let axisFrom = CGPoint(x: 0, y: minimum), axisTo = CGPoint(x: 0, y: minimum + depth + wave * 2.8)
        let color = particle.color
        guard particle.twinkle else {
            return [.ramped(band, color, Ramp(radial: false, from: axisFrom, to: axisTo, alpha0: 0, at1: 1.0 / 3, alpha1: alpha,
                                              at2: 2.0 / 3, alpha2: alpha * 0.35))]
        }
        var shapes: [Self] = [.ramped(band, color, Ramp(radial: false, from: axisFrom, to: axisTo, alpha0: 0, at1: 1.0 / 3,
                                                        alpha1: alpha * 0.24, at2: 2.0 / 3, alpha2: alpha * 0.08))]
        let columns = 44
        let colW = (width * 1.12) / Double(columns)
        let violet = EffectColor(red: 0.42, green: 0.14, blue: 0.88)
        for idx in 0..<columns {
            let rx = -width * 0.06 + Double(idx) * colW
            let w1 = sin(rx / width * 5.5 + age * rate + particle.phase)
            let w2 = sin(rx / width * 13 - age * rate * 1.6)
            let fold = 0.5 + 0.5 * sin(Double(idx) * 0.58 + age * rate * 1.25 + particle.phase * 1.7)
            let fine = 0.65 + 0.35 * sin(Double(idx) * 1.85 - age * rate * 2.1 + particle.phase)
            let envelope = sin((Double(idx) + 0.5) / Double(columns) * .pi)
            let rayA = alpha * (0.20 + 0.72 * fold * fine) * (0.35 + 0.65 * envelope)
            guard rayA > 0.015 else { continue }
            let ryBase = base.y + wave * w1 + wave * 0.4 * w2 + depth * 0.52
            let rayH = depth * (1.15 + 0.55 * fold)
            let rect = CGRect(x: rx - colW * 0.26, y: ryBase - rayH, width: colW * 1.54, height: rayH + depth * 0.10)
            let outline = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
            let bottom = CGPoint(x: rx, y: ryBase + depth * 0.10), topPoint = CGPoint(x: rx, y: ryBase - rayH)
            // The curtain's body in its own colour, a violet fringe above, a white hem below.
            shapes.append(.ramped(outline, color, Ramp(radial: false, from: bottom, to: topPoint, alpha0: 0, at1: 0.28,
                                                       alpha1: rayA * 0.72, at2: 0.72, alpha2: rayA * 0.1)))
            shapes.append(.ramped(outline, violet, Ramp(radial: false, from: bottom, to: topPoint, alpha0: 0, at1: 0.5,
                                                        alpha1: 0, at2: 0.72, alpha2: rayA * 0.28)))
            shapes.append(.ramped(outline, .white, Ramp(radial: false, from: bottom, to: topPoint, alpha0: 0, at1: 0.1,
                                                        alpha1: rayA * 0.42, at2: 0.28, alpha2: 0)))
        }
        return shapes
    }
}
