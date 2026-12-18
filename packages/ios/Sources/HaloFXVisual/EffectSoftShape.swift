import SwiftUI
import HaloFXCore

/// A soft fill both rasterisers draw the same way: a disc, or a round-capped segment, filled with one colour or a three-stop
/// radial falloff. Sparks, comets, burst flashes and glows (the fill-heavy kinds the GPU audit measured) are made of these,
/// so the Canvas renderer and the Metal renderer read one definition of how they look
/// ([GPU Implementation Plan](docs/effects/gpu/HALO_GPU_IMPLEMENTATION_PLAN.md) step 4).
package struct EffectSoftShape: Sendable, Equatable {
    package struct Stop: Sendable, Equatable {
        package var color: Color
        package var alpha: Double
    }

    package enum Fill: Sendable, Equatable {
        case solid(Stop)
        /// Stops at 0, ½ and 1 of the radius: `inner`, `mid`, then `mid`'s colour fully transparent.
        case radial(inner: Stop, mid: Stop)
        /// A soft disc through `EffectAdvanced.softDisc`'s sprite: alpha falls linearly to the rim, or (`billow`) to half at
        /// 55% of the radius and then to the rim. Discs only.
        case soft(Stop, billow: Bool)
        /// A disc fading linearly from the colour at the centre to clear at the rim (a two-stop radial gradient). Discs only.
        case fade(Stop)
        /// A lens bokeh disc: 65% of the alpha at the centre, 50% at 58%, 16% at 84%, clear at the rim. Discs only.
        case lens(Stop)
        /// The Light Mode backdrop, a soft night window: from 8% of the radius out, 92%, 64% (at 55%), 22% (at 88%) and 8%
        /// (at the rim) of the alpha. Discs only; the disc is sized to cover the screen.
        case night(Stop)
        /// A smoke puff: `EffectPuffSprites` sprite `sprite`, turned `rotation` radians, filling the disc's square, its grey
        /// light multiplied by the colour at the stop's alpha. Discs only.
        case puff(Stop, sprite: Int, rotation: Double)

        /// One colour whose alpha falls through `alpha` at the centre, (`at1`, `alpha1`), (`at2`, `alpha2`) to 0 at the rim:
        /// how the Metal renderer evaluates `soft` and `lens`. Nil for the other fills.
        package var profile: (alpha: Double, at1: Double, alpha1: Double, at2: Double, alpha2: Double)? {
            switch self {
            case let .soft(stop, billow): (stop.alpha, billow ? 0.55 : 0.5, stop.alpha * 0.5, billow ? 0.55 : 0.5, stop.alpha * 0.5)
            case let .lens(stop): (stop.alpha * 0.65, 0.58, stop.alpha * 0.5, 0.84, stop.alpha * 0.16)
            case let .fade(stop): (stop.alpha, 0.5, stop.alpha * 0.5, 0.5, stop.alpha * 0.5)
            case .solid, .radial, .night, .puff: nil
            }
        }
    }

    /// The segment's ends; a disc has `from == to`.
    package var from: CGPoint
    package var to: CGPoint
    package var radius: Double
    package var fill: Fill
    /// When not empty, the shape is this polyline stroked `radius` either side with round caps and joins, filled once where
    /// it overlaps itself (as a stroked path is), and `from`/`to` are unused. Solid fills only.
    package var points: [CGPoint] = []
    /// With `points`: the outline is closed and filled instead of stroked.
    package var closed = false
    /// With a closed outline: its alpha falls along an axis instead of being uniform (light cones, ray fans, aurora
    /// curtains). The GPU compositor draws it as shape kind 9.
    package var ramp: Ramp?

    /// The solid fill's colour at `alpha0` at `from`, through (`at1`, `alpha1`) and (`at2`, `alpha2`) to clear at `to`:
    /// along the line from `from` to `to`, or (`radial`) with the distance from `from`.
    package struct Ramp: Sendable, Equatable {
        package var radial: Bool
        package var from: CGPoint
        package var to: CGPoint
        package var alpha0: Double
        package var at1: Double
        package var alpha1: Double
        package var at2: Double
        package var alpha2: Double

        package init(radial: Bool, from: CGPoint, to: CGPoint, alpha0: Double, at1: Double, alpha1: Double, at2: Double,
                     alpha2: Double) {
            (self.radial, self.from, self.to, self.alpha0) = (radial, from, to, alpha0)
            (self.at1, self.alpha1, self.at2, self.alpha2) = (at1, alpha1, at2, alpha2)
        }

        /// The alpha at `t` (0 at `from`, 1 at `to`), as the GPU evaluates it.
        package func alpha(at t: Double) -> Double {
            let u = min(max(t, 0), 1)
            if u < at1 { return alpha0 + (alpha1 - alpha0) * u / max(at1, 1e-4) }
            if u < at2 { return alpha1 + (alpha2 - alpha1) * (u - at1) / max(at2 - at1, 1e-4) }
            return alpha2 * (1 - (u - at2) / max(1 - at2, 1e-4))
        }
    }

    /// A closed outline filled with `color`, its alpha following `ramp`.
    package static func ramped(_ outline: [CGPoint], _ color: Color, _ ramp: Ramp) -> Self {
        var shape = Self.polyline(outline, 0, Stop(color: color, alpha: 1))
        shape.closed = true
        shape.ramp = ramp
        return shape
    }

    package static func disc(_ center: CGPoint, _ radius: Double, _ fill: Fill) -> Self {
        Self(from: center, to: center, radius: radius, fill: fill)
    }

    package static func polyline(_ points: [CGPoint], _ radius: Double, _ stop: Stop) -> Self {
        Self(from: points.first ?? .zero, to: points.last ?? .zero, radius: radius, fill: .solid(stop), points: points)
    }

    package var isDisc: Bool { from == to }

    /// Draws exactly what the Canvas renderer drew before shapes existed (same paths, styles and gradients).
    package static func draw(_ shapes: [Self], in context: GraphicsContext) {
        for shape in shapes {
            if let first = shape.points.first, case let .solid(stop) = shape.fill {
                var path = Path()
                path.move(to: first)
                for point in shape.points.dropFirst() { path.addLine(to: point) }
                if shape.closed, let ramp = shape.ramp {
                    path.closeSubpath()
                    let base = stop.color.opacity(stop.alpha)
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
                    context.fill(path, with: .color(stop.color.opacity(stop.alpha)))
                    continue
                }
                context.stroke(path, with: .color(stop.color.opacity(stop.alpha)),
                               style: StrokeStyle(lineWidth: shape.radius * 2, lineCap: .round, lineJoin: .round))
                continue
            }
            switch shape.fill {
            case let .solid(stop):
                if shape.isDisc {
                    context.fill(circle(shape.from, shape.radius), with: .color(stop.color.opacity(stop.alpha)))
                } else {
                    var path = Path()
                    path.move(to: shape.from)
                    path.addLine(to: shape.to)
                    context.stroke(path, with: .color(stop.color.opacity(stop.alpha)),
                                   style: StrokeStyle(lineWidth: shape.radius * 2, lineCap: .round))
                }
            case let .radial(inner, mid):
                let gradient = Gradient(colors: [inner.color.opacity(inner.alpha), mid.color.opacity(mid.alpha), mid.color.opacity(0)])
                context.fill(circle(shape.from, shape.radius),
                             with: .radialGradient(gradient, center: shape.from, startRadius: 0, endRadius: shape.radius))
            case let .soft(stop, billow):
                EffectAdvanced.softDisc(shape.from, radius: shape.radius, color: stop.color, alpha: stop.alpha, mid: billow ? 0.5 : nil,
                                        in: context)
            case let .night(stop):
                let a = stop.alpha
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: stop.color.opacity(a * 0.92), location: 0.0),
                        .init(color: stop.color.opacity(a * 0.64), location: 0.55),
                        .init(color: stop.color.opacity(a * 0.22), location: 0.88),
                        .init(color: stop.color.opacity(a * 0.08), location: 1.0),
                    ]),
                    center: shape.from, startRadius: shape.radius * 0.08, endRadius: shape.radius))
            case let .fade(stop):
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(colors: [stop.color.opacity(stop.alpha), stop.color.opacity(0)]),
                    center: shape.from, startRadius: 0, endRadius: shape.radius))
            case let .puff(stop, sprite, rotation):
                var puff = context
                puff.opacity *= stop.alpha
                puff.addFilter(.colorMultiply(stop.color))
                puff.translateBy(x: shape.from.x, y: shape.from.y)
                puff.rotate(by: .radians(rotation))
                let r = shape.radius
                puff.draw(EffectPuffSprites.images[EffectPuffSprites.layer(sprite)], in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
            case let .lens(stop):
                let a = stop.alpha
                context.fill(circle(shape.from, shape.radius), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: stop.color.opacity(a * 0.65), location: 0.0),
                        .init(color: stop.color.opacity(a * 0.50), location: 0.58),
                        .init(color: stop.color.opacity(a * 0.16), location: 0.84),
                        .init(color: stop.color.opacity(0), location: 1.0),
                    ]),
                    center: shape.from, startRadius: 0, endRadius: shape.radius))
            }
        }
    }

    package static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Particle looks

    /// A back-layer glow.
    package static func glow(_ particle: EffectScript.Particle, progress: Double, center: CGPoint) -> [Self] {
        let radius = particle.size * (0.8 + 0.2 * progress)
        let alpha = 0.55 * pow(sin(progress * .pi), 0.8)
        guard radius > 0.01, alpha > 0.001 else { return [] }
        return [.disc(center, radius, .radial(inner: Stop(color: particle.color, alpha: alpha),
                                              mid: Stop(color: particle.color, alpha: alpha * 0.35)))]
    }

    /// The backdrop and screen flashes of `script` at `time` on a `size` screen: under everything, never shaken. Each is a
    /// disc that covers the whole screen, so filling it fills the screen.
    package static func below(_ script: EffectScript, at time: Double, size: CGSize, lightMode: Bool) -> [Self] {
        var shapes: [Self] = []
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        // Past the corners by a margin, so the disc's antialiased rim never reaches the screen.
        let covering = hypot(size.width, size.height) / 2 + 4
        if script.backdrop > 0, script.duration > 0 {
            let bAge = time - script.backdropDelay
            if bAge > 0 {
                let fadeIn = min(1, bAge / max(0.05, script.backdropFadeIn))
                let holdEnd = script.backdropHoldEnd ?? script.duration
                let fadeOut = min(1, max(0, holdEnd - time) / 0.6)
                let strength = script.backdrop * min(fadeIn, fadeOut)
                if strength > 0.002 {
                    let stop = Stop(color: script.backdropColor, alpha: strength)
                    if lightMode {
                        // Soft radial night window in Light Mode preserves glow contrast without darkening outer chat chrome.
                        // Its radius already reaches past every corner from this centre.
                        shapes.append(.disc(CGPoint(x: size.width * 0.5, y: size.height * 0.42), hypot(size.width, size.height) * 0.62,
                                            .night(stop)))
                    } else {
                        shapes.append(.disc(middle, covering, .solid(stop)))
                    }
                }
            }
        }
        for flash in script.flashes {
            let age = time - flash.time
            guard age >= 0, age < flash.life else { continue }
            shapes.append(.disc(middle, covering, .solid(Stop(color: flash.color, alpha: flash.strength * (1 - age / flash.life)))))
        }
        return shapes
    }

    /// A trim-path stroke (calligraphy, constellations, morphing outlines): a glow, the line and a white core, drawn up to its
    /// head, with a bright tip while it writes when it twinkles.
    package static func stroke(_ particle: EffectScript.Particle, age: Double, progress: Double) -> [Self] {
        var pts = particle.points
        if particle.morphTarget.count == pts.count, !pts.isEmpty {
            // Shape & Growth morph: ease from the first shape to the second across the stroke's life.
            let u = progress < 0.5 ? 4 * progress * progress * progress : 1 - pow(-2 * progress + 2, 3) / 2
            pts = zip(pts, particle.morphTarget).map { a, b in CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u) }
        }
        guard pts.count >= 2 else { return [] }
        let alpha = min(1, age / 0.1) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        guard alpha > 0.005 else { return [] }
        let headFrac: Double
        let tailFrac: Double
        if particle.trail > 0.01 {
            headFrac = min(1, progress / (1 - particle.trail * 0.45))
            tailFrac = max(0, headFrac - particle.trail)
        } else {
            headFrac = min(1, progress / 0.42)
            tailFrac = 0
        }
        guard headFrac > tailFrac + 0.002 else { return [] }
        let segs = Double(pts.count - 1)
        func sample(_ frac: Double) -> CGPoint {
            let scaled = max(0, min(segs, frac * segs))
            let i0 = min(pts.count - 2, Int(floor(scaled)))
            let t = scaled - Double(i0)
            let p0 = pts[i0], p1 = pts[i0 + 1]
            return CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
        }
        let startIdx = Int(ceil(tailFrac * segs))
        let endIdx = Int(floor(headFrac * segs))
        let endPt = sample(headFrac)
        var line = [sample(tailFrac)]
        if startIdx <= endIdx {
            for idx in startIdx...endIdx where idx >= 0 && idx < pts.count { line.append(pts[idx]) }
        }
        line.append(endPt)
        let w = max(1, particle.size)
        let haloed = particle.twinkle || w <= 8
        // Tapered (capability C3): a writing stroke (with a trail) thickens from its tail to its head, like a comet; a drawn
        // line swells in the middle and thins to its ends, like a brush. Each layer is one closed outline, so the Canvas and
        // the GPU renderer fill exactly the same polygon.
        let profile: (Double) -> Double = particle.trail > 0.01
            ? { u in 0.18 + 0.82 * pow(u, 0.6) }
            : { u in 0.3 + 0.7 * pow(sin(.pi * u), 0.5) }
        func band(_ halfWidth: Double, _ stop: Stop) -> Self {
            var shape = Self.polyline(Self.taperedOutline(line, halfWidth: halfWidth, profile: profile), 0, stop)
            shape.closed = true
            return shape
        }
        var shapes: [Self] = []
        if haloed { shapes.append(band(w * 3.2 / 2, Stop(color: particle.color, alpha: alpha * 0.28))) }
        shapes.append(band(w / 2, Stop(color: particle.color, alpha: alpha * 0.94)))
        if haloed { shapes.append(band(max(0.8, w * 0.35) / 2, Stop(color: Color.white, alpha: alpha * 0.65))) }
        if particle.twinkle, headFrac < 0.995 {
            shapes.append(.disc(endPt, w * 2.2, .radial(inner: Stop(color: Color.white, alpha: alpha),
                                                        mid: Stop(color: particle.color, alpha: alpha * 0.55))))
        }
        return shapes
    }

    /// The closed outline of `line` drawn `halfWidth × profile(u)` either side, where `u` runs 0…1 along its length. Normals
    /// average the neighbouring segments without miter scaling, so sharp turns thin slightly instead of spiking.
    package static func taperedOutline(_ line: [CGPoint], halfWidth: Double, profile: (Double) -> Double) -> [CGPoint] {
        var pts: [CGPoint] = []
        for point in line where pts.last.map({ hypot(point.x - $0.x, point.y - $0.y) > 0.01 }) ?? true { pts.append(point) }
        guard pts.count >= 2 else { return [] }
        var lengths = [0.0]
        for i in 1..<pts.count { lengths.append(lengths[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)) }
        let total = max(lengths.last ?? 1, 1e-6)
        func direction(_ a: CGPoint, _ b: CGPoint) -> CGVector {
            let d = hypot(b.x - a.x, b.y - a.y)
            return CGVector(dx: (b.x - a.x) / d, dy: (b.y - a.y) / d)
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in pts.indices {
            let before = i > 0 ? direction(pts[i - 1], pts[i]) : direction(pts[i], pts[i + 1])
            let after = i < pts.count - 1 ? direction(pts[i], pts[i + 1]) : before
            var nx = -(before.dy + after.dy), ny = before.dx + after.dx
            let n = hypot(nx, ny)
            if n < 1e-6 { nx = -before.dy; ny = before.dx } else { nx /= n; ny /= n }
            let h = halfWidth * profile(lengths[i] / total)
            left.append(CGPoint(x: pts[i].x + nx * h, y: pts[i].y + ny * h))
            right.append(CGPoint(x: pts[i].x - nx * h, y: pts[i].y - ny * h))
        }
        return left + right.reversed()
    }

    /// A four-point twinkle star at `center`: a halo, the star and a white core, swelling in and out and spinning. `turn` is
    /// any extra rotation (a path-oriented particle's heading); `light` scales its opacity (beam-lit dust).
    package static func star(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, turn: Double,
                     light: Double) -> [Self] {
        let swell = sin(progress * .pi)
        let opacity = swell * light
        let side = particle.size, scale = 0.4 + 0.6 * swell
        let angle = turn + particle.spin * age + particle.phase
        let (c, s) = (cos(angle), sin(angle))
        func place(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: center.x + (x * c - y * s) * scale, y: center.y + (x * s + y * c) * scale)
        }
        var outline: [CGPoint] = []
        for corner in 0..<8 {
            let a = Double(corner) * .pi / 4 - .pi / 2
            let reach = corner % 2 == 0 ? side : side * 0.24
            outline.append(place(cos(a) * reach, sin(a) * reach))
        }
        var star = Self.polyline(outline, 0, Stop(color: particle.color, alpha: opacity))
        star.closed = true
        return [
            .disc(center, side * 1.15 * scale, .fade(Stop(color: particle.color, alpha: 0.35 * opacity))),
            star,
            .disc(center, side * 0.2 * scale, .solid(Stop(color: Color.white, alpha: 0.95 * opacity))),
        ]
    }

    /// A smoke puff: three drifting lobes, or (`billow` material) five rolling ones in a theme-aware tone.
    package static func smoke(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, lightMode: Bool) -> [Self] {
        if particle.material == .billow {
            return EffectAdvanced.billowLobes(particle, age: age, progress: progress, center: center, lightMode: lightMode)
        }
        let radius = particle.size * (0.42 + 1.18 * progress)
        let alpha = 0.28 * (1 - progress) * min(1, age / 0.1)
        guard radius > 0.01, alpha > 0.001 else { return [] }
        let drift = radius * 0.24
        let a = particle.phase + age * 0.6
        let lobes = [
            center,
            CGPoint(x: center.x + cos(a) * drift, y: center.y + sin(a) * drift * 0.7),
            CGPoint(x: center.x - cos(a + 1.1) * drift * 0.85, y: center.y - sin(a + 1.1) * drift * 0.6),
        ]
        return lobes.enumerated().compactMap { idx, lobe in
            let r = radius * (idx == 0 ? 1.0 : 0.76), la = alpha * (idx == 0 ? 0.75 : 0.45)
            // softDisc draws nothing this faint or small; neither does the plan.
            guard r > 0.01, la > 0.0005 else { return nil }
            // Textured (capability C4): a puff sprite reads as smoke where a soft disc reads as blur. The sprite is denser
            // than the disc's linear falloff only in its body, so the alpha gain keeps the puff's overall weight similar.
            return .disc(lobe, r * 1.25, .puff(Stop(color: particle.color, alpha: min(1, la * 2.4)), sprite: idx + Int(particle.phase * 7),
                                               rotation: particle.phase * 3 + Double(idx) * 1.3 + age * 0.25))
        }
    }

    /// Photographic out-of-focus lens bokeh: centre-weighted, no rim.
    package static func bokeh(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint) -> [Self] {
        let shimmer = particle.twinkle ? (0.78 + 0.22 * sin(age * 4.5 + particle.phase)) : 1.0
        let alpha = 0.26 * pow(sin(progress * .pi), 0.7) * shimmer
        guard alpha > 0.004 else { return [] }
        let r = particle.size * (0.97 + 0.03 * sin(age * 2.2 + particle.phase))
        return [.disc(center, r, .lens(Stop(color: particle.color, alpha: alpha)))]
    }

    /// A light-layer burst flash.
    package static func flash(_ particle: EffectScript.Particle, progress: Double, center: CGPoint) -> [Self] {
        let radius = particle.size * (0.35 + 0.9 * progress)
        let alpha = 1 - progress
        return [.disc(center, radius, .radial(inner: Stop(color: Color.white, alpha: alpha), mid: Stop(color: particle.color, alpha: alpha * 0.6)))]
    }

    /// A light-layer spark or comet: trail, head, white-hot core while it cools, and a comet's halo.
    package static func spark(_ particle: EffectScript.Particle, index: Int, time: Double, age: Double, progress: Double,
                      head: CGPoint, lights: [EffectScript.LightCone]) -> [Self] {
        var alpha = progress < 0.6 ? 1 : (1 - progress) / 0.4
        var color = particle.color.swiftUI
        var sizeScale = 1.0
        if particle.material == .ember {
            // Black-body cooling over the whole life: white-hot → yellow → orange → dull red, shrinking as it burns out.
            let emberHeat = EffectAdvanced.emberHeat(progress)
            color = EffectAdvanced.emberColor(emberHeat)
            sizeScale = 0.5 + 0.5 * emberHeat
            alpha = min(alpha, 0.35 + 0.65 * sqrt(emberHeat))
        } else if particle.material == .dust {
            let lit = EffectAdvanced.beamIllumination(lights, at: head, time: time)
            alpha *= 0.08 + 0.92 * lit
            sizeScale = 0.75 + 0.45 * lit
        }
        if particle.twinkle, progress > 0.4 {
            let tick = UInt32(truncatingIfNeeded: Int(time * 22))
            let hash = (UInt32(truncatingIfNeeded: index) &* 0x9E37_79B1) ^ (tick &* 0x85EB_CA77)
            if (hash >> 7) & 3 == 0 { alpha *= 0.12 }
        }
        // Smooth incandescent cooling ramp over the first 18% of spark life instead of a hard 0.07s snap.
        let heat = max(0, 1 - progress / 0.18)
        let cool = particle.material == .ember ? 0 : heat * heat
        var shapes: [Self] = []
        if particle.trail > 0 {
            let tail = particle.position(at: max(0, age - particle.trail))
            let middle = particle.position(at: max(0, age - particle.trail * 0.4))
            shapes.append(Self(from: tail, to: middle, radius: particle.size * sizeScale * 0.55,
                               fill: .solid(Stop(color: color, alpha: alpha * 0.28))))
            shapes.append(Self(from: middle, to: head, radius: particle.size * sizeScale * 0.75,
                               fill: .solid(Stop(color: color, alpha: alpha * 0.65))))
        }
        let headRadius = particle.size * sizeScale * (1 + 0.7 * cool)
        shapes.append(.disc(head, headRadius, .solid(Stop(color: color, alpha: alpha))))
        if cool > 0.02 {
            shapes.append(.disc(head, headRadius * (0.65 + 0.35 * cool), .solid(Stop(color: Color.white, alpha: alpha * cool))))
        }
        if particle.kind == .comet {
            shapes.append(.disc(head, particle.size * 3.4, .solid(Stop(color: color, alpha: alpha * 0.22))))
        }
        return shapes
    }
}

/// One frame's soft fills, in draw order, for the Metal renderer, and how much of the frame they cover. A frame is a pure
/// function of the script and show time, the same one `EffectRenderer.draw` evaluates.
package struct EffectFramePlan: Sendable {
    /// The backdrop and screen flashes (unshaken), back-layer glows, smoke and bokeh (normal blending), then the light layer
    /// (added light, alpha included, as `plusLighter` adds it).
    package var below: [EffectSoftShape] = []
    package var back: [EffectSoftShape] = []
    package var light: [EffectSoftShape] = []
    /// The scene's shake offset at this time.
    package var offset: CGVector = .zero
    /// Live particles this plan draws, and live particles it leaves to the Canvas renderer.
    package var covered = 0
    package var uncovered = 0

    /// Whether the GPU can draw every glow and every light-layer particle of `script`, so a frame can be split into Canvas
    /// below (backdrop, screen flashes), this plan, and Canvas above (front layer, vignettes, the message) with the exact
    /// back-to-front order of `EffectRenderer.draw`. False when the script has no soft fills at all (no layer to add).
    package static func coversSoftLayers(of script: EffectScript) -> Bool {
        guard !(script.back.isEmpty && script.light.isEmpty) else { return false }  // nothing for the GPU to draw
        // The GPU layer does not draw bloom yet: a show with bloom stays on Canvas rather than lose it (rule 4).
        guard !script.passes.contains(where: { $0.kind == .bloom }) else { return false }
        // Nor the cinematic features (camera, dynamic lights, fragments, life curves, stretch, elemental materials).
        guard !script.isCinematic else { return false }
        return script.back.allSatisfy { backKinds.contains($0.kind) } && script.light.allSatisfy { lightKinds.contains($0.kind) }
    }

    /// The kinds the plan draws, per layer.
    package static let backKinds: Set<EffectScript.Particle.Kind> = [.glow, .smoke, .bokeh, .stroke]
    package static let lightKinds: Set<EffectScript.Particle.Kind> = [.spark, .comet, .flash, .bokeh, .stroke, .star]

    /// `lightMode` must match the Canvas renderer's: the backdrop and billow smoke take their look from the theme.
    /// `density` thins as `EffectRenderer.draw` does, so the two backends drop the same particles.
    package static func build(_ script: EffectScript, at time: TimeInterval, size: CGSize, lightMode: Bool = false,
                              density: Double = 1) -> Self {
        var plan = Self()
        plan.below = EffectSoftShape.below(script, at: time, size: size, lightMode: lightMode)
        plan.offset = EffectRenderer.shakeOffset(script, at: time)
        for (index, raw) in script.back.enumerated() where EffectScript.keeps(raw.kind, index: index, density: density) {
            let particle = EffectRenderer.organic(raw, index: index, at: time, variation: script.variation)
            let age = time - particle.delay
            guard age >= 0, age <= particle.life else { continue }
            let progress = age / particle.life, center = particle.position(at: age)
            switch particle.kind {
            case .glow: plan.back += EffectSoftShape.glow(particle, progress: progress, center: center)
            case .smoke: plan.back += EffectSoftShape.smoke(particle, age: age, progress: progress, center: center, lightMode: lightMode)
            case .bokeh: plan.back += EffectSoftShape.bokeh(particle, age: age, progress: progress, center: center)
            case .stroke: plan.back += EffectSoftShape.stroke(particle, age: age, progress: progress)
            default:
                plan.uncovered += 1
                continue
            }
            plan.covered += 1
        }
        for (index, raw) in script.light.enumerated() where EffectScript.keeps(raw.kind, index: index, density: density) {
            let particle = EffectRenderer.organic(raw, index: 10_000 + index, at: time, variation: script.variation)
            let age = time - particle.delay
            guard age >= 0, age <= particle.life else { continue }
            let progress = age / particle.life, head = particle.position(at: age)
            switch particle.kind {
            case .spark, .comet:
                plan.light += EffectSoftShape.spark(particle, index: index, time: time, age: age, progress: progress, head: head,
                                                    lights: script.lights)
                plan.covered += 1
            case .flash:
                plan.light += EffectSoftShape.flash(particle, progress: progress, center: head)
                plan.covered += 1
            case .bokeh:
                plan.light += EffectSoftShape.bokeh(particle, age: age, progress: progress, center: head)
                plan.covered += 1
            case .stroke:
                plan.light += EffectSoftShape.stroke(particle, age: age, progress: progress)
                plan.covered += 1
            case .star:
                let light = particle.material == .dust ? EffectAdvanced.beamIllumination(script.lights, at: head, time: time) : 1
                plan.light += EffectSoftShape.star(particle, age: age, progress: progress, center: head,
                                                   turn: EffectRenderer.heading(particle, age: age), light: light)
                plan.covered += 1
            default:
                plan.uncovered += 1
            }
        }
        for (index, particle) in script.front.enumerated()
        where time >= particle.delay && time - particle.delay <= particle.life && EffectScript.keeps(particle.kind, index: index, density: density) {
            plan.uncovered += 1
        }
        return plan
    }
}
