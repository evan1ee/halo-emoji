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

/// A soft fill the Canvas renderer and the Metal compositor draw the same way: a disc, or a round-capped segment, filled with one colour or a three-stop
/// radial falloff. Sparks, comets, burst flashes and glows (the fill-heavy kinds the GPU audit measured) are made of these,
/// so both read one definition of how they look.
package struct EffectSoftShape: Sendable, Equatable {
    package struct Stop: Sendable, Equatable {
        package var color: EffectColor
        package var alpha: Double

        package init(color: EffectColor, alpha: Double) { (self.color, self.alpha) = (color, alpha) }
    }

    package enum Fill: Sendable, Equatable {
        case solid(Stop)
        /// Stops at 0, ½ and 1 of the radius: `inner`, `mid`, then `mid`'s colour fully transparent.
        case radial(inner: Stop, mid: Stop)
        /// A soft disc through `EffectAdvanced.softDisc`'s sprite: alpha falls linearly to the rim, or (`billow`) to half at
        /// 55% of the radius and then to the rim. Discs only.
        case soft(Stop, billow: Bool)
        /// Fading from the colour at the centre to clear at the rim. A disc, or an open polyline: a line of light with no edge.
        case fade(Stop)
        /// A lens bokeh disc: 65% of the alpha at the centre, 50% at 58%, 16% at 84%, clear at the rim. Discs only.
        case lens(Stop)
        /// The Light Mode backdrop, a soft night window: from 8% of the radius out, 92%, 64% (at 55%), 22% (at 88%) and 8%
        /// (at the rim) of the alpha. Discs only; the disc is sized to cover the screen.
        case night(Stop)
        /// A smoke puff: `EffectPuffSprites` sprite `sprite`, turned `rotation` radians, filling the disc's square, its grey
        /// light multiplied by the colour at the stop's alpha. Discs only.
        /// `wear`: how much of its life is over (0 … 1), which breaks up its edge; `flow`: how far its folds have rolled.
        case puff(Stop, sprite: Int, rotation: Double, wear: Double, flow: Double)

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
    /// it overlaps itself (as a stroked path is), and `from`/`to` are unused. Solid fills, and `fade` on an open line.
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
    package init(from: CGPoint, to: CGPoint, radius: Double, fill: Fill, points: [CGPoint] = [], closed: Bool = false,
                 ramp: Ramp? = nil) {
        (self.from, self.to, self.radius, self.fill) = (from, to, radius, fill)
        (self.points, self.closed, self.ramp) = (points, closed, ramp)
    }

    package static func ramped(_ outline: [CGPoint], _ color: EffectColor, _ ramp: Ramp) -> Self {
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

    /// A line of light: brightest along `points`, gone `radius` away from them.
    package static func glowLine(_ points: [CGPoint], _ radius: Double, _ stop: Stop) -> Self {
        Self(from: points.first ?? .zero, to: points.last ?? .zero, radius: radius, fill: .fade(stop), points: points)
    }

    /// A drop of light or water in flight: a point at the start of `path` that swells to a round front of `radius` at its end.
    package static func streak(_ path: [CGPoint], _ radius: Double, _ stop: Stop) -> Self {
        guard let head = path.last, let tail = path.first else { return .disc(.zero, 0, .solid(stop)) }
        let reach = hypot(head.x - tail.x, head.y - tail.y)
        guard reach > radius * 0.7 else { return .disc(head, radius, .solid(stop)) }
        var before = tail
        for point in path.dropLast().reversed() where hypot(head.x - point.x, head.y - point.y) > 0.05 { before = point; break }
        let step = max(hypot(head.x - before.x, head.y - before.y), 1e-6)
        let ux = (head.x - before.x) / step, uy = (head.y - before.y) / step
        // The front's half circle: how far past the head, and how wide there.
        let nose = [(0.5, 0.866), (0.866, 0.5), (1.0, 0.0)]
        let line = path + nose.map { CGPoint(x: head.x + ux * radius * $0.0, y: head.y + uy * radius * $0.0) }
        let total = reach + radius
        var outline = taperedOutline(line, halfWidth: radius) { u in
            let past = (u * total - reach) / radius
            return past > 0 ? max(0, 1 - past * past).squareRoot() : pow(max(0, u * total / reach), 0.75)
        }
        if outline.count < 3 { outline = [tail, head, head] }
        var shape = Self(from: outline[0], to: head, radius: 0, fill: .solid(stop), points: outline)
        shape.closed = true
        return shape
    }

    package var isDisc: Bool { from == to }

    // MARK: Particle looks

    /// A back-layer glow.
    package static func glow(_ particle: EffectScript.Particle, progress: Double, center: CGPoint) -> [Self] {
        let radius = particle.size * (0.8 + 0.2 * progress)
        let alpha = 0.55 * pow(sin(progress * .pi), 0.8)
        guard radius > 0.01, alpha > 0.001 else { return [] }
        return [.disc(center, radius, .radial(inner: Stop(color: particle.color, alpha: alpha),
                                              mid: Stop(color: particle.color, alpha: alpha * 0.35)))]
    }

    /// How much of a backdrop's opacity a light page gets at its middle, and at 55 %, 88 % and all of the way out. The dusk covers
    /// the whole stage, or sparks and glows bleach out against the white, and only eases a little toward the edges.
    package static let nightStops = (1.0, 0.96, 0.84, 0.74)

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
                        // Dusk falls over a light page so that light has something to shine against.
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
        if haloed { shapes.append(.glowLine(line, w * 3.2, Stop(color: particle.color, alpha: alpha * 0.42))) }
        shapes.append(band(w / 2, Stop(color: particle.color, alpha: alpha * 0.94)))
        if haloed { shapes.append(band(max(0.8, w * 0.35) / 2, Stop(color: EffectColor.white, alpha: alpha * 0.65))) }
        if particle.twinkle, headFrac < 0.995 {
            shapes.append(.disc(endPt, w * 2.2, .radial(inner: Stop(color: EffectColor.white, alpha: alpha),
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
        func direction(_ a: CGPoint, _ b: CGPoint) -> EffectVector {
            let d = hypot(b.x - a.x, b.y - a.y)
            return EffectVector(dx: (b.x - a.x) / d, dy: (b.y - a.y) / d)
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
            .disc(center, side * 0.2 * scale, .solid(Stop(color: EffectColor.white, alpha: 0.95 * opacity))),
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
            return .disc(lobe, r * 1.25, .puff(Stop(color: particle.color, alpha: min(1, la * 1.7)), sprite: idx + Int(particle.phase * 7),
                                               rotation: EffectAdvanced.upright(particle.phase * 3 + Double(idx) * 1.3) + age * 0.1,
                                               wear: progress, flow: age + particle.phase + Double(idx) * 3))
        }
    }

    /// A lightning channel: `points` broken into finer and finer kinks, so it is ragged at every scale, that jump to a new
    /// course some twenty times a second as each stroke re-strikes. A thin white-hot core in a tight sheath and a wide, faint glow.
    package static func bolt(_ particle: EffectScript.Particle, age: Double, progress: Double, time: Double) -> [Self] {
        guard particle.points.count >= 2 else { return [] }
        let flicker = 0.55 + 0.45 * abs(sin(time * 42 + particle.phase))
        let alpha = pow(1 - progress, 1.4) * flicker
        guard alpha > 0.004 else { return [] }
        let strike = floor(age * 20)
        func jitter(_ i: Int, _ level: Double) -> Double {
            let v = sin(Double(i) * 12.9898 + level * 37.719 + particle.phase * 78.233 + strike * 4.1414) * 43758.5453
            return (v - floor(v)) * 2 - 1
        }
        var line = particle.points
        for level in 1...2 {
            var finer: [CGPoint] = []
            finer.reserveCapacity(line.count * 2)
            for i in 0..<(line.count - 1) {
                let a = line[i], b = line[i + 1]
                let shift = jitter(i, Double(level)) * 0.17
                finer.append(a)
                finer.append(CGPoint(x: (a.x + b.x) / 2 - (b.y - a.y) * shift, y: (a.y + b.y) / 2 + (b.x - a.x) * shift))
            }
            finer.append(line[line.count - 1])
            line = finer
        }
        let w = particle.size
        // The faint wide light follows the channel's course, not its every kink.
        return [.glowLine(particle.points, w * 6, Stop(color: particle.color, alpha: alpha * 0.2)),
                .glowLine(line, w * 1.3, Stop(color: particle.color, alpha: alpha * 0.8)),
                .polyline(line, max(0.4, w * 0.24), Stop(color: .white, alpha: min(1, alpha * 1.25)))]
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
        // A point too bright to look at that is gone at once, in a glare that outlives it: never a lit disc.
        let glare = particle.size * (0.7 + 0.6 * progress), core = particle.size * 0.3 * (1 - 0.6 * progress)
        let alpha = pow(1 - progress, 2.2)
        guard alpha > 0.002 else { return [] }
        return [.disc(center, glare, .radial(inner: Stop(color: particle.color, alpha: alpha * 0.42), mid: Stop(color: particle.color, alpha: alpha * 0.09))),
                .disc(center, core, .radial(inner: Stop(color: EffectColor.white, alpha: alpha), mid: Stop(color: particle.color, alpha: alpha * 0.5)))]
    }

    /// A light-layer spark or comet: trail, head, white-hot core while it cools, and a comet's halo.
    package static func spark(_ particle: EffectScript.Particle, index: Int, time: Double, age: Double, progress: Double,
                      head: CGPoint, lights: [EffectScript.LightCone]) -> [Self] {
        var alpha = progress < 0.6 ? 1 : (1 - progress) / 0.4
        var color = particle.color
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
        // What a camera's open shutter sees: the path flown in the last moment (all of `trail` when it leaves one), one streak
        // drawn to a point behind a hot head.
        let exposure = min(age, max(particle.trail, 1.0 / 90))
        let path = (0...6).map { step in
            step == 6 ? head : particle.position(at: age - exposure * (1 - Double(step) / 6))
        }
        let radius = particle.size * sizeScale * 0.8
        var shapes: [Self] = []
        if particle.trail > 0 { shapes.append(.glowLine([path[0], path[2], path[4], head], radius * 3.2, Stop(color: color, alpha: alpha * 0.34))) }
        shapes.append(.streak(path, radius, Stop(color: color, alpha: alpha)))
        // The middle of the head end burns white, longer the hotter it still is.
        let core = max(cool, 0.35)
        shapes.append(.streak(Array(path.suffix(cool > 0.3 ? 5 : 3)), radius * 0.55, Stop(color: EffectColor.white, alpha: alpha * core)))
        if particle.kind == .comet {
            shapes.append(.disc(head, particle.size * 5, .radial(inner: Stop(color: color, alpha: alpha * 0.6), mid: Stop(color: color, alpha: alpha * 0.14))))
        }
        return shapes
    }
}

extension EffectScript {
    /// Whether shapes are seen against a bright page. A light page under a deep enough backdrop is not one: there steam and
    /// flakes keep their own pale colour in place of the darker one that reads on white.
    package func isBrightPage(lightMode: Bool) -> Bool { lightMode && backdrop < 0.4 }
}
