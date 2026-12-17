import SwiftUI
import HaloFXCore

/// The drawn figures (paper, hearts, drops, flakes, shards, bursts, pixels, tiles, bubbles) as outlines the GPU compositor
/// fills. Geometry, timing and motion follow the Canvas drawing of the same kind (`EffectRenderer+Figures`, `+Paper`), so a
/// show keeps its shapes whichever backend draws it; linear gradients become a solid fill plus a lighter facet.
extension EffectSoftShape {
    /// The kinds `figure` outlines. Any other drawn kind (orbs, rays, emblems, …) is Canvas-only.
    package static let figureKinds: Set<EffectScript.Particle.Kind> = [
        .confetti, .shard, .drop, .heart, .flake, .burst, .pixel, .hex, .bubble,
    ]

    /// `particle` at `age`, in stage coordinates. Empty for a kind outside `figureKinds`.
    package static func figure(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                               turn: Double) -> [Self] {
        var pen = FigurePen(transform: CGAffineTransform(translationX: center.x, y: center.y).rotated(by: turn),
                            alpha: 1, fade: particle.color.opacity)
        switch particle.kind {
        case .confetti: paper(particle, age: age, progress: progress, pen: &pen)
        case .shard: shard(particle, age: age, progress: progress, pen: &pen)
        case .drop:
            let alpha = min(1, age / 0.1) * (progress < 0.85 ? 1 : (1 - progress) / 0.15)
            return [Self(from: particle.position(at: max(0, age - particle.trail)), to: center, radius: particle.size / 2,
                         fill: .solid(Stop(color: particle.color, alpha: alpha)))]
        case .heart: heart(particle, age: age, progress: progress, pen: &pen)
        case .flake: flake(particle, age: age, progress: progress, pen: &pen)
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
        let side = p.size, color = p.color.swiftUI
        let glideRate: Double? = if case let .glide(_, rate, _) = p.motion { rate } else { nil }
        let turn = glideRate.map { sin($0 * age + p.phase) } ?? cos(p.flip * age * 2 * .pi + p.phase)
        pen.rotate(p.spin * age + p.phase + p.glideTilt(at: age))
        pen.scale(1, max(abs(turn), glideRate == nil ? 0.12 : 0.3))
        let fadeIn = Int(p.trail) >= EffectShapeVariants.Confetti.petal.rawValue ? min(1, age / 0.4) : 1
        pen.alpha = fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
        let sheet = p.material == .paper || p.material == .foil
            ? EffectAdvanced.flipShade(color, turn: turn, material: p.material ?? .paper).opacity(p.color.opacity) : color
        switch EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Confetti.rectangle) {
        case .rectangle: pen.fill(Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5)), sheet)
        case .circle: pen.disc(.zero, side / 2, sheet)
        case .streamer:
            pen.stroke([CGPoint(x: 0, y: -side * 1.4), CGPoint(x: 0, y: side * 1.4)], width: side * 0.4, sheet)
        case .petal:
            var petal = Path()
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
            pen.fill(Path(CGRect(x: -side * 1.1, y: -side * 0.62, width: side * 2.2, height: side * 1.24)), sheet)
            let x = side * 0.92, y = side * 0.46
            pen.stroke([CGPoint(x: -x, y: -y), CGPoint(x: x, y: -y), CGPoint(x: x, y: y), CGPoint(x: -x, y: y), CGPoint(x: -x, y: -y)],
                       width: max(0.7, side * 0.08), .white, 0.55)
        case .candy:
            for sign in [-1.0, 1.0] {
                pen.polygon([CGPoint(x: sign * side * 0.65, y: 0), CGPoint(x: sign * side * 1.25, y: -side * 0.48),
                             CGPoint(x: sign * side * 1.25, y: side * 0.48)], color, 0.82)
            }
            pen.fill(Path(ellipseIn: CGRect(x: -side * 0.72, y: -side * 0.52, width: side * 1.44, height: side * 1.04)), color)
            pen.fill(Path(ellipseIn: CGRect(x: -side * 0.4, y: -side * 0.34, width: side * 0.52, height: side * 0.22)), .white, 0.55)
        case .miniHeart: pen.fill(EffectRenderer.heartPath(side * 1.4), color)
        case .diamond:
            let gem = [CGPoint(x: 0, y: -side), CGPoint(x: side * 0.7, y: 0), CGPoint(x: 0, y: side), CGPoint(x: -side * 0.7, y: 0)]
            pen.polygon(gem, color)
            pen.stroke(gem + [gem[0]], width: 0.7, .white, 0.65)
        case .sakura:
            var petal = Path()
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
            pen.disc(CGPoint(x: 0, y: side * 0.24), side * 0.36, Color(red: 0.78, green: 0.52, blue: 0.16))
            for (x, y, r) in [(-0.42, -0.18, 0.46), (0.42, -0.14, 0.44), (0.0, -0.44, 0.48), (-0.18, 0.26, 0.38), (0.26, 0.22, 0.36)] {
                let at = CGPoint(x: x * side, y: y * side)
                pen.disc(at, r * side + max(0.4, side * 0.032), Color(red: 0.74, green: 0.48, blue: 0.12), 0.48)
                pen.disc(at, r * side - max(0.4, side * 0.032), color)
            }
            pen.disc(CGPoint(x: 0, y: -side * 0.05), side * 0.28, Color(red: 0.98, green: 0.80, blue: 0.26), 0.75)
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
            var bloom = Path()
            bloom.move(to: CGPoint(x: 0, y: side * 0.85))
            bloom.addCurve(to: CGPoint(x: 0, y: -side * 0.85), control1: CGPoint(x: side * 0.95, y: side * 0.25),
                           control2: CGPoint(x: side * 0.82, y: -side * 0.72))
            bloom.addCurve(to: CGPoint(x: 0, y: side * 0.85), control1: CGPoint(x: -side * 0.82, y: -side * 0.72),
                           control2: CGPoint(x: -side * 0.95, y: side * 0.25))
            pen.fill(bloom, color, 0.9)
            pen.stroke([CGPoint(x: 0, y: side * 0.7), CGPoint(x: 0, y: -side * 0.35)], width: max(0.7, side * 0.08),
                       Color(red: 1, green: 0.92, blue: 0.55), 0.55)
        }
    }

    /// The three leaf species of `EffectRenderer.drawPaperLeaf`.
    private static func leaf(_ p: EffectScript.Particle, side: Double, pen: inout FigurePen) {
        let color = p.color.swiftUI, vein = max(0.55, side * 0.065)
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        switch Int(abs(p.phase * 100)) % 3 {
        case 0:
            let half = [(0.24, -0.52), (0.88, -0.56), (0.54, -0.06), (0.96, 0.22), (0.46, 0.44), (0.52, 0.72)]
            pen.polygon([at(0, -1.12)] + half.map { at($0.0, $0.1) } + [at(0, 0.56)] + half.reversed().map { at(-$0.0, $0.1) }, color)
            pen.stroke([at(0, 1.18), at(0, -0.82)], width: vein, .black, 0.22)
            pen.stroke([at(-0.62, -0.34), at(0, 0.22), at(0.62, -0.34)], width: vein, .black, 0.22)
            pen.stroke([at(-0.66, 0.18), at(0, 0.42), at(0.66, 0.18)], width: vein, .black, 0.22)
        case 1:
            var oval = Path()
            oval.move(to: at(0, -1))
            oval.addCurve(to: at(0, 1), control1: at(0.85, -0.45), control2: at(0.75, 0.5))
            oval.addCurve(to: at(0, -1), control1: at(-0.75, 0.5), control2: at(-0.85, -0.45))
            pen.fill(oval, color)
            pen.stroke([at(0, -0.8), at(0, 1.2)], width: vein, .black, 0.2)
            for y in [-0.32, 0.02, 0.34] { pen.stroke([at(-0.48, y - 0.22), at(0, y), at(0.48, y - 0.22)], width: vein, .black, 0.2) }
        default:
            var birch = Path()
            birch.move(to: at(0, -1.08))
            birch.addQuadCurve(to: at(0, 1.02), control: at(0.72, -0.12))
            birch.addQuadCurve(to: at(0, -1.08), control: at(-0.72, -0.12))
            pen.fill(birch, color)
            pen.stroke([at(0, -0.82), at(0, 1.22)], width: vein, .black, 0.2)
        }
    }

    private static func shard(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color.swiftUI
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
        let side = p.size, color = p.color.swiftUI
        if p.twinkle { pen.halo(.zero, side * 1.1, color, 0.45) }
        pen.fill(EffectRenderer.heartPath(side), color, 0.95)
        pen.fill(Path(ellipseIn: CGRect(x: -side * 0.34, y: -side * 0.3, width: side * 0.2, height: side * 0.13)), .white, 0.45)
    }

    private static func flake(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color.swiftUI
        pen.alpha = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        guard p.twinkle else {
            pen.halo(.zero, side * 1.45, Color(red: 0.38, green: 0.54, blue: 0.76), 0.34)
            pen.halo(.zero, side * 1.12, color, 0.95)
            if side > 3.5 {
                for sign in [-1.0, 1.0] {
                    pen.halo(CGPoint(x: cos(p.phase) * side * 0.26 * sign, y: sin(p.phase) * side * 0.22 * sign), side * 0.74, color, 0.55)
                }
            }
            return
        }
        pen.halo(.zero, side * 1.25, Color(red: 0.36, green: 0.52, blue: 0.74), 0.38)
        pen.rotate(p.spin * age + p.phase)
        if p.flip != 0 { pen.scale(1, max(0.28, abs(cos(p.flip * age * 2 * .pi + p.phase)))) }
        let crystal = EffectRenderer.crystalPath(EffectShapeVariants.Flake(rawValue: Int(p.trail) % 3) ?? .dendrite, side: side)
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
        pen.polygon(outline, p.color.swiftUI)
        pen.stroke(outline + [outline[0]], width: max(1.5, side * 0.03), .black, 0.55)
    }

    private static func pixel(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color.swiftUI
        pen.alpha = min(1, age / 0.12) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        if EffectShapeVariants.variant(p.trail, fallback: EffectShapeVariants.Pixel.cube) == .chevron {
            let chevron = [CGPoint(x: -side, y: side * 0.45), CGPoint(x: 0, y: -side * 0.55), CGPoint(x: side, y: side * 0.45)]
            pen.stroke(chevron, width: max(2, side * 0.32), color)
            pen.stroke(chevron, width: max(1, side * 0.12), .white, 0.65)
        } else {
            pen.fill(Path(CGRect(x: -side * 0.5, y: -side * 0.5, width: side, height: side)), color)
            pen.fill(Path(CGRect(x: -side * 0.3, y: -side * 0.35, width: side * 0.6, height: side * 0.22)), .white, 0.55)
        }
    }

    private static func hex(_ p: EffectScript.Particle, age: Double, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color.swiftUI
        pen.alpha = min(1, age / 0.16) * (progress < 0.74 ? 1 : (1 - progress) / 0.26)
        pen.rotate(p.spin * age + p.phase)
        let tile = (0..<6).map { CGPoint(x: cos(Double($0) * .pi / 3 - .pi / 6) * side, y: sin(Double($0) * .pi / 3 - .pi / 6) * side) }
        pen.polygon(tile, color, 0.24)
        pen.stroke(tile + [tile[0]], width: max(1.2, side * 0.09), color, 0.92)
        pen.stroke(tile + [tile[0]], width: max(0.6, side * 0.035), .white, 0.55)
    }

    private static func bubble(_ p: EffectScript.Particle, progress: Double, pen: inout FigurePen) {
        let side = p.size, color = p.color.swiftUI
        let popping = max(0, progress - 0.88) / 0.12
        pen.alpha = min(1, progress / 0.08) * (1 - popping * 0.92)
        pen.scale(1 + popping * 0.45, 1 + popping * 0.45)
        pen.disc(.zero, side, color, 0.16)
        let rim = (0...32).map { CGPoint(x: cos(Double($0) * .pi / 16) * side, y: sin(Double($0) * .pi / 16) * side) }
        pen.stroke(rim, width: max(1, side * 0.075), color, 0.75)
        pen.fill(Path(ellipseIn: CGRect(x: -side * 0.56, y: -side * 0.62, width: side * 0.42, height: side * 0.26)), .white, 0.82)
        pen.disc(CGPoint(x: side * 0.36, y: side * 0.36), side * 0.11, .white, 0.5)
        guard popping > 0.08 else { return }
        for dot in 0..<6 {
            let a = Double(dot) * .pi / 3 + p.phase, reach = side * (1.05 + popping * 0.65)
            pen.disc(CGPoint(x: cos(a) * reach, y: sin(a) * reach), max(0.9, side * 0.11 * (1 - popping)), .white, 0.75 * (1 - popping))
        }
    }
}

/// Collects a figure's parts in its own coordinates and emits them in stage coordinates.
private struct FigurePen {
    var transform: CGAffineTransform
    var alpha: Double
    /// The particle colour's own opacity, for parts not drawn in that colour (which already carries it).
    let fade: Double
    var shapes: [EffectSoftShape] = []

    init(transform: CGAffineTransform, alpha: Double, fade: Double) {
        (self.transform, self.alpha, self.fade) = (transform, alpha, fade)
    }

    mutating func rotate(_ angle: Double) { transform = transform.rotated(by: angle) }
    mutating func scale(_ x: Double, _ y: Double) { transform = transform.scaledBy(x: x, y: y) }

    private var widthScale: Double { sqrt(abs(transform.a * transform.d - transform.b * transform.c)) }
    private var isUniform: Bool {
        abs(hypot(transform.a, transform.b) - hypot(transform.c, transform.d)) < 0.02 * hypot(transform.a, transform.b)
    }
    private func stop(_ color: Color, _ opacity: Double) -> EffectSoftShape.Stop {
        let plain = color == .white || color == .black
        return .init(color: color, alpha: opacity * alpha * (plain ? fade : 1))
    }

    mutating func polygon(_ points: [CGPoint], _ color: Color, _ opacity: Double = 1) {
        guard points.count > 2, alpha > 0.002 else { return }
        var shape = EffectSoftShape.polyline(points.map { $0.applying(transform) }, 0, stop(color, opacity))
        shape.closed = true
        shapes.append(shape)
    }

    mutating func fill(_ path: Path, _ color: Color, _ opacity: Double = 1) {
        for outline in Self.outlines(path) { polygon(outline, color, opacity) }
    }

    mutating func stroke(_ points: [CGPoint], width: Double, _ color: Color, _ opacity: Double = 1) {
        guard points.count > 1, alpha > 0.002 else { return }
        shapes.append(.polyline(points.map { $0.applying(transform) }, max(0.35, width / 2 * widthScale), stop(color, opacity)))
    }

    /// A disc; foreshortened to an ellipse when the figure is tumbling.
    mutating func disc(_ center: CGPoint, _ radius: Double, _ color: Color, _ opacity: Double = 1) {
        guard alpha > 0.002 else { return }
        guard !isUniform else {
            shapes.append(.disc(center.applying(transform), radius * widthScale, .solid(stop(color, opacity))))
            return
        }
        polygon((0..<20).map { CGPoint(x: center.x + cos(Double($0) * .pi / 10) * radius, y: center.y + sin(Double($0) * .pi / 10) * radius) },
                color, opacity)
    }

    mutating func halo(_ center: CGPoint, _ radius: Double, _ color: Color, _ opacity: Double) {
        guard alpha > 0.002 else { return }
        shapes.append(.disc(center.applying(transform), radius * widthScale, .fade(stop(color, opacity))))
    }

    /// `path`'s subpaths as polylines, curves in six steps.
    static func outlines(_ path: Path) -> [[CGPoint]] {
        var all: [[CGPoint]] = [], current: [CGPoint] = []
        func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        path.forEach { element in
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
