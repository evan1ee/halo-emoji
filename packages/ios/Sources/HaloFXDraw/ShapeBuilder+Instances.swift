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


extension ShapeBuilder {
    // MARK: - Instance Builders

    package static func convertSoftShapes(
        _ shapes: [EffectSoftShape],
        offset: EffectVector,
        scale: Double,
        hdrGain: Float,
        lit: Bool = false,
        points: inout [SIMD2<Float>]
    ) -> [ShapeInstance] {
        func pt(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        var out: [ShapeInstance] = []
        out.reserveCapacity(shapes.count)
        var passthrough: [EffectSoftShape] = []
        passthrough.reserveCapacity(shapes.count)
        for shape in shapes {
            // Gradient polygons (light cones, ray fans, aurora curtains): kind 9. The ramp's axis follows the outline in the
            // point buffer: `from`, `to`, then (1 for radial, 0 for linear, 0).
            if shape.closed, let ramp = shape.ramp, shape.points.count > 2, case let .solid(stop) = shape.fill {
                let mapped = shape.points.map(pt)
                let lo = mapped.reduce(mapped[0]) { pointwiseMin($0, $1) }, hi = mapped.reduce(mapped[0]) { pointwiseMax($0, $1) }
                var c = EffectShapeInstance.components(stop)
                let opacity = c.w
                c.w = Float(ramp.alpha0) * opacity
                let first = Float(points.count)
                points += mapped
                points += [pt(ramp.from), pt(ramp.to), SIMD2(ramp.radial ? 1 : 0, 0)]
                out.append(ShapeInstance(from: lo, to: hi, radius: 0, kind: 9, pad: SIMD2(first, Float(mapped.count)), inner: c,
                                         mid: SIMD4(Float(ramp.at1), Float(ramp.alpha1) * opacity, Float(ramp.at2), Float(ramp.alpha2) * opacity),
                                         extra: SIMD4(hdrGain, 1, 0, 0)))
                continue
            }
            // Chunk long open polylines (lightning, fuses, trails) into 3-segment quads so the GPU never shades a giant screen-spanning AABB.
            if !shape.closed, shape.points.count > 4, case let .solid(stop) = shape.fill {
                out += polyline(shape.points.map(pt), radius: Float(shape.radius * scale), color: EffectShapeInstance.components(stop),
                                     hdrGain: hdrGain, lit: lit, points: &points)
            } else if !shape.points.isEmpty, case let .fade(stop) = shape.fill {
                out += polyline(shape.points.map(pt), radius: Float(shape.radius * scale), color: EffectShapeInstance.components(stop),
                                hdrGain: hdrGain, lit: false, soft: true, points: &points)
            } else {
                passthrough.append(shape)
            }
        }
        if !passthrough.isEmpty {
            let base = EffectShapeInstance.instances(passthrough, offset: offset, scale: scale, points: &points)
            for item in base {
                out.append(ShapeInstance(from: item.from, to: item.to, radius: item.radius, kind: item.radial,
                                         pad: item.pad, inner: item.inner, mid: item.mid, extra: SIMD4(hdrGain, 1, lit ? 1 : 0, 0)))
            }
        }
        return out
    }

    /// An open polyline as quads of at most three segments (eight when `soft`: a wide glow reaches past near joints). Each quad knows its neighbours' nearest segments and leaves them the
    /// pixels that are closer to them, so a translucent line has one even opacity instead of a bead at every joint. A line that
    /// ends where it starts (a ring) is joined there too. A `soft` one fades from the line to `radius` (kind 2's profile).
    private static func polyline(_ path: [SIMD2<Float>], radius: Float, color: SIMD4<Float>, hdrGain: Float, lit: Bool, soft: Bool = false,
                                 points: inout [SIMD2<Float>]) -> [ShapeInstance] {
        guard let start = path.first, let finish = path.last, path.count >= 2 else { return [] }
        let gap = start - finish
        let closes = path.count > 3 && (gap * gap).sum() < 0.01
        if closes { points.append(path[path.count - 2]) }
        let base = points.count
        points += path
        if closes { points.append(path[1]) }
        var out: [ShapeInstance] = []
        var i = 0
        while i + 1 < path.count {
            let end = min(i + (soft ? 9 : 4), path.count)
            let slice = path[i..<end]
            let lo = slice.reduce(slice[i]) { pointwiseMin($0, $1) }, hi = slice.reduce(slice[i]) { pointwiseMax($0, $1) }
            let links: Float = (i > 0 || closes ? 1 : 0) + (end < path.count || closes ? 2 : 0)
            out.append(ShapeInstance(from: lo, to: hi, radius: radius, kind: soft ? 2 : 0, pad: SIMD2(Float(base + i), Float(slice.count)),
                                     inner: color, mid: soft ? SIMD4(0.5, color.w * 0.5, 0.5, color.w * 0.5) : color, extra: SIMD4(hdrGain, 1, lit ? 1 : 0, links)))
            i = end - 1
        }
        return out
    }

    package static func rgba(_ c: EffectColor, alpha: Double = 1.0) -> SIMD4<Float> {
        SIMD4(Float(c.red), Float(c.green), Float(c.blue), Float(c.opacity * alpha))
    }

    package static func buildLayerInstances(
        _ particles: [EffectScript.Particle],
        baseIndex: Int,
        isLight: Bool,
        script: EffectScript,
        at time: TimeInterval,
        offset: EffectVector,
        scale: Double,
        stageWidth: Double,
        lightMode: Bool,
        density: Double,
        points: inout [SIMD2<Float>],
        glyphs: inout [GlyphSprite],
        scene: Bool,
        tags: inout [SceneTag],
        size: CGSize = CGSize(width: EffectLimits.designWidth, height: 844),
        shutter: Bool = false
    ) -> [ShapeInstance] {
        var out: [ShapeInstance] = []
        out.reserveCapacity(particles.count)
        func pt(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x + offset.dx) * scale), Float((p.y + offset.dy) * scale)) }
        let hdrBoost: Float = isLight ? 1.85 : 1.0

        for (place, raw) in particles.enumerated() where EffectScript.keeps(raw.kind, index: raw.copyOf ?? place, density: density) {
            let index = raw.copyOf ?? place
            var p = ShapeBuilder.organic(raw, index: baseIndex + index, at: time, variation: script.variation)
            let age = time - p.delay
            guard age >= 0, age <= p.life else { continue }
            defer { if scene, out.count > tags.count { tags += Array(repeating: .init(raw), count: out.count - tags.count) } }
            let progress = age / p.life
            let center = p.position(at: age)

            // Life curves: size and colour on the particle, opacity on the colour (SDF kinds) or the shapes below.
            let (grown, opacityMult) = ShapeBuilder.matured(p, at: progress)
            p = grown
            if opacityMult != 1 { p.color.opacity *= opacityMult }

            // Velocity-aligned stretch for fast sparks, embers, rain, and debris.
            if let capsule = ShapeBuilder.stretched(p, age: age, progress: progress, head: center) {
                out += convertSoftShapes([capsule], offset: offset, scale: scale, hdrGain: isLight ? 2.2 : 1.15, points: &points)
                continue
            }

            // Phase 3 stateless GPU elemental shaders (pure function of uv, t, seed).
            if let mat = p.material {
                let shaderKind: Float? = switch mat {
                case .volumetricFire: 10
                case .plasmaRing: 11
                case .causticWater: 12
                case .iceCrystal: 13
                case .lightShaft: 14
                default: nil
                }
                if let sk = shaderKind {
                    let alpha = sin(min(1, progress) * .pi)
                    let r = Float(max(4.0, p.size) * scale)
                    let rot = Float(p.spin * age + p.phase + (p.orientToPath ? ShapeBuilder.heading(p, age: age) : 0))
                    let pos = pt(center)
                    let seedF = Float((baseIndex + index) & 0xFFFF) * 0.73 + Float(p.phase)
                    let gain: Float = (sk == 10 || sk == 11 || sk == 14) ? 2.2 : 1.35
                    out.append(ShapeInstance(from: pos, to: pos, radius: r, kind: sk,
                                             pad: SIMD2(rot, Float(time)),
                                             inner: rgba(p.color, alpha: alpha),
                                             mid: SIMD4(Float(progress), seedF, Float(p.trail), 0),
                                             extra: SIMD4(gain, 1, 0, 0)))
                    continue
                }
            }

            switch p.kind {
            case .glow:
                out += convertSoftShapes(EffectSoftShape.glow(p, progress: progress, center: center), offset: offset, scale: scale, hdrGain: isLight ? 1.5 : 1.0, points: &points)
            case .smoke:
                out += convertSoftShapes(EffectSoftShape.smoke(p, age: age, progress: progress, center: center, lightMode: lightMode), offset: offset, scale: scale, hdrGain: 1.0, points: &points)
            case .bokeh:
                out += convertSoftShapes(EffectSoftShape.bokeh(p, age: age, progress: progress, center: center), offset: offset, scale: scale, hdrGain: isLight ? 1.4 : 1.0, points: &points)
            case .stroke:
                out += convertSoftShapes(EffectSoftShape.stroke(p, age: age, progress: progress), offset: offset, scale: scale, hdrGain: hdrBoost, points: &points)
            case .spark, .comet:
                out += convertSoftShapes(EffectSoftShape.spark(p, index: index, time: time, age: age, progress: progress, head: center, lights: script.lights), offset: offset, scale: scale, hdrGain: hdrBoost, points: &points)
            case .flash:
                out += convertSoftShapes(EffectSoftShape.flash(p, progress: progress, center: center), offset: offset, scale: scale, hdrGain: 2.6, points: &points)
            case .star:
                let alpha = sin(progress * .pi) * (p.twinkle ? (0.65 + 0.35 * sin(time * 16 + p.phase)) : 1.0)
                let r = Float(p.size * (0.7 + 0.5 * sin(progress * .pi)) * scale)
                let c = rgba(p.color, alpha: alpha)
                let pos = pt(center)
                // The tile reaches past the rays' length, where they have faded: at their length they are still bright, and stopped in a square.
                out.append(ShapeInstance(from: pos, to: pos, radius: r * 1.45, kind: 7,
                                         pad: SIMD2(Float(p.spin * age + p.phase), r),
                                         inner: c, mid: SIMD4(1, 1, 1, Float(alpha)),
                                         extra: SIMD4(isLight ? 2.0 : 1.15, 1, 0, 0)))
            case .ring where p.flip > 0:
                // A foreshortened ring (an ellipse) is an outline the figure pen strokes.
                let shapes = EffectSoftShape.figure(p, age: age, progress: progress, center: center, turn: ShapeBuilder.heading(p, age: age))
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 2.0 : 1.2, points: &points)
            case .ring:
                let ease = 1 - pow(1 - progress, 2.5)
                let r = Float(max(2.0, p.size * (0.15 + 0.85 * ease) * scale))
                let alpha = (1 - progress) * min(1, progress * 8)
                let thickness = Float(max(1.5, p.size * 0.036 * (1 - progress * 0.6) * scale))
                let pos = pt(center)
                // The tile reaches to where the shader's glow has faded out (about six strokes), not to the stroke's edge, which
                // cut the glow off in a square.
                let halo = thickness * 0.5 + 4.8 * max(thickness * 1.2, 1)
                out.append(ShapeInstance(from: pos, to: pos, radius: r + halo, kind: 6,
                                         pad: SIMD2(r, thickness),
                                         inner: rgba(p.color, alpha: alpha), mid: SIMD4(1, 1, 1, Float(alpha)),
                                         extra: SIMD4(isLight ? 2.1 : 1.3, 1, 0, 0)))
            case .bolt:
                out += convertSoftShapes(EffectSoftShape.bolt(p, age: age, progress: progress, time: time), offset: offset, scale: scale,
                                         hdrGain: 2.6, points: &points)
            case .flame where p.material == .combustion:
                for sprite in EffectAdvanced.combustionSprites(p, age: age, progress: progress) {
                    let middle = CGPoint(x: center.x + sprite.rect.midX + sprite.lean * sprite.rect.midY, y: center.y + sprite.rect.midY)
                    let w = Float(sprite.rect.width * scale), h = Float(sprite.rect.height * scale)
                    let pos = pt(middle)
                    let slice = Float(sprite.frame + (sprite.isCore ? 0 : SpriteSheets.flameFrames))
                    out.append(ShapeInstance(from: pos, to: pos, radius: (max(w, h) + abs(Float(sprite.lean)) * h) / 2, kind: 8,
                                             pad: SIMD2(0, slice),
                                             inner: rgba(sprite.isCore ? .white : p.color, alpha: sprite.opacity), mid: SIMD4(w, h, Float(sprite.lean), 1),
                                             extra: SIMD4(isLight ? 1.9 : 1.3, 1, 0, 0)))
                }
            case .flame:
                let alpha = sin(min(1, progress) * .pi)
                let r = Float(p.size * (0.65 + 0.65 * sin(progress * .pi)) * scale)
                let rot = Float(ShapeBuilder.heading(p, age: age) + p.spin * age)
                let frame = Float(Int(floor(age * 16 + p.phase)) & 7)
                let pos = pt(center)
                out.append(ShapeInstance(from: pos, to: pos, radius: r, kind: 8,
                                         pad: SIMD2(rot, frame),
                                         inner: rgba(p.color, alpha: alpha), mid: SIMD4(Float(progress), 0, 0, 0),
                                         extra: SIMD4(1.9, 1, 0, 0)))
            case .confetti, .shard, .drop, .heart, .flake, .burst, .pixel, .hex, .bubble, .butterfly, .balloon, .note, .orb:
                let shapes = EffectSoftShape.figure(p, age: age, progress: progress, center: center, turn: ShapeBuilder.heading(p, age: age),
                                                    lightMode: lightMode)
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 1.5 : 1.0, lit: true, points: &points)
            case .ray, .ribbon, .beam, .arc:
                let shapes = EffectSoftShape.light(p, age: age, progress: progress, center: center, width: stageWidth)
                out += convertSoftShapes(shapes, offset: offset, scale: scale, hdrGain: isLight ? 1.6 : 1.0, points: &points)
            case .glyph:
                guard var sprite = GlyphSprite(p, glyphs: script.glyphs, age: age, progress: progress, center: center, offset: offset,
                                               scale: scale) else { continue }
                if shutter {
                    var u = sprite.uniforms(viewport: SIMD2(1, 1))
                    let view0 = CharacterShutter.view(script, raw.planeDepth, at: time, size: size, scale: scale)
                    CharacterShutter.smear(&u, view: view0, at: 0, scale: scale) { by in
                        let t2 = time + by
                        let p2Base = ShapeBuilder.organic(raw, index: baseIndex + index, at: t2, variation: script.variation)
                        let age2 = t2 - p2Base.delay
                        guard age2 >= 0, age2 <= p2Base.life else { return nil }
                        let progress2 = age2 / p2Base.life
                        let center2 = p2Base.position(at: age2)
                        let (grown2, opacityMult2) = ShapeBuilder.matured(p2Base, at: progress2)
                        var p2 = grown2
                        if opacityMult2 != 1 { p2.color.opacity *= opacityMult2 }
                        guard let s2 = GlyphSprite(p2, glyphs: script.glyphs, age: age2, progress: progress2, center: center2,
                                                   offset: offset, scale: scale) else { return nil }
                        return (s2.uniforms(viewport: SIMD2(1, 1)), CharacterShutter.view(script, raw.planeDepth, at: t2, size: size, scale: scale))
                    }
                    sprite.smear0 = u.smear0
                    sprite.smear1 = u.smear1
                }
                sprite.tag = .init(raw)
                glyphs.append(sprite)
            case .blade:
                if let blade = EffectBlades.instance(p, age: age, center: center, offset: offset, scale: scale, isLight: isLight) { out.append(blade) }
            case .chain:
                EffectChains.instances(p, age: age, offset: offset, scale: scale, isLight: isLight, into: &out)
            case .emblem:
                // Clip-art emblems stay Canvas-only (the visual gates refuse them in Halo Emoji recipes).
                continue
            }
        }
        return out
    }

    package static func buildVignettes(_ script: EffectScript, at time: TimeInterval, size: CGSize, scale: Double) -> [ShapeInstance] {
        var out: [ShapeInstance] = []
        let center = SIMD2<Float>(Float(size.width * 0.5 * scale), Float(size.height * 0.5 * scale))
        let radius = Float(hypot(size.width, size.height) * 0.56 * scale)
        for v in script.vignettes {
            let age = time - v.time
            guard age >= 0, age < v.life else { continue }
            let progress = age / v.life
            let alpha = Float(v.strength * pow(sin(progress * .pi), 0.75))
            guard alpha > 0.003 else { continue }
            let c = SIMD4<Float>(Float(v.color.red), Float(v.color.green), Float(v.color.blue), alpha)
            // Inverse radial vignette encoded as kind 2 profile (0 at center, alpha at edge)
            out.append(ShapeInstance(from: center, to: center, radius: radius, kind: 2,
                                     pad: .zero,
                                     inner: SIMD4(c.x, c.y, c.z, 0),
                                     mid: SIMD4(0.42, alpha * 0.32, 1.0, alpha),
                                     extra: SIMD4(1, 1, 0, 0)))
        }
        return out
    }
}
