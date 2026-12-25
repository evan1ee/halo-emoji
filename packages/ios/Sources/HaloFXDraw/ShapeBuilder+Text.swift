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

/// Portable GPU shape conversion for element-formed text (`EffectScript.TextParticle`, mirroring `EffectRenderer+Text.swift`).
extension ShapeBuilder {
    package static func buildTextInstances(
        _ particles: [EffectScript.TextParticle],
        at time: TimeInterval,
        offset: EffectVector,
        scale: Double,
        additive: Bool,
        points: inout [SIMD2<Float>]
    ) -> [ShapeInstance] {
        guard !particles.isEmpty else { return [] }
        var out: [ShapeInstance] = []
        out.reserveCapacity(particles.count * 2)
        let hdrGain: Float = additive ? 1.5 : 1.0
        func pt(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }

        for particle in particles {
            guard let current = particle.state(at: time), current.alpha > 0.01 else { continue }
            let pos = current.position
            let prev = current.previous
            let side = particle.size * current.scale
            let alpha = current.alpha
            let age = time - particle.delay
            let c = particle.color
            let stop = EffectSoftShape.Stop(color: c, alpha: alpha)
            let whiteStop = EffectSoftShape.Stop(color: .white, alpha: alpha)

            func localPoint(_ x: Double, _ y: Double, angle: Double = 0, sx: Double = 1, sy: Double = 1) -> CGPoint {
                let lx = x * sx, ly = y * sy
                let ca = cos(angle), sa = sin(angle)
                return CGPoint(x: pos.x + lx * ca - ly * sa, y: pos.y + lx * sa + ly * ca)
            }
            func fillPoly(_ pts: [CGPoint], _ s: EffectSoftShape.Stop) {
                var shape = EffectSoftShape.polyline(pts, 0, s)
                shape.closed = true
                out += convertSoftShapes([shape], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)
            }

            switch particle.shape {
            case .spark, .firefly:
                var shapes: [EffectSoftShape] = []
                let dx = pos.x - prev.x, dy = pos.y - prev.y
                if dx * dx + dy * dy > 1.2 {
                    shapes.append(EffectSoftShape(from: prev, to: pos, radius: side * 0.36, fill: .solid(.init(color: c, alpha: alpha * 0.6))))
                }
                let glowRadius = side * 1.65
                let coreColor = age < 0.22 ? EffectColor.white : c
                shapes.append(.disc(pos, glowRadius, .radial(inner: .init(color: coreColor, alpha: alpha), mid: .init(color: c, alpha: alpha * 0.40))))
                shapes.append(.disc(pos, side * 0.55, .solid(.init(color: .white, alpha: alpha * 0.85))))
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: hdrGain, points: &points)

            case .balloon:
                let angle = 0.10 * sin(time * 3 + particle.phase)
                let height = side * 1.22
                let bodyPts = (0..<10).map { i -> CGPoint in
                    let a = Double(i) / 10 * 2 * .pi
                    return localPoint(cos(a) * side * 0.5, sin(a) * height * 0.5, angle: angle)
                }
                let stringTop = localPoint(0, height * 0.5, angle: angle)
                let stringEnd = localPoint(0, height * 0.5 + side * 0.95, angle: angle)
                out += convertSoftShapes([EffectSoftShape(from: stringTop, to: stringEnd, radius: 0.4, fill: .solid(.init(color: .white, alpha: alpha * 0.35)))],
                                         offset: offset, scale: scale, hdrGain: hdrGain, points: &points)
                fillPoly(bodyPts, stop)
                let glint = localPoint(-side * 0.17, -height * 0.19, angle: angle)
                out += convertSoftShapes([.disc(glint, side * 0.14, .solid(.init(color: .white, alpha: alpha * 0.45)))],
                                         offset: offset, scale: scale, hdrGain: hdrGain, points: &points)

            case .heart:
                let beat: Double = 1.0 + 0.07 * sin(time * 5.0 + particle.phase)
                let s: Double = side * 0.575 * beat
                let px = Double(pos.x), py = Double(pos.y)
                let heartPts: [CGPoint] = (0..<14).map { i in
                    let t: Double = Double(i) * (2.0 * .pi / 14.0)
                    let s1: Double = sin(t)
                    let hx: Double = 16.0 * s1 * s1 * s1 / 17.0
                    let hyNum: Double = 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
                    let hy: Double = -hyNum / 17.0
                    return CGPoint(x: px + hx * s, y: py + hy * s)
                }
                fillPoly(heartPts, stop)

            case .confetti:
                let angle = particle.spin * age + particle.phase
                let flip = max(0.22, abs(cos(time * 6 + particle.phase)))
                let pts = [
                    localPoint(-side * 0.6, -side * 0.4, angle: angle, sy: flip),
                    localPoint(side * 0.6, -side * 0.4, angle: angle, sy: flip),
                    localPoint(side * 0.6, side * 0.4, angle: angle, sy: flip),
                    localPoint(-side * 0.6, side * 0.4, angle: angle, sy: flip),
                ]
                fillPoly(pts, stop)

            case .petal:
                let angle = particle.spin * 0.35 * age + particle.phase
                let pts = [
                    localPoint(0, -side * 0.72, angle: angle),
                    localPoint(side * 0.45, -side * 0.05, angle: angle),
                    localPoint(0, side * 0.72, angle: angle),
                    localPoint(-side * 0.45, -side * 0.05, angle: angle),
                ]
                fillPoly(pts, stop)

            case .leaf:
                let angle = particle.spin * 0.4 * age + particle.phase
                let pts = [
                    localPoint(0, -side * 0.95, angle: angle),
                    localPoint(side * 0.42, -side * 0.08, angle: angle),
                    localPoint(0, side * 0.95, angle: angle),
                    localPoint(-side * 0.42, 0.08 * side, angle: angle),
                ]
                fillPoly(pts, stop)

            case .flake:
                let angle = time * 0.8 + particle.phase
                let radius = side * 0.78
                var shapes: [EffectSoftShape] = []
                for arm in 0..<3 {
                    let a = angle + Double(arm) * .pi / 3
                    let dx = cos(a) * radius, dy = sin(a) * radius
                    shapes.append(EffectSoftShape(from: CGPoint(x: pos.x - dx, y: pos.y - dy),
                                                  to: CGPoint(x: pos.x + dx, y: pos.y + dy),
                                                  radius: 0.6, fill: .solid(stop)))
                }
                shapes.append(.disc(pos, radius * 0.28, .solid(whiteStop)))
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: hdrGain, points: &points)

            case .star:
                let starAlpha = alpha * (0.65 + 0.35 * sin(time * particle.twinkleRate + particle.phase))
                let r = Float(side * 1.45 * scale)
                let center = pt(pos)
                out.append(ShapeInstance(from: center, to: center, radius: r, kind: 7,
                                         pad: SIMD2(Float(particle.spin * 0.25 * age + particle.phase), Float(side * scale)),
                                         inner: rgba(c, alpha: starAlpha), mid: SIMD4(1, 1, 1, Float(starAlpha)),
                                         extra: SIMD4(hdrGain, 1, 0, 0)))

            case .bubble:
                let radius = side * 0.85
                let inner = EffectSoftShape.disc(pos, radius, .solid(.init(color: c, alpha: alpha * 0.16)))
                out += convertSoftShapes([inner], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)
                let ringR = Float(radius * scale)
                let center = pt(pos)
                out.append(ShapeInstance(from: center, to: center, radius: ringR + 4, kind: 6,
                                         pad: SIMD2(ringR, Float(1.0 * scale)),
                                         inner: rgba(c, alpha: alpha * 0.75), mid: SIMD4(1, 1, 1, Float(alpha * 0.75)),
                                         extra: SIMD4(hdrGain, 1, 0, 0)))

            case .butterfly:
                let flap = 0.28 + 0.72 * abs(sin(time * 9 + particle.phase))
                for dir in [-1.0, 1.0] {
                    let cx = pos.x + dir * side * 0.5 * flap
                    let pts = (0..<8).map { i -> CGPoint in
                        let a = Double(i) / 8 * 2 * .pi
                        return CGPoint(x: cx + cos(a) * side * 0.5 * flap, y: pos.y + sin(a) * side * 0.58)
                    }
                    fillPoly(pts, stop)
                }

            case .drop:
                let shape = EffectSoftShape(from: CGPoint(x: pos.x, y: pos.y - side * 1.5),
                                            to: CGPoint(x: pos.x, y: pos.y + side * 1.5),
                                            radius: side * 0.425, fill: .solid(stop))
                out += convertSoftShapes([shape], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)

            case .crystal:
                let angle = particle.spin * 0.18 * age + particle.phase * 0.35
                let pts = [
                    localPoint(0, -side * 1.15, angle: angle),
                    localPoint(side * 0.68, 0, angle: angle),
                    localPoint(0, side * 1.15, angle: angle),
                    localPoint(-side * 0.68, 0, angle: angle),
                ]
                fillPoly(pts, .init(color: c, alpha: alpha * 0.88))

            case .pixel:
                let pts = [
                    CGPoint(x: pos.x - side * 0.62, y: pos.y - side * 0.62),
                    CGPoint(x: pos.x + side * 0.62, y: pos.y - side * 0.62),
                    CGPoint(x: pos.x + side * 0.62, y: pos.y + side * 0.62),
                    CGPoint(x: pos.x - side * 0.62, y: pos.y + side * 0.62),
                ]
                fillPoly(pts, stop)

            case .ember:
                let glow = EffectSoftShape.disc(pos, side * 1.8, .radial(inner: .init(color: .white, alpha: alpha * 0.9), mid: .init(color: c, alpha: alpha * 0.55)))
                out += convertSoftShapes([glow], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)
                let pts = [
                    CGPoint(x: pos.x, y: pos.y - side * 1.15),
                    CGPoint(x: pos.x + side * 0.46, y: pos.y + side * 0.15),
                    CGPoint(x: pos.x, y: pos.y + side * 0.85),
                    CGPoint(x: pos.x - side * 0.46, y: pos.y + side * 0.15),
                ]
                fillPoly(pts, stop)

            case .wisp:
                let disc = EffectSoftShape.disc(pos, side * 1.55, .radial(inner: .init(color: c, alpha: alpha * 0.78), mid: .init(color: c, alpha: alpha * 0.28)))
                out += convertSoftShapes([disc], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)

            case .coin:
                let flip = max(0.22, abs(cos(time * 5.5 + particle.phase)))
                let pts = (0..<10).map { i -> CGPoint in
                    let a = Double(i) / 10 * 2 * .pi
                    return CGPoint(x: pos.x + cos(a) * side * 0.82 * flip, y: pos.y + sin(a) * side * 0.82)
                }
                fillPoly(pts, stop)

            case .wing:
                let flap = sin(time * 10 + particle.phase) * side * 0.55
                let pts = [
                    CGPoint(x: pos.x - side * 1.05, y: pos.y - flap),
                    CGPoint(x: pos.x - side * 0.45, y: pos.y - side * 0.45 - flap * 0.4),
                    pos,
                    CGPoint(x: pos.x + side * 0.45, y: pos.y - side * 0.45 - flap * 0.4),
                    CGPoint(x: pos.x + side * 1.05, y: pos.y - flap),
                ]
                let shape = EffectSoftShape.polyline(pts, max(0.65, side * 0.17), stop)
                out += convertSoftShapes([shape], offset: offset, scale: scale, hdrGain: hdrGain, points: &points)
            }
        }
        return out
    }
}
