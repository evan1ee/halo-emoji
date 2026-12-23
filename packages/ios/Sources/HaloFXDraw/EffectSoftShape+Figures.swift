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

/// The drawn figures (paper, hearts, drops, flakes, shards, bursts, pixels, tiles, bubbles) as outlines the GPU compositor
/// fills. Geometry, timing and motion follow the Canvas drawing of the same kind (`EffectRenderer+Figures`, `+Paper`), so a
/// show keeps its shapes whichever backend draws it; linear gradients become a solid fill plus a lighter facet.
extension EffectSoftShape {
    /// The kinds `figure` outlines. Any other drawn kind (orbs, rays, emblems, …) is Canvas-only.
    package static let figureKinds: Set<EffectScript.Particle.Kind> = [
        .confetti, .shard, .drop, .heart, .flake, .burst, .pixel, .hex, .bubble, .butterfly, .balloon, .note, .orb, .ring,
    ]

    /// `particle` at `age`, in stage coordinates. Empty for a kind outside `figureKinds`.
    package static func figure(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                               turn: Double, lightMode: Bool = false) -> [Self] {
        var pen = FigurePen(transform: ShapeTransform(translationX: center.x, y: center.y).rotated(by: turn),
                            alpha: 1, fade: particle.color.opacity)
        switch particle.kind {
        case .confetti: paper(particle, age: age, progress: progress, pen: &pen)
        case .shard: shard(particle, age: age, progress: progress, pen: &pen)
        case .drop:
            let alpha = min(1, age / 0.1) * (progress < 0.85 ? 1 : (1 - progress) / 0.15)
            return [Self(from: particle.position(at: max(0, age - particle.trail)), to: center, radius: particle.size / 2,
                         fill: .solid(Stop(color: particle.color, alpha: alpha)))]
        case .heart: heart(particle, age: age, progress: progress, pen: &pen)
        case .flake:
            if particle.material == .defocus { defocus(particle, age: age, progress: progress, lightMode: lightMode, pen: &pen) }
            else { flake(particle, age: age, progress: progress, pen: &pen) }
        case .butterfly: butterfly(particle, age: age, progress: progress, pen: &pen)
        case .balloon: balloon(particle, age: age, pen: &pen)
        case .note: note(particle, age: age, progress: progress, pen: &pen)
        case .orb: orb(particle, age: age, progress: progress, pen: &pen)
        case .ring: ring(particle, progress: progress, pen: &pen)
        case .burst: burst(particle, age: age, progress: progress, pen: &pen)
        case .pixel: pixel(particle, age: age, progress: progress, pen: &pen)
        case .hex: hex(particle, age: age, progress: progress, pen: &pen)
        case .bubble: bubble(particle, progress: progress, pen: &pen)
        default: break
        }
        return pen.shapes
    }

    // MARK: Figures

    private static func paper(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        let glideRate: Double? = if case let .glide(_, rate, _) = p.motion { rate } else { nil }
        let turn = glideRate.map { sin($0 * age + p.phase) } ?? cos(p.flip * age * 2 * .pi + p.phase)
        pen.rotate(p.spin * age + p.phase + p.glideTilt(at: age))
        pen.scale(1, max(abs(turn), glideRate == nil ? 0.12 : 0.3))
        let fadeIn = Int(p.trail) >= EffectShapeVariants.Confetti.petal.rawValue ? min(1, age / 0.4) : 1
        pen.alpha = fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
        let sheet = p.material == .paper || p.material == .foil
            ? EffectAdvanced.flipShade(color, turn: turn, material: p.material ?? .paper).opacity(p.color.opacity) : color
        switch EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Confetti.rectangle) {
        case .rectangle: pen.fill(ShapePath(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5)), sheet)
        case .circle: pen.disc(.zero, side / 2, sheet)
        case .streamer:
            pen.stroke([CGPoint(x: 0, y: -side * 1.4), CGPoint(x: 0, y: side * 1.4)], width: side * 0.4, sheet)
        case .petal:
            var petal = ShapePath()
            petal.move(to: CGPoint(x: 0, y: -side * 0.7))
            petal.addQuadCurve(to: CGPoint(x: 0, y: side * 0.7), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            petal.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.7), control: CGPoint(x: -side * 0.75, y: -side * 0.1))
            pen.fill(petal, sheet)
        case .leaf: leaf(p, side: side, pen: &pen)
        case .clover:
            for lobe in 0..<4 {
                let angle = Double(lobe) * .pi / 2 + .pi / 4
                pen.disc(CGPoint(x: cos(angle) * side * 0.42, y: sin(angle) * side * 0.42), side * 0.44, color)
            }
            pen.stroke([.zero, CGPoint(x: -side * 0.025, y: side * 0.64), CGPoint(x: side * 0.2, y: side * 1.15)],
                       width: max(1, side * 0.14), color, 0.85)
        case .coin:
            pen.disc(.zero, side * 0.84, .white, 0.65)
            pen.disc(.zero, side * 0.72, sheet)
            pen.disc(CGPoint(x: -side * 0.2, y: -side * 0.2), side * 0.22, .white, 0.55)
        case .banknote:
            pen.fill(ShapePath(CGRect(x: -side * 1.1, y: -side * 0.62, width: side * 2.2, height: side * 1.24)), sheet)
            let x = side * 0.92, y = side * 0.46
            pen.stroke([CGPoint(x: -x, y: -y), CGPoint(x: x, y: -y), CGPoint(x: x, y: y), CGPoint(x: -x, y: y), CGPoint(x: -x, y: -y)],
                       width: max(0.7, side * 0.08), .white, 0.55)
        case .candy:
            for sign in [-1.0, 1.0] {
                pen.polygon([CGPoint(x: sign * side * 0.65, y: 0), CGPoint(x: sign * side * 1.25, y: -side * 0.48),
                             CGPoint(x: sign * side * 1.25, y: side * 0.48)], color, 0.82)
            }
            pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.72, y: -side * 0.52, width: side * 1.44, height: side * 1.04)), color)
            pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.4, y: -side * 0.34, width: side * 0.52, height: side * 0.22)), .white, 0.55)
        case .miniHeart: pen.fill(ShapeOutlines.heart(side * 1.4), color)
        case .diamond:
            let gem = [CGPoint(x: 0, y: -side), CGPoint(x: side * 0.7, y: 0), CGPoint(x: 0, y: side), CGPoint(x: -side * 0.7, y: 0)]
            pen.polygon(gem, color)
            pen.stroke(gem + [gem[0]], width: 0.7, .white, 0.65)
        case .sakura:
            var petal = ShapePath()
            petal.move(to: CGPoint(x: 0, y: side * 0.78))
            petal.addCurve(to: CGPoint(x: side * 0.24, y: -side * 0.72), control1: CGPoint(x: side * 0.78, y: side * 0.35),
                           control2: CGPoint(x: side * 0.76, y: -side * 0.52))
            petal.addLine(to: CGPoint(x: 0, y: -side * 0.44))
            petal.addLine(to: CGPoint(x: -side * 0.24, y: -side * 0.72))
            petal.addCurve(to: CGPoint(x: 0, y: side * 0.78), control1: CGPoint(x: -side * 0.76, y: -side * 0.52),
                           control2: CGPoint(x: -side * 0.78, y: side * 0.35))
            pen.fill(petal, color, 0.95)
            pen.disc(CGPoint(x: 0, y: -side * 0.2), side * 0.3, .white, 0.4)
        case .popcorn:
            pen.disc(CGPoint(x: 0, y: side * 0.24), side * 0.36, EffectColor(red: 0.78, green: 0.52, blue: 0.16))
            for (x, y, r) in [(-0.42, -0.18, 0.46), (0.42, -0.14, 0.44), (0.0, -0.44, 0.48), (-0.18, 0.26, 0.38), (0.26, 0.22, 0.36)] {
                let at = CGPoint(x: x * side, y: y * side)
                pen.disc(at, r * side + max(0.4, side * 0.032), EffectColor(red: 0.74, green: 0.48, blue: 0.12), 0.48)
                pen.disc(at, r * side - max(0.4, side * 0.032), color)
            }
            pen.disc(CGPoint(x: 0, y: -side * 0.05), side * 0.28, EffectColor(red: 0.98, green: 0.80, blue: 0.26), 0.75)
            pen.disc(CGPoint(x: -side * 0.2, y: -side * 0.36), side * 0.18, .white, 0.55)
        case .goldStar:
            let star = (0..<10).map { corner -> CGPoint in
                let angle = Double(corner) * .pi / 5 - .pi / 2, reach = corner.isMultiple(of: 2) ? side : side * 0.44
                return CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
            }
            pen.polygon(star, color)
            for point in stride(from: 0, to: 10, by: 2) { pen.polygon([star[point], star[(point + 9) % 10], .zero], .white, 0.35) }
            pen.stroke(star + [star[0]], width: max(0.8, side * 0.06), .white, 0.55)
        case .hibiscus:
            var bloom = ShapePath()
            bloom.move(to: CGPoint(x: 0, y: side * 0.85))
            bloom.addCurve(to: CGPoint(x: 0, y: -side * 0.85), control1: CGPoint(x: side * 0.95, y: side * 0.25),
                           control2: CGPoint(x: side * 0.82, y: -side * 0.72))
            bloom.addCurve(to: CGPoint(x: 0, y: side * 0.85), control1: CGPoint(x: -side * 0.82, y: -side * 0.72),
                           control2: CGPoint(x: -side * 0.95, y: side * 0.25))
            pen.fill(bloom, color, 0.9)
            pen.stroke([CGPoint(x: 0, y: side * 0.7), CGPoint(x: 0, y: -side * 0.35)], width: max(0.7, side * 0.08),
                       EffectColor(red: 1, green: 0.92, blue: 0.55), 0.55)
        }
    }

    /// The three leaf species of `EffectRenderer.drawPaperLeaf`.
    private static func leaf(_ p: EffectScript.Particle, side: Double, pen: inout FigurePen) {
        let color = p.color, vein = max(0.55, side * 0.065)
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        switch Int(abs(p.phase * 100)) % 3 {
        case 0:
            let half = [(0.24, -0.52), (0.88, -0.56), (0.54, -0.06), (0.96, 0.22), (0.46, 0.44), (0.52, 0.72)]
            pen.polygon([at(0, -1.12)] + half.map { at($0.0, $0.1) } + [at(0, 0.56)] + half.reversed().map { at(-$0.0, $0.1) }, color)
            pen.stroke([at(0, 1.18), at(0, -0.82)], width: vein, .black, 0.22)
            pen.stroke([at(-0.62, -0.34), at(0, 0.22), at(0.62, -0.34)], width: vein, .black, 0.22)
            pen.stroke([at(-0.66, 0.18), at(0, 0.42), at(0.66, 0.18)], width: vein, .black, 0.22)
        case 1:
            var oval = ShapePath()
            oval.move(to: at(0, -1))
            oval.addCurve(to: at(0, 1), control1: at(0.85, -0.45), control2: at(0.75, 0.5))
            oval.addCurve(to: at(0, -1), control1: at(-0.75, 0.5), control2: at(-0.85, -0.45))
            pen.fill(oval, color)
            pen.stroke([at(0, -0.8), at(0, 1.2)], width: vein, .black, 0.2)
            for y in [-0.32, 0.02, 0.34] { pen.stroke([at(-0.48, y - 0.22), at(0, y), at(0.48, y - 0.22)], width: vein, .black, 0.2) }
        default:
            var birch = ShapePath()
            birch.move(to: at(0, -1.08))
            birch.addQuadCurve(to: at(0, 1.02), control: at(0.72, -0.12))
            birch.addQuadCurve(to: at(0, -1.08), control: at(-0.72, -0.12))
            pen.fill(birch, color)
            pen.stroke([at(0, -0.82), at(0, 1.22)], width: vein, .black, 0.2)
        }
    }

    private static func shard(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        let glint = p.twinkle ? (0.65 + 0.35 * sin(age * 14 + p.phase)) : 1.0
        pen.alpha = min(1, age / 0.16) * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * glint
        pen.rotate(p.spin * age + p.phase)
        let top = CGPoint(x: 0, y: -side), right = CGPoint(x: side * 0.56, y: 0)
        let bottom = CGPoint(x: 0, y: side), left = CGPoint(x: -side * 0.56, y: 0)
        pen.polygon([top, right, bottom, left], color, 0.85)
        pen.polygon([top, right, left], .white, 0.4)
        pen.polygon([top, .zero, left], .white, 0.3)
        pen.stroke([top, right, bottom, left, top], width: max(0.7, side * 0.08), .white, 0.75)
    }

    private static func heart(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let late = min(1, age / 0.3) - 1
        var scale = max(0.01, 1 + 2 * late * late * late + 1.1 * late * late)
        for beat in p.beats where age - beat >= 0 && age - beat < 0.24 { scale *= 1 + 0.28 * sin((age - beat) / 0.24 * .pi) }
        pen.alpha = progress < 0.72 ? 1 : (1 - progress) / 0.28
        pen.rotate(p.spin * sin(p.swayRate * age + p.phase))
        pen.scale(scale, scale)
        let side = p.size, color = p.color
        if p.twinkle { pen.halo(.zero, side * 1.1, color, 0.45) }
        pen.fill(ShapeOutlines.heart(side), color, 0.95)
        pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.34, y: -side * 0.3, width: side * 0.2, height: side * 0.13)), .white, 0.45)
    }

    private static func flake(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.alpha = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        guard p.twinkle else {
            pen.halo(.zero, side * 1.45, EffectColor(red: 0.38, green: 0.54, blue: 0.76), 0.34)
            pen.halo(.zero, side * 1.12, color, 0.95)
            if side > 3.5 {
                for sign in [-1.0, 1.0] {
                    pen.halo(CGPoint(x: cos(p.phase) * side * 0.26 * sign, y: sin(p.phase) * side * 0.22 * sign), side * 0.74, color, 0.55)
                }
            }
            return
        }
        pen.halo(.zero, side * 1.25, EffectColor(red: 0.36, green: 0.52, blue: 0.74), 0.38)
        pen.rotate(p.spin * age + p.phase)
        if p.flip != 0 { pen.scale(1, max(0.28, abs(cos(p.flip * age * 2 * .pi + p.phase)))) }
        let crystal = ShapeOutlines.crystal(EffectShapeVariants.Flake(rawValue: Int(p.trail) % 3) ?? .dendrite, side: side)
        for line in FigurePen.outlines(crystal) { pen.stroke(line, width: max(0.85, side * 0.12), color, 0.96) }
        pen.disc(.zero, side * 0.16, .white, 0.92)
    }

    private static func burst(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, late = min(1, age / 0.18) - 1
        let pop = max(0.01, 1 + 2.4 * late * late * late + 1.4 * late * late)
        pen.alpha = progress < 0.75 ? 1 : (1 - progress) / 0.25
        pen.rotate(p.spin * age + p.phase)
        pen.scale(pop, pop)
        let outline = (0..<24).map { corner -> CGPoint in
            let angle = Double(corner) * .pi / 12, jag = 0.82 + 0.18 * sin(Double(corner) * 2.3 + p.phase * 3)
            let reach = corner.isMultiple(of: 2) ? side * jag : side * 0.56
            return CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
        }
        pen.polygon(outline, p.color)
        pen.stroke(outline + [outline[0]], width: max(1.5, side * 0.03), .black, 0.55)
    }

    private static func pixel(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.alpha = min(1, age / 0.12) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        if EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Pixel.cube) == .chevron {
            let chevron = [CGPoint(x: -side, y: side * 0.45), CGPoint(x: 0, y: -side * 0.55), CGPoint(x: side, y: side * 0.45)]
            pen.stroke(chevron, width: max(2, side * 0.32), color)
            pen.stroke(chevron, width: max(1, side * 0.12), .white, 0.65)
        } else {
            pen.fill(ShapePath(CGRect(x: -side * 0.5, y: -side * 0.5, width: side, height: side)), color)
            pen.fill(ShapePath(CGRect(x: -side * 0.3, y: -side * 0.35, width: side * 0.6, height: side * 0.22)), .white, 0.55)
        }
    }

    private static func hex(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.alpha = min(1, age / 0.16) * (progress < 0.74 ? 1 : (1 - progress) / 0.26)
        pen.rotate(p.spin * age + p.phase)
        let tile: [CGPoint] = (0..<6).map { (corner: Int) -> CGPoint in
            let angle: Double = Double(corner) * Double.pi / 3 - Double.pi / 6
            return CGPoint(x: cos(angle) * side, y: sin(angle) * side)
        }
        pen.polygon(tile, color, 0.24)
        pen.stroke(tile + [tile[0]], width: max(1.2, side * 0.09), color, 0.92)
        pen.stroke(tile + [tile[0]], width: max(0.6, side * 0.035), .white, 0.55)
    }

    private static func bubble(_ p: EffectScript.Particle, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        let popping = max(0, progress - 0.88) / 0.12
        pen.alpha = min(1, progress / 0.08) * (1 - popping * 0.92)
        pen.scale(1 + popping * 0.45, 1 + popping * 0.45)
        pen.disc(.zero, side, color, 0.16)
        let rim = (0...32).map { CGPoint(x: cos(Double($0) * .pi / 16) * side, y: sin(Double($0) * .pi / 16) * side) }
        pen.stroke(rim, width: max(1, side * 0.075), color, 0.75)
        pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.56, y: -side * 0.62, width: side * 0.42, height: side * 0.26)), .white, 0.82)
        pen.disc(CGPoint(x: side * 0.36, y: side * 0.36), side * 0.11, .white, 0.5)
        guard popping > 0.08 else { return }
        for dot in 0..<6 {
            let a = Double(dot) * .pi / 3 + p.phase, reach = side * (1.05 + popping * 0.65)
            pen.disc(CGPoint(x: cos(a) * reach, y: sin(a) * reach), max(0.9, side * 0.11 * (1 - popping)), .white, 0.75 * (1 - popping))
        }
    }
}

extension EffectSoftShape {
    // MARK: Figures ported from the Canvas-only set (EffectRenderer+Figures, +Paper, EffectAdvanced)

    fileprivate static func defocus(_ p: EffectScript.Particle, age: Double, progress: Double, lightMode: Bool, pen: inout FigurePen) {
        pen.alpha = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        let c = lightMode ? EffectColor(red: 0.7, green: 0.8, blue: 0.93) : EffectColor(red: 0.92, green: 0.95, blue: 1)
        let peak = lightMode ? 0.26 : 0.2
        pen.glow(.zero, p.size, c, peak, c, peak * 0.7)
    }

    fileprivate static func ring(_ p: EffectScript.Particle, progress: Double, pen: inout FigurePen) {
        let side = p.size
        let eased = 1 - pow(1 - progress, 3)
        let radius = side * (0.15 + 0.85 * eased)
        if p.flip > 0 { pen.scale(1, p.flip) }
        // Enough corners that none shows: a chord strays from its arc by under a third of a point.
        let corners = min(120, max(40, Int(2.8 * radius.squareRoot() * 2.2)))
        let circle = (0...corners).map { k -> CGPoint in
            let a = Double(k % corners) / Double(corners) * 2 * .pi
            return CGPoint(x: cos(a) * radius, y: sin(a) * radius)
        }
        // A pressure front: it thins as it spreads, a bright edge in a wash of its own light.
        let lineW = max(0.9, side * 0.02 * (1 - progress) + 0.7), left = pow(1 - progress, 1.35)
        let color = p.color
        pen.glowLine(circle, lineW * 3.4, color, 0.55 * left)
        pen.glowLine(circle, lineW * 1.1, color, left)
        pen.stroke(circle, width: max(0.6, lineW * 0.3), .white, 0.7 * left)
    }

    fileprivate static func note(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.alpha = min(1, age / 0.18) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        pen.rotate(0.18 * sin(p.swayRate * age + p.phase))
        pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.45, y: side * 0.1, width: side * 0.62, height: side * 0.44)), color)
        var stem = ShapePath()
        stem.move(to: CGPoint(x: side * 0.12, y: side * 0.28))
        stem.addLine(to: CGPoint(x: side * 0.12, y: -side * 0.78))
        stem.addQuadCurve(to: CGPoint(x: side * 0.56, y: -side * 0.22), control: CGPoint(x: side * 0.62, y: -side * 0.62))
        for line in FigurePen.outlines(stem) { pen.stroke(line, width: max(1.4, side * 0.13), color) }
    }

    fileprivate static func balloon(_ p: EffectScript.Particle, age: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.rotate(0.12 * sin(p.swayRate * age + p.phase))
        pen.alpha = min(1, age / 0.15)
        let height = side * 1.2
        var string = ShapePath()
        string.move(to: CGPoint(x: 0, y: height / 2))
        string.addCurve(to: CGPoint(x: 0, y: height / 2 + side * 1.1), control1: CGPoint(x: side * 0.18, y: height / 2 + side * 0.35),
                        control2: CGPoint(x: -side * 0.18, y: height / 2 + side * 0.75))
        for line in FigurePen.outlines(string) { pen.stroke(line, width: 1, EffectColor(white: 0.55), 0.65) }
        pen.polygon([CGPoint(x: 0, y: height / 2 - 1), CGPoint(x: -side * 0.07, y: height / 2 + side * 0.08),
                     CGPoint(x: side * 0.07, y: height / 2 + side * 0.08)], color)
        pen.fill(ShapePath(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height)), color)
        pen.glow(CGPoint(x: -side * 0.18, y: -height * 0.22), height * 0.42, .white, 0.42, .white, 0.1)
        pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.31, y: -height * 0.36, width: side * 0.20, height: height * 0.28)), .white, 0.48)
    }

    fileprivate static func butterfly(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color
        pen.alpha = min(1, age / 0.25) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        if !p.orientToPath { pen.rotate(p.spin * sin(p.swayRate * age + p.phase)) }
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        switch EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Butterfly.butterfly) {
        case .bat:
            let flap = sin(p.flip * .pi * age + p.phase) * 0.55
            var bat = ShapePath()
            bat.move(to: at(0, -0.22))
            bat.addLine(to: at(-0.18, -0.48))
            bat.addLine(to: at(-0.28, -0.18))
            bat.addQuadCurve(to: at(-1.35, -0.35 + flap), control: at(-0.75, -0.65 + flap * 0.6))
            bat.addQuadCurve(to: at(-0.65, 0.22 + flap * 0.3), control: at(-0.95, 0.15 + flap * 0.5))
            bat.addQuadCurve(to: at(0, 0.32), control: at(-0.3, 0.08))
            bat.addQuadCurve(to: at(0.65, 0.22 + flap * 0.3), control: at(0.3, 0.08))
            bat.addQuadCurve(to: at(1.35, -0.35 + flap), control: at(0.95, 0.15 + flap * 0.5))
            bat.addQuadCurve(to: at(0.28, -0.18), control: at(0.75, -0.65 + flap * 0.6))
            bat.addLine(to: at(0.18, -0.48))
            pen.fill(bat, color)
        case .phoenix:
            let sway = sin(age * 6 + p.phase) * 0.16
            var feather = ShapePath()
            feather.move(to: at(0, -1.35))
            feather.addQuadCurve(to: at(sway, 1.25), control: at(0.72, -0.1))
            feather.addQuadCurve(to: at(0, -1.35), control: at(-0.52, 0.2))
            pen.fill(feather, EffectColor(red: 1, green: 0.22, blue: 0.08), 0.8)
            pen.fill(feather.applying(ShapeTransform(scaleX: 0.7, y: 0.85)), color)
            var quill = ShapePath()
            quill.move(to: at(0, -1.15))
            quill.addQuadCurve(to: at(sway, 1.35), control: at(0.1, 0))
            for line in FigurePen.outlines(quill) { pen.stroke(line, width: max(0.9, side * 0.08), .white, 0.7) }
        case .seed:
            for filament in 0..<7 {
                let angle = -.pi * 0.85 + Double(filament) / 6.0 * (.pi * 0.7)
                pen.stroke([at(0, -0.25), CGPoint(x: cos(angle) * side * 0.95, y: -side * 0.25 + sin(angle) * side * 0.85)],
                           width: max(0.8, side * 0.08), color, 0.88)
            }
            pen.stroke([at(0, -0.25), at(0, 0.82)], width: max(0.8, side * 0.08), color, 0.88)
            pen.fill(ShapePath(ellipseIn: CGRect(x: -side * 0.12, y: side * 0.7, width: side * 0.24, height: side * 0.36)),
                     EffectColor(red: 0.96, green: 0.86, blue: 0.62))
            pen.halo(at(0, -0.55), side * 0.42, .white, 0.45)
        case .butterfly:
            let flap = 0.20 + 0.80 * abs(sin(p.flip * .pi * age + p.phase))
            var wings = pen
            wings.shapes = []
            wings.scale(flap, 1)
            for d in [-1.0, 1.0] {
                var fore = ShapePath()
                fore.move(to: at(d * 0.06, -0.14))
                fore.addCurve(to: at(d * 1.15, -0.76), control1: at(d * 0.36, -0.88), control2: at(d * 0.92, -1.02))
                fore.addCurve(to: at(d * 0.08, 0.12), control1: at(d * 1.18, -0.24), control2: at(d * 0.62, 0.14))
                wings.fill(fore, color)
                var hind = ShapePath()
                hind.move(to: at(d * 0.08, 0.04))
                hind.addCurve(to: at(d * 0.72, 0.66), control1: at(d * 0.74, 0.06), control2: at(d * 0.92, 0.44))
                hind.addCurve(to: at(d * 0.06, 0.42), control1: at(d * 0.48, 0.84), control2: at(d * 0.18, 0.70))
                wings.fill(hind, color, 0.84)
                var vein = ShapePath()
                vein.move(to: at(d * 0.1, -0.1))
                vein.addQuadCurve(to: at(d * 0.92, -0.62), control: at(d * 0.54, -0.56))
                vein.move(to: at(d * 0.1, 0.08))
                vein.addQuadCurve(to: at(d * 0.56, 0.48), control: at(d * 0.42, 0.22))
                for line in FigurePen.outlines(vein) { wings.stroke(line, width: max(0.6, side * 0.045), .white, 0.32) }
                wings.disc(at(d * 0.78, -0.52), side * 0.11, .white, 0.68)
                wings.disc(at(d * 0.46, 0.44), side * 0.08, .white, 0.45)
            }
            pen.shapes += wings.shapes
            pen.stroke([at(0, -0.52), at(0, 0.52)], width: side * 0.12, EffectColor(red: 0.18, green: 0.14, blue: 0.12))
            for d in [-1.0, 1.0] {
                var antenna = ShapePath()
                antenna.move(to: at(0, -0.54))
                antenna.addQuadCurve(to: at(d * 0.22, -0.92), control: at(d * 0.06, -0.78))
                for line in FigurePen.outlines(antenna) {
                    pen.stroke(line, width: max(0.6, side * 0.04), EffectColor(red: 0.2, green: 0.16, blue: 0.14), 0.75)
                }
            }
        }
    }

    fileprivate static func orb(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let r = p.size, color = p.color
        pen.alpha = min(1, age / 0.2) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        for beat in p.beats {
            let since = age - beat
            if since >= 0, since < 0.24 { let k = 1 + 0.14 * sin(since / 0.24 * .pi); pen.scale(k, k) }
        }
        func circle(_ radius: Double) -> [CGPoint] {
            (0...36).map { CGPoint(x: cos(Double($0) * .pi / 18) * radius, y: sin(Double($0) * .pi / 18) * radius) }
        }
        switch EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Orb.moon) {
        case .bobaPearl:
            pen.disc(.zero, r, EffectColor(red: 0.10, green: 0.05, blue: 0.03))
            pen.glow(CGPoint(x: -r * 0.28, y: -r * 0.28), r * 0.9, EffectColor(red: 0.38, green: 0.22, blue: 0.12), 1,
                     EffectColor(red: 0.14, green: 0.07, blue: 0.04), 0.8)
            pen.fill(ShapePath(ellipseIn: CGRect(x: -r * 0.45, y: -r * 0.52, width: r * 0.38, height: r * 0.24)), .white, 0.62)
        case .blackHole:
            pen.glow(.zero, r * 2.1, color, 0.95, color, 0.35)
            pen.disc(.zero, r * 0.92, .black)
            pen.stroke(circle(r * 0.98), width: max(1.5, r * 0.07), .white, 0.85)
            pen.stroke(circle(r * 1.15), width: max(2.0, r * 0.1), color, 0.75)
        case .eclipse:
            pen.glow(.zero, r * 1.65, color, 0.9, color, 0.35)
            pen.disc(.zero, r, EffectColor(red: 0.02, green: 0.02, blue: 0.05))
            pen.stroke(circle(r * 1.02), width: max(1.4, r * 0.055), color, 0.9)
        case .discoBall:
            pen.stroke([CGPoint(x: 0, y: -r * 6), CGPoint(x: 0, y: -r)], width: 1.5, .white, 0.45)
            pen.halo(.zero, r * 1.4, color, 0.35)
            pen.disc(.zero, r, EffectColor(white: 0.45))
            pen.glow(CGPoint(x: -r * 0.25, y: -r * 0.25), r * 0.85, .white, 1, EffectColor(white: 0.72), 0.8)
            let rot = age * max(0.8, abs(p.spin))
            for row in -2...2 {
                let y = Double(row) * r * 0.34
                let rowW = sqrt(max(0, r * r - y * y)) * 0.88
                for col in 0..<5 {
                    let phase = Double(col) / 5.0 * .pi + rot
                    let x = cos(phase) * rowW
                    let glint = pow(max(0, sin(phase * 2 + Double(row))), 3)
                    let w = r * 0.22 * max(0.25, abs(sin(phase)))
                    pen.fill(ShapePath(CGRect(x: x - w / 2, y: y - r * 0.12, width: w, height: r * 0.24)), .white, 0.22 + 0.72 * glint)
                }
            }
        case .skyLantern:
            let flicker = 0.85 + 0.15 * sin(age * 14 + p.phase)
            let h = r * 1.35
            var lantern = ShapePath()
            lantern.move(to: CGPoint(x: -r * 0.65, y: -h * 0.5))
            lantern.addQuadCurve(to: CGPoint(x: r * 0.65, y: -h * 0.5), control: CGPoint(x: 0, y: -h * 0.68))
            lantern.addQuadCurve(to: CGPoint(x: r * 0.42, y: h * 0.45), control: CGPoint(x: r * 0.85, y: 0))
            lantern.addLine(to: CGPoint(x: -r * 0.42, y: h * 0.45))
            lantern.addQuadCurve(to: CGPoint(x: -r * 0.65, y: -h * 0.5), control: CGPoint(x: -r * 0.85, y: 0))
            pen.fill(lantern, color)
            pen.glow(CGPoint(x: 0, y: h * 0.22), h * 0.62, .white, 0.95 * flicker, EffectColor(red: 1, green: 0.84, blue: 0.35), 0.9)
            pen.disc(CGPoint(x: 0, y: h * 0.36), r * 0.16 * flicker, .white, 0.92)
        case .sunCore:
            pen.glow(.zero, r * 1.9, .white, 1, color, 0.9)
        case .moon:
            pen.halo(.zero, r * 1.6, color, 0.55)
            pen.disc(.zero, r, color)
            pen.glow(CGPoint(x: -r * 0.22, y: -r * 0.22), r * 0.8, .white, 0.9, color, 0.6)
            for (cx, cy, cr) in [(-0.28, -0.15, 0.22), (0.24, 0.18, 0.26), (0.12, -0.34, 0.14), (-0.12, 0.32, 0.16)] {
                pen.disc(CGPoint(x: cx * r, y: cy * r), cr * r, EffectColor(red: 0.68, green: 0.62, blue: 0.5), 0.18)
            }
        }
    }
}

/// Collects a figure's parts in its own coordinates and emits them in stage coordinates.
fileprivate struct FigurePen {
    var transform: ShapeTransform
    var alpha: Double
    /// The particle colour's own opacity, for parts not drawn in that colour (which already carries it).
    let fade: Double
    var shapes: [EffectSoftShape] = []

    init(transform: ShapeTransform, alpha: Double, fade: Double) {
        (self.transform, self.alpha, self.fade) = (transform, alpha, fade)
    }

    mutating func rotate(_ angle: Double) { transform = transform.rotated(by: angle) }
    mutating func scale(_ x: Double, _ y: Double) { transform = transform.scaledBy(x: x, y: y) }

    private var widthScale: Double { sqrt(abs(transform.a * transform.d - transform.b * transform.c)) }
    private var isUniform: Bool {
        abs(hypot(transform.a, transform.b) - hypot(transform.c, transform.d)) < 0.02 * hypot(transform.a, transform.b)
    }
    private func stop(_ color: EffectColor, _ opacity: Double) -> EffectSoftShape.Stop {
        let plain = color == .white || color == .black
        return .init(color: color, alpha: opacity * alpha * (plain ? fade : 1))
    }

    mutating func polygon(_ points: [CGPoint], _ color: EffectColor, _ opacity: Double = 1) {
        guard points.count > 2, alpha > 0.002 else { return }
        var shape = EffectSoftShape.polyline(points.map { transform.apply($0) }, 0, stop(color, opacity))
        shape.closed = true
        shapes.append(shape)
    }

    mutating func fill(_ path: ShapePath, _ color: EffectColor, _ opacity: Double = 1) {
        for outline in Self.outlines(path) { polygon(outline, color, opacity) }
    }

    mutating func stroke(_ points: [CGPoint], width: Double, _ color: EffectColor, _ opacity: Double = 1) {
        guard points.count > 1, alpha > 0.002 else { return }
        shapes.append(.polyline(points.map { transform.apply($0) }, max(0.35, width / 2 * widthScale), stop(color, opacity)))
    }

    /// A line of light, gone `radius` away from it.
    mutating func glowLine(_ points: [CGPoint], _ radius: Double, _ color: EffectColor, _ opacity: Double) {
        guard points.count > 1, alpha > 0.002 else { return }
        shapes.append(.glowLine(points.map { transform.apply($0) }, max(0.5, radius * widthScale), stop(color, opacity)))
    }

    /// A disc; foreshortened to an ellipse when the figure is tumbling.
    mutating func disc(_ center: CGPoint, _ radius: Double, _ color: EffectColor, _ opacity: Double = 1) {
        guard alpha > 0.002 else { return }
        guard !isUniform else {
            shapes.append(.disc(transform.apply(center), radius * widthScale, .solid(stop(color, opacity))))
            return
        }
        polygon((0..<20).map { CGPoint(x: center.x + cos(Double($0) * .pi / 10) * radius, y: center.y + sin(Double($0) * .pi / 10) * radius) },
                color, opacity)
    }

    /// A three-stop radial glow: `inner` at the centre, `mid` halfway, clear at the rim.
    mutating func glow(_ center: CGPoint, _ radius: Double, _ inner: EffectColor, _ innerOpacity: Double, _ mid: EffectColor, _ midOpacity: Double) {
        guard alpha > 0.002 else { return }
        shapes.append(.disc(transform.apply(center), radius * widthScale,
                            .radial(inner: stop(inner, innerOpacity), mid: stop(mid, midOpacity))))
    }

    mutating func halo(_ center: CGPoint, _ radius: Double, _ color: EffectColor, _ opacity: Double) {
        guard alpha > 0.002 else { return }
        shapes.append(.disc(transform.apply(center), radius * widthScale, .fade(stop(color, opacity))))
    }

    /// `path`'s subpaths as polylines, curves in six steps.
    package static func outlines(_ path: ShapePath) -> [[CGPoint]] {
        var all: [[CGPoint]] = [], current: [CGPoint] = []
        func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        for element in path.elements {
            switch element {
            case let .move(to):
                if current.count > 1 { all.append(current) }
                current = [to]
            case let .line(to): current.append(to)
            case let .quadCurve(to, control):
                let from = current.last ?? to
                for k in 1...6 {
                    let t = Double(k) / 6
                    current.append(mix(mix(from, control, t), mix(control, to, t), t))
                }
            case let .curve(to, c1, c2):
                let from = current.last ?? to
                for k in 1...6 {
                    let t = Double(k) / 6
                    let a = mix(from, c1, t), b = mix(c1, c2, t), c = mix(c2, to, t)
                    current.append(mix(mix(a, b, t), mix(b, c, t), t))
                }
            case .closeSubpath: break
            }
        }
        if current.count > 1 { all.append(current) }
        return all
    }
}
