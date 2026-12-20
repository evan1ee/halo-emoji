import SwiftUI
import HaloFXCore

/// Draws one frame of a script into a `Canvas` (the engine's visual renderer). Stateless: a frame is a pure function of
/// the script and the time since the show started, so the picture can't drift from the sound and haptics, which were
/// scheduled from the same script at the same moment. Layers, back to front: the veil and screen flashes, smoke and glows,
/// added light (sparks, comets, burst flashes), then paper, emoji, balloons, snow and stars.
///
/// Express effects add drawn shapes so effects have their own look rather than emoji on a path: hearts with a glow, soap
/// bubbles that pop, butterflies that flap, rain streaks, shock rings, comic bursts, lightning, sun rays and aurora curtains.
package enum EffectRenderer {
    /// What opt-in materials need from the frame besides the particle: the theme, the script's light cones and the clock.
    private struct FrameEnv {
        package var lightMode: Bool
        package var lights: [EffectScript.LightCone]
        package var time: TimeInterval

        package func dust(_ particle: EffectScript.Particle, at point: CGPoint) -> Double {
            particle.material == .dust ? EffectAdvanced.beamIllumination(lights, at: point, time: time) : 1
        }
    }

    /// Which part of the frame to draw. `below` and `above` split it around a GPU layer that draws the glows and the light
    /// layer (`EffectFramePlan`, only for scripts where `EffectFramePlan.coversSoftLayers` holds).
    package enum Part: Sendable { case all, below, above }

    /// `density` below 1 thins the thinnable particles at render time (the quality governor, ADR-0020) with the Low Power
    /// index hash; at 1 nothing is skipped. `optionalPasses` false drops a bloom that is not the effect's identity, as the
    /// governor drops optional shader passes.
    package static func draw(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext,
                     size: CGSize, lightMode: Bool = false, part: Part = .all, density: Double = 1, optionalPasses: Bool = true) {
        let screen = Path(CGRect(origin: .zero, size: size))
        if part != .above { drawBelow(script, at: time, in: &context, size: size, lightMode: lightMode) }
        if part == .below { return }
        var scene = context
        let shake = shakeOffset(script, at: time)
        if shake.dx != 0 || shake.dy != 0 { scene.translateBy(x: shake.dx, y: shake.dy) }
        let env = FrameEnv(lightMode: lightMode, lights: script.lights, time: time)
        func organic(_ particle: EffectScript.Particle, _ index: Int) -> EffectScript.Particle {
            Self.organic(particle, index: index, at: time, variation: script.variation)
        }
        let lights = activeLights(script, at: time, size: size)
        let place = script.usesScene ? EffectScene(script, at: time, size: size, shake: shake) : nil
        func placed(_ particle: EffectScript.Particle, _ context: GraphicsContext) -> GraphicsContext {
            place?.context(.init(particle), in: context, size: size) ?? context
        }
        if part == .all {
            for (index, particle) in script.back.enumerated() where EffectScript.keeps(particle.kind, index: index, density: density) {
                drawCinematic(organic(particle, index), index: index, at: time, lights: lights, in: placed(particle, scene)) {
                    drawBack($0, at: time, in: $1, width: size.width, env: env)
                }
            }
            var light = scene
            light.blendMode = .plusLighter
            func lightLayer(_ target: GraphicsContext) {
                for (index, particle) in script.light.enumerated() where EffectScript.keeps(particle.kind, index: index, density: density) {
                    drawCinematic(organic(particle, 10_000 + index), index: 10_000 + index, at: time, lights: lights, in: placed(particle, target)) {
                        drawLight($0, index: index, at: time, in: $1, width: size.width, env: env)
                    }
                }
            }
            lightLayer(light)
            if let bloom = script.passes.first(where: { $0.kind == .bloom && $0.isActive(at: time) && ($0.identity || optionalPasses) }) {
                drawBloom(bloom, at: time, in: light, layer: lightLayer)
            }
            EffectLiquids.draw(script, behind: true, at: time, in: scene, size: size, scene: place)
        }
        drawAbove(script, at: time, scene: &scene, size: size, screen: screen, env: env, density: density, lights: lights,
                  place: place, organic: organic)
    }

    /// Bloom: the light layer again, blurred, brightened and added, so bright light spreads into a halo. A display can't
    /// hold how bright a spark is, so its blur alone would fade to nothing: the blurred copy is brightened by a gain that
    /// grows with the radius (radius / 4, at least 1) and clips at white, which also lets large lights blow out softly.
    /// Strength up to 1 sets the halo's opacity; above 1 a second, twice as wide halo carries the rest.
    private static func drawBloom(_ pass: EffectPass, at time: TimeInterval, in light: GraphicsContext,
                                  layer: (GraphicsContext) -> Void) {
        let radius = pass.radius.value(at: time), strength = pass.strength.value(at: time)
        guard radius > 0, strength > 0 else { return }
        for (scale, amount) in [(1.0, min(1, strength)), (2.0, min(1, strength - 1))] where amount > 0 {
            let gain = Float(max(1, radius * scale / 4))
            var halo = light
            halo.opacity = amount
            halo.drawLayer { inner in
                inner.addFilter(.blur(radius: radius * scale))
                var matrix = ColorMatrix()
                matrix.r1 = gain; matrix.g2 = gain; matrix.b3 = gain
                inner.addFilter(.colorMatrix(matrix))
                var additive = inner
                additive.blendMode = .plusLighter
                layer(additive)
            }
        }
    }

    /// The backdrop and screen flashes: under everything, never shaken.
    private static func drawBelow(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext, size: CGSize,
                                  lightMode: Bool) {
        EffectSoftShape.draw(EffectSoftShape.below(script, at: time, size: size, lightMode: lightMode), in: context)
    }

    /// The front layer, vignettes and the message, shaken with the scene.
    private static func drawAbove(_ script: EffectScript, at time: TimeInterval, scene: inout GraphicsContext, size: CGSize,
                                  screen: Path, env: FrameEnv, density: Double, lights: [ActiveLight],
                                  place: EffectScene?, organic: (EffectScript.Particle, Int) -> EffectScript.Particle) {
        drawCharacters(script, at: time, in: scene, size: size, lights: lights, scene: place)
        drawFragments(script, at: time, lights: lights, in: scene, size: size, scene: place)
        let glyphs = script.glyphs.map { scene.resolve(Self.glyphText($0)) }
        for (index, particle) in script.front.enumerated() where EffectScript.keeps(particle.kind, index: index, density: density) {
            drawCinematic(organic(particle, 20_000 + index), index: 20_000 + index, at: time, lights: lights,
                          in: place?.context(.init(particle), in: scene, size: size) ?? scene) {
                drawFront($0, glyphs: glyphs, at: time, in: $1, env: env)
            }
        }
        for vignette in script.vignettes {
            let age = time - vignette.time
            guard age >= 0, age < vignette.life else { continue }
            let progress = age / vignette.life
            let alpha = vignette.strength * pow(sin(progress * .pi), 0.75)
            guard alpha > 0.003 else { continue }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = hypot(size.width, size.height) * 0.56
            scene.fill(
                screen,
                with: .radialGradient(
                    Gradient(colors: [vignette.color.swiftUI.opacity(0), vignette.color.swiftUI.opacity(alpha * 0.32), vignette.color.swiftUI.opacity(alpha)]),
                    center: center, startRadius: radius * 0.42, endRadius: radius
                )
            )
        }
        EffectLiquids.draw(script, behind: false, at: time, in: scene, size: size, scene: place)
        if !script.textParticles.isEmpty {
            var textContext = scene
            if script.textAdditive { textContext.blendMode = .plusLighter }
            for particle in script.textParticles { drawTextParticle(particle, at: time, in: textContext) }
        }
    }

    /// A path-oriented particle's heading at `age` plus its phase; 0 when it doesn't orient or barely moves.
    package static func heading(_ particle: EffectScript.Particle, age: Double) -> Double {
        guard particle.orientToPath else { return 0 }
        let nextPt = particle.position(at: min(particle.life, age + 0.012))
        let prevPt = particle.position(at: max(0, age - 0.012))
        let dx = nextPt.x - prevPt.x, dy = nextPt.y - prevPt.y
        return dx * dx + dy * dy > 0.0001 ? atan2(dy, dx) + particle.phase : 0
    }

    /// The scene's camera shake at `time`: the sum of the script's decaying shakes.
    package static func shakeOffset(_ script: EffectScript, at time: TimeInterval) -> CGVector {
        var dx = 0.0, dy = 0.0
        for shake in script.shakes {
            let age = time - shake.time
            guard age >= 0, age < shake.life else { continue }
            let decay = pow(1 - age / shake.life, 2)
            let amp = shake.amplitude * decay
            let angle = age * shake.frequency * 2 * .pi + shake.phase
            dx += cos(angle) * amp
            dy += sin(angle * 1.37 + 1.1) * amp * 0.75
        }
        return CGVector(dx: dx, dy: dy)
    }

    /// Temporal variation: soft kinds breathe with coherent noise of show time (zero cost when the instance has none).
    package static func organic(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval,
                        variation: EffectVariation) -> EffectScript.Particle {
        guard variation.flicker > 0, EffectScript.breathing.contains(particle.kind) else { return particle }
        var copy = particle
        copy.size *= 1 + variation.temporal(at: time, index: index)
        return copy
    }

    static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Back

    private static func drawBack(_ particle: EffectScript.Particle, at time: TimeInterval, in context: GraphicsContext, width: Double,
                                 env: FrameEnv) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let center = particle.position(at: age)
        switch particle.kind {
        case .ray: return drawRays(particle, age: age, progress: progress, center: center, in: context)
        case .ribbon: return drawRibbon(particle, age: age, progress: progress, width: width, in: context)
        case .beam: return drawBeam(particle, age: age, progress: progress, origin: center, in: context)
        case .arc: return drawArc(particle, age: age, progress: progress, center: center, in: context)
        case .bokeh: return drawBokeh(particle, age: age, progress: progress, center: center, in: context)
        case .orb:
            var local = context
            local.translateBy(x: center.x, y: center.y)
            drawOrb(particle, age: age, progress: progress, in: local)
            return
        case .stroke: return drawStroke(particle, age: age, progress: progress, in: context)
        case .blade: return EffectSoftShape.draw(EffectBlades.soft(particle, age: age, center: center), in: context)
        case .chain: return EffectSoftShape.draw(EffectChains.soft(particle, age: age), in: context)
        case .glow:
            drawGlow(particle, progress: progress, center: center, in: context)
        case .smoke:
            if particle.material == .billow {
                EffectAdvanced.drawBillowSmoke(particle, age: age, progress: progress, center: center, lightMode: env.lightMode, in: context)
            } else {
                drawSmokePuff(particle, age: age, progress: progress, center: center, in: context)
            }
        default:
            break
        }
    }

    private static func drawGlow(_ particle: EffectScript.Particle, progress: Double, center: CGPoint, in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.glow(particle, progress: progress, center: center), in: context)
    }

    private static func drawSmokePuff(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, in context: GraphicsContext) {
        // Soft volumetric multi-lobe smoke/mist puff shared across back and front layers.
        EffectSoftShape.draw(EffectSoftShape.smoke(particle, age: age, progress: progress, center: center, lightMode: false), in: context)
    }

    // MARK: Light

    private static func drawLight(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval,
                                  in context: GraphicsContext, width: Double, env: FrameEnv) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let head = particle.position(at: age)
        switch particle.kind {
        case .stroke:
            drawStroke(particle, age: age, progress: progress, in: context)
            return
        case .ray:
            drawRays(particle, age: age, progress: progress, center: head, in: context)
            return
        case .beam:
            drawBeam(particle, age: age, progress: progress, origin: head, in: context)
            return
        case .arc:
            drawArc(particle, age: age, progress: progress, center: head, in: context)
            return
        case .ribbon:
            drawRibbon(particle, age: age, progress: progress, width: width, in: context)
            return
        case .bokeh:
            drawBokeh(particle, age: age, progress: progress, center: head, in: context)
            return
        case .flame, .shard, .note, .star, .heart, .ring, .orb, .pixel, .hex, .emblem, .blade, .chain:
            drawFront(particle, glyphs: [], at: time, in: context, env: env)
            return
        default:
            break
        }
        if particle.kind == .bolt, particle.points.count > 1 {
            drawBolt(particle, age: age, progress: progress, in: context)
            return
        }
        if particle.kind == .flash {
            EffectSoftShape.draw(EffectSoftShape.flash(particle, progress: progress, center: head), in: context)
            return
        }
        EffectSoftShape.draw(EffectSoftShape.spark(particle, index: index, time: time, age: age, progress: progress, head: head,
                                                   lights: env.lights), in: context)
    }

    // MARK: Front

    /// Emoji draw as themselves; lettering (a recipe's "!?" or "100") draws heavy and warm gold so it reads on both themes.
    package static func glyphText(_ glyph: String) -> Text {
        guard !glyph.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }) else {
            return Text(glyph).font(.system(size: 64))
        }
        return Text(glyph).font(.system(size: 64, weight: .black, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.7, blue: 0.14))
    }

    private static func drawFront(_ particle: EffectScript.Particle, glyphs: [GraphicsContext.ResolvedText], at time: TimeInterval,
                                  in context: GraphicsContext, env: FrameEnv) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let point = particle.position(at: age)
        if particle.kind == .stroke {
            drawStroke(particle, age: age, progress: progress, in: context)
            return
        }
        if particle.kind == .chain {
            EffectSoftShape.draw(EffectChains.soft(particle, age: age), in: context)
            return
        }
        if particle.kind == .blade {
            EffectSoftShape.draw(EffectBlades.soft(particle, age: age, center: point), in: context)
            return
        }
        if particle.kind == .bokeh {
            drawBokeh(particle, age: age, progress: progress, center: point, in: context)
            return
        }
        if particle.kind == .smoke {
            if particle.material == .billow {
                EffectAdvanced.drawBillowSmoke(particle, age: age, progress: progress, center: point, lightMode: env.lightMode, in: context)
            } else {
                drawSmokePuff(particle, age: age, progress: progress, center: point, in: context)
            }
            return
        }
        if particle.kind == .glow {
            drawGlow(particle, progress: progress, center: point, in: context)
            return
        }
        if particle.kind == .star {
            let shapes = EffectSoftShape.star(particle, age: age, progress: progress, center: point,
                                              turn: heading(particle, age: age), light: env.dust(particle, at: point))
            EffectSoftShape.draw(shapes, in: context)
            return
        }
        var local = context
        local.translateBy(x: point.x, y: point.y)
        let turn = heading(particle, age: age)
        if turn != 0 { local.rotate(by: .radians(turn)) }
        switch particle.kind {
        case .glyph: drawGlyph(particle, age: age, progress: progress, glyphs: glyphs, in: local)
        case .balloon: drawBalloon(particle, age: age, in: local)
        case .flake: drawFlake(particle, age: age, progress: progress, lightMode: env.lightMode, in: local)
        case .heart: drawHeart(particle, age: age, progress: progress, in: local)
        case .emblem: drawEmblem(particle, age: age, progress: progress, in: local)
        case .bubble: drawBubble(particle, progress: progress, in: local)
        case .butterfly: drawButterfly(particle, age: age, progress: progress, in: local)
        case .shard: drawShard(particle, age: age, progress: progress, in: local)
        case .flame:
            if particle.material == .combustion {
                EffectAdvanced.drawCombustionFlame(particle, age: age, progress: progress, in: local)
            } else {
                drawFlame(particle, age: age, progress: progress, in: local)
            }
        case .note: drawNote(particle, age: age, progress: progress, in: local)
        case .orb: drawOrb(particle, age: age, progress: progress, in: local)
        case .pixel: drawPixel(particle, age: age, progress: progress, in: local)
        case .hex: drawHex(particle, age: age, progress: progress, in: local)
        case .ring: drawRing(particle, progress: progress, in: local)
        case .drop: drawDrop(particle, age: age, progress: progress, head: point, in: local)
        case .burst: drawBurst(particle, age: age, progress: progress, in: local)
        default: drawPaper(particle, age: age, progress: progress, in: local)
        }
    }

    /// A glowing calligraphic trim-path (`points` drawn progressively from 0 to 1, optionally trailing as a luminous segment).
    private static func drawStroke(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.stroke(particle, age: age, progress: progress), in: context)
    }

    /// Genuine soft photographic out-of-focus lens bokeh (center-weighted radial defocus, zero soap-bubble rim).
    private static func drawBokeh(_ particle: EffectScript.Particle, age: Double, progress: Double,
                                  center: CGPoint, in context: GraphicsContext) {
        EffectSoftShape.draw(EffectSoftShape.bokeh(particle, age: age, progress: progress, center: center), in: context)
    }
}
