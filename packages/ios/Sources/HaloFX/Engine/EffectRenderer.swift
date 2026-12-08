import SwiftUI

/// Draws one frame of a script into a `Canvas` (the engine's visual renderer). Stateless: a frame is a pure function of
/// the script and the time since the show started, so the picture can't drift from the sound and haptics, which were
/// scheduled from the same script at the same moment. Layers, back to front: the veil and screen flashes, smoke and glows,
/// added light (sparks, comets, burst flashes), then paper, emoji, balloons, snow and stars.
///
/// Express effects add drawn shapes so effects have their own look rather than emoji on a path: hearts with a glow, soap
/// bubbles that pop, butterflies that flap, rain streaks, shock rings, comic bursts, lightning, sun rays and aurora curtains.
enum EffectRenderer {
    /// What opt-in materials need from the frame besides the particle: the theme, the script's light cones and the clock.
    private struct FrameEnv {
        var lightMode: Bool
        var lights: [EffectScript.LightCone]
        var time: TimeInterval

        func dust(_ particle: EffectScript.Particle, at point: CGPoint) -> Double {
            particle.material == .dust ? EffectAdvanced.beamIllumination(lights, at: point, time: time) : 1
        }
    }

    static func draw(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext,
                     size: CGSize, lightMode: Bool = false) {
        let screen = Path(CGRect(origin: .zero, size: size))
        if script.backdrop > 0, script.duration > 0 {
            let bAge = time - script.backdropDelay
            if bAge > 0 {
                let fadeIn = min(1, bAge / max(0.05, script.backdropFadeIn))
                let holdEnd = script.backdropHoldEnd ?? script.duration
                let fadeOut = min(1, max(0, holdEnd - time) / 0.6)
                let strength = script.backdrop * min(fadeIn, fadeOut)
                if strength > 0.002 {
                    if lightMode {
                        // Soft radial night window in Light Mode preserves glow contrast without darkening outer chat chrome.
                        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.42)
                        let radius = hypot(size.width, size.height) * 0.62
                        context.fill(screen, with: .radialGradient(
                            Gradient(stops: [
                                .init(color: script.backdropColor.opacity(strength * 0.92), location: 0.0),
                                .init(color: script.backdropColor.opacity(strength * 0.64), location: 0.55),
                                .init(color: script.backdropColor.opacity(strength * 0.22), location: 0.88),
                                .init(color: script.backdropColor.opacity(strength * 0.08), location: 1.0),
                            ]),
                            center: center, startRadius: radius * 0.08, endRadius: radius
                        ))
                    } else {
                        context.fill(screen, with: .color(script.backdropColor.opacity(strength)))
                    }
                }
            }
        }
        for flash in script.flashes {
            let age = time - flash.time
            guard age >= 0, age < flash.life else { continue }
            let strength = flash.strength * (1 - age / flash.life)
            context.fill(screen, with: .color(flash.color.opacity(strength)))
        }
        var scene = context
        if !script.shakes.isEmpty {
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
            if dx != 0 || dy != 0 { scene.translateBy(x: dx, y: dy) }
        }
        let env = FrameEnv(lightMode: lightMode, lights: script.lights, time: time)
        // Temporal variation: soft kinds breathe with coherent noise of show time (zero cost when the instance has none).
        let variation = script.variation
        let breathes = variation.flicker > 0
        func organic(_ particle: EffectScript.Particle, _ index: Int) -> EffectScript.Particle {
            guard breathes, EffectScript.breathing.contains(particle.kind) else { return particle }
            var copy = particle
            copy.size *= 1 + variation.temporal(at: time, index: index)
            return copy
        }
        for (index, particle) in script.back.enumerated() {
            drawBack(organic(particle, index), at: time, in: scene, width: size.width, env: env)
        }
        var light = scene
        light.blendMode = .plusLighter
        for (index, particle) in script.light.enumerated() {
            drawLight(organic(particle, 10_000 + index), index: index, at: time, in: light, width: size.width, env: env)
        }
        let glyphs = script.glyphs.map { scene.resolve(Self.glyphText($0)) }
        for (index, particle) in script.front.enumerated() {
            drawFront(organic(particle, 20_000 + index), glyphs: glyphs, at: time, in: scene, env: env)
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
                    Gradient(colors: [vignette.color.opacity(0), vignette.color.opacity(alpha * 0.32), vignette.color.opacity(alpha)]),
                    center: center, startRadius: radius * 0.42, endRadius: radius
                )
            )
        }
        if !script.textParticles.isEmpty {
            var textContext = scene
            if script.textAdditive { textContext.blendMode = .plusLighter }
            for particle in script.textParticles { drawTextParticle(particle, at: time, in: textContext) }
        }
    }

    private static func circle(_ center: CGPoint, _ radius: Double) -> Path {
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
        let radius = particle.size * (0.8 + 0.2 * progress)
        let alpha = 0.55 * pow(sin(progress * .pi), 0.8)
        guard radius > 0.01, alpha > 0.001 else { return }
        context.fill(circle(center, radius),
                     with: .radialGradient(Gradient(colors: [particle.color.opacity(alpha), particle.color.opacity(alpha * 0.35), particle.color.opacity(0)]),
                                           center: center, startRadius: 0, endRadius: radius))
    }

    private static func drawSmokePuff(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, in context: GraphicsContext) {
        // Soft volumetric multi-lobe smoke/mist puff shared across back and front layers.
        let radius = particle.size * (0.42 + 1.18 * progress)
        let alpha = 0.28 * (1 - progress) * min(1, age / 0.1)
        guard radius > 0.01, alpha > 0.001 else { return }
        let drift = radius * 0.24
        let a = particle.phase + age * 0.6
        let lobes = [
            center,
            CGPoint(x: center.x + cos(a) * drift, y: center.y + sin(a) * drift * 0.7),
            CGPoint(x: center.x - cos(a + 1.1) * drift * 0.85, y: center.y - sin(a + 1.1) * drift * 0.6),
        ]
        for (idx, lobe) in lobes.enumerated() {
            let r = radius * (idx == 0 ? 1.0 : 0.76)
            let la = alpha * (idx == 0 ? 0.75 : 0.45)
            EffectAdvanced.softDisc(lobe, radius: r, color: particle.color, alpha: la, mid: nil, in: context)
        }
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
        case .flame, .shard, .note, .star, .heart, .ring, .orb, .pixel, .hex:
            drawFront(particle, glyphs: [], at: time, in: context, env: env)
            return
        default:
            break
        }
        if particle.kind == .bolt, particle.points.count > 1 {
            // Bright at once, then flickering out.
            let flicker = progress < 0.2 ? 1 : (sin(age * 70 + particle.phase) > -0.2 ? 1 - progress : 0.15 * (1 - progress))
            var bolt = Path()
            bolt.addLines(particle.points)
            context.stroke(bolt, with: .color(particle.color.opacity(0.35 * flicker)),
                           style: StrokeStyle(lineWidth: particle.size * 5, lineCap: .round, lineJoin: .round))
            context.stroke(bolt, with: .color(particle.color.opacity(0.8 * flicker)),
                           style: StrokeStyle(lineWidth: particle.size * 1.8, lineCap: .round, lineJoin: .round))
            context.stroke(bolt, with: .color(.white.opacity(flicker)),
                           style: StrokeStyle(lineWidth: particle.size * 0.7, lineCap: .round, lineJoin: .round))
            return
        }
        if particle.kind == .flash {
            let radius = particle.size * (0.35 + 0.9 * progress)
            let alpha = 1 - progress
            context.fill(circle(head, radius),
                         with: .radialGradient(Gradient(colors: [.white.opacity(alpha), particle.color.opacity(alpha * 0.6), particle.color.opacity(0)]),
                                               center: head, startRadius: 0, endRadius: radius))
            return
        }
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
            let lit = env.dust(particle, at: head)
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
        if particle.trail > 0 {
            let tail = particle.position(at: max(0, age - particle.trail))
            let middle = particle.position(at: max(0, age - particle.trail * 0.4))
            var far = Path(); far.move(to: tail); far.addLine(to: middle)
            var near = Path(); near.move(to: middle); near.addLine(to: head)
            context.stroke(far, with: .color(color.opacity(alpha * 0.28)),
                           style: StrokeStyle(lineWidth: particle.size * sizeScale * 1.1, lineCap: .round))
            context.stroke(near, with: .color(color.opacity(alpha * 0.65)),
                           style: StrokeStyle(lineWidth: particle.size * sizeScale * 1.5, lineCap: .round))
        }
        let headRadius = particle.size * sizeScale * (1 + 0.7 * cool)
        context.fill(circle(head, headRadius), with: .color(color.opacity(alpha)))
        if cool > 0.02 {
            context.fill(circle(head, headRadius * (0.65 + 0.35 * cool)), with: .color(.white.opacity(alpha * cool)))
        }
        if particle.kind == .comet {
            context.fill(circle(head, particle.size * 3.4), with: .color(color.opacity(alpha * 0.22)))
        }
    }

    // MARK: Front

    /// Emoji draw as themselves; lettering (a recipe's "!?" or "100") draws heavy and warm gold so it reads on both themes.
    static func glyphText(_ glyph: String) -> Text {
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
        var local = context
        local.translateBy(x: point.x, y: point.y)
        if particle.orientToPath {
            let nextPt = particle.position(at: min(particle.life, age + 0.012))
            let prevPt = particle.position(at: max(0, age - 0.012))
            let dx = nextPt.x - prevPt.x, dy = nextPt.y - prevPt.y
            if dx * dx + dy * dy > 0.0001 {
                local.rotate(by: .radians(atan2(dy, dx) + particle.phase))
            }
        }
        let side = particle.size
        switch particle.kind {
        case .glyph:
            guard !glyphs.isEmpty else { return }
            let late: Double = min(1, age / 0.25) - 1
            let eased: Double = 1 + 2.2 * late * late * late + 1.2 * late * late  // ease out with a little overshoot
            var scale: Double = particle.size / 64 * eased
            for beat in particle.beats {
                let since = age - beat
                if since >= 0, since < 0.2 { scale *= 1 + 0.2 * sin(since / 0.2 * .pi) }
            }
            local.opacity = progress < 0.7 ? 1 : (1 - progress) / 0.3
            if !particle.orientToPath, particle.spin != 0 { local.rotate(by: .radians(particle.spin * age + particle.phase)) }
            local.scaleBy(x: particle.flip < 0 ? -scale : scale, y: scale)
            local.draw(glyphs[min(Int(particle.trail), glyphs.count - 1)], at: .zero)
        case .balloon:
            local.rotate(by: .radians(0.12 * sin(particle.swayRate * age + particle.phase)))
            local.opacity = min(1, age / 0.15)
            let height = side * 1.2
            var string = Path()
            string.move(to: CGPoint(x: 0, y: height / 2))
            string.addCurve(to: CGPoint(x: 0, y: height / 2 + side * 1.1), control1: CGPoint(x: side * 0.18, y: height / 2 + side * 0.35),
                            control2: CGPoint(x: -side * 0.18, y: height / 2 + side * 0.75))
            local.stroke(string, with: .color(Color(white: 0.55).opacity(0.65)), lineWidth: 1)
            var knot = Path()
            knot.move(to: CGPoint(x: 0, y: height / 2 - 1))
            knot.addLine(to: CGPoint(x: -side * 0.07, y: height / 2 + side * 0.08))
            knot.addLine(to: CGPoint(x: side * 0.07, y: height / 2 + side * 0.08))
            knot.closeSubpath()
            local.fill(knot, with: .color(particle.color))
            let body = Path(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height))
            local.fill(body, with: .color(particle.color))
            // Soft 3D radial shading and gentle lower bounce light so balloons feel plump, not flat cutouts.
            local.fill(body, with: .radialGradient(
                Gradient(stops: [
                    .init(color: .white.opacity(0.42), location: 0.0),
                    .init(color: .white.opacity(0.10), location: 0.35),
                    .init(color: .clear, location: 0.65),
                    .init(color: .black.opacity(0.24), location: 1.0),
                ]),
                center: CGPoint(x: -side * 0.18, y: -height * 0.22),
                startRadius: 0,
                endRadius: height * 0.68
            ))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.31, y: -height * 0.36, width: side * 0.20, height: height * 0.28)),
                       with: .color(.white.opacity(0.48)))
            local.fill(Path(ellipseIn: CGRect(x: side * 0.12, y: height * 0.18, width: side * 0.18, height: height * 0.12)),
                       with: .color(.white.opacity(0.16)))
        case .flake:
            local.opacity = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
            if particle.material == .defocus {
                EffectAdvanced.drawDefocusFlake(particle, lightMode: env.lightMode, in: local)
            } else if particle.twinkle {
                // Crystalline snowflakes with 3 distinct natural silhouettes and soft contrast halo for light backgrounds.
                local.rotate(by: .radians(particle.spin * age + particle.phase))
                if particle.flip != 0 {
                    // 3D tumble: the plate turns about an in-plane axis, so it foreshortens instead of only spinning flat.
                    local.scaleBy(x: 1, y: max(0.28, abs(cos(particle.flip * age * 2 * .pi + particle.phase))))
                }
                let haloR = side * 1.25
                local.fill(circle(.zero, haloR), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.36, green: 0.52, blue: 0.74).opacity(0.38), Color(red: 0.36, green: 0.52, blue: 0.74).opacity(0)]),
                    center: .zero, startRadius: 0, endRadius: haloR
                ))
                var crystal = Path()
                let variant = Int(particle.trail) % 3
                if variant == 1 {
                    // Hexagonal stellar plate: delicate inner hexagon + 6 slender tipped rays.
                    for arm in 0..<6 {
                        let a0 = Double(arm) * .pi / 3
                        let a1 = Double(arm + 1) * .pi / 3
                        let hexR = side * 0.42
                        crystal.move(to: CGPoint(x: cos(a0) * hexR, y: sin(a0) * hexR))
                        crystal.addLine(to: CGPoint(x: cos(a1) * hexR, y: sin(a1) * hexR))
                        crystal.move(to: .zero)
                        crystal.addLine(to: CGPoint(x: cos(a0) * side, y: sin(a0) * side))
                        let tipBase = CGPoint(x: cos(a0) * side * 0.74, y: sin(a0) * side * 0.74)
                        let tipLen = side * 0.22
                        for branchSide in [-1.0, 1.0] {
                            let bAngle = a0 + branchSide * 0.58
                            crystal.move(to: tipBase)
                            crystal.addLine(to: CGPoint(x: tipBase.x + cos(bAngle) * tipLen, y: tipBase.y + sin(bAngle) * tipLen))
                        }
                    }
                } else if variant == 2 {
                    // Fern-like 6-arm crystal with dual branch tiers.
                    for arm in 0..<6 {
                        let angle = Double(arm) * .pi / 3
                        crystal.move(to: .zero)
                        crystal.addLine(to: CGPoint(x: cos(angle) * side, y: sin(angle) * side))
                        for (frac, bScale) in [(0.44, 0.28), (0.74, 0.21)] {
                            let base = CGPoint(x: cos(angle) * side * frac, y: sin(angle) * side * frac)
                            let bLen = side * bScale
                            for branchSide in [-1.0, 1.0] {
                                let bAngle = angle + branchSide * 0.62
                                crystal.move(to: base)
                                crystal.addLine(to: CGPoint(x: base.x + cos(bAngle) * bLen, y: base.y + sin(bAngle) * bLen))
                            }
                        }
                    }
                } else {
                    // Classic 6-arm dendrite with angled chevron branches.
                    for arm in 0..<6 {
                        let angle = Double(arm) * .pi / 3
                        let tip = CGPoint(x: cos(angle) * side, y: sin(angle) * side)
                        crystal.move(to: .zero)
                        crystal.addLine(to: tip)
                        let mid = CGPoint(x: cos(angle) * side * 0.58, y: sin(angle) * side * 0.58)
                        let branchLen = side * 0.34
                        for branchSide in [-1.0, 1.0] {
                            let bAngle = angle + branchSide * 0.62
                            crystal.move(to: mid)
                            crystal.addLine(to: CGPoint(x: mid.x + cos(bAngle) * branchLen, y: mid.y + sin(bAngle) * branchLen))
                        }
                    }
                }
                local.stroke(crystal, with: .color(particle.color.opacity(0.96)),
                             style: StrokeStyle(lineWidth: max(0.85, side * 0.12), lineCap: .round))
                local.fill(circle(.zero, side * 0.16), with: .color(.white.opacity(0.92)))
            } else {
                // Soft feathered atmospheric snow tuft — zero crisp rim so snow never reads as soap bubbles.
                let shadowR = side * 1.45
                local.fill(circle(.zero, shadowR), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.38, green: 0.54, blue: 0.76).opacity(0.34), Color(red: 0.38, green: 0.54, blue: 0.76).opacity(0)]),
                    center: .zero, startRadius: 0, endRadius: shadowR
                ))
                let puffR = side * 1.12
                local.fill(circle(.zero, puffR), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: particle.color.opacity(0.95), location: 0.0),
                        .init(color: particle.color.opacity(0.58), location: 0.55),
                        .init(color: particle.color.opacity(0), location: 1.0),
                    ]),
                    center: .zero, startRadius: 0, endRadius: puffR
                ))
                if side > 3.5 {
                    let a = particle.phase
                    for sign in [-1.0, 1.0] {
                        let lobeCenter = CGPoint(x: cos(a) * side * 0.26 * sign, y: sin(a) * side * 0.22 * sign)
                        let lobeR = side * 0.74
                        local.fill(circle(lobeCenter, lobeR), with: .radialGradient(
                            Gradient(colors: [particle.color.opacity(0.55), particle.color.opacity(0)]),
                            center: lobeCenter, startRadius: 0, endRadius: lobeR
                        ))
                    }
                }
            }
        case .star:
            let swell = sin(progress * .pi)
            local.opacity = swell * env.dust(particle, at: point)
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: 0.4 + 0.6 * swell, y: 0.4 + 0.6 * swell)
            local.fill(circle(.zero, side * 1.15),
                       with: .radialGradient(Gradient(colors: [particle.color.opacity(0.35), particle.color.opacity(0)]),
                                             center: .zero, startRadius: 0, endRadius: side * 1.15))
            var star = Path()
            for corner in 0..<8 {
                let angle = Double(corner) * .pi / 4 - .pi / 2
                let reach = corner % 2 == 0 ? side : side * 0.24
                let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                if corner == 0 { star.move(to: vertex) } else { star.addLine(to: vertex) }
            }
            star.closeSubpath()
            local.fill(star, with: .color(particle.color))
            local.fill(circle(.zero, side * 0.2), with: .color(.white.opacity(0.95)))
        case .heart: drawHeart(particle, age: age, progress: progress, in: local)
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
        case .ring:
            let eased = 1 - pow(1 - progress, 3)
            let radius = side * (0.15 + 0.85 * eased)
            if particle.flip > 0 { local.scaleBy(x: 1, y: particle.flip) }
            let ringPath = circle(.zero, radius)
            let lineW = max(1, side * 0.048 * (1 - progress) + 1)
            local.stroke(ringPath, with: .color(particle.color.opacity(0.32 * (1 - progress))), lineWidth: lineW * 2.6)
            local.stroke(ringPath, with: .color(particle.color.opacity(0.9 * (1 - progress))), lineWidth: lineW)
            local.stroke(ringPath, with: .color(.white.opacity(0.45 * (1 - progress))), lineWidth: max(0.6, lineW * 0.35))
        case .drop:
            let tail = particle.position(at: max(0, age - particle.trail))
            var streak = Path()
            streak.move(to: CGPoint(x: tail.x - point.x, y: tail.y - point.y))
            streak.addLine(to: .zero)
            local.opacity = min(1, age / 0.1) * (progress < 0.85 ? 1 : (1 - progress) / 0.15)
            local.stroke(streak, with: .color(particle.color), style: StrokeStyle(lineWidth: side, lineCap: .round))
        case .burst:
            let late = min(1, age / 0.18) - 1
            let pop = max(0.01, 1 + 2.4 * late * late * late + 1.4 * late * late)
            local.opacity = progress < 0.75 ? 1 : (1 - progress) / 0.25
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: pop, y: pop)
            var burst = Path()
            let spikes = 12
            for corner in 0..<(spikes * 2) {
                let angle = Double(corner) * .pi / Double(spikes)
                let jag = 0.82 + 0.18 * sin(Double(corner) * 2.3 + particle.phase * 3)
                let reach = corner % 2 == 0 ? side * jag : side * 0.56
                let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                if corner == 0 { burst.move(to: vertex) } else { burst.addLine(to: vertex) }
            }
            burst.closeSubpath()
            local.fill(burst, with: .color(particle.color))
            local.stroke(burst, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: max(1.5, side * 0.03), lineJoin: .round))
        default:
            // A gliding leaf banks into its swing and foreshortens at each end, where it pitches up and stalls.
            let glideRate: Double? = if case let .glide(_, rate, _) = particle.motion { rate } else { nil }
            let turn = glideRate.map { sin($0 * age + particle.phase) } ?? cos(particle.flip * age * 2 * .pi + particle.phase)
            local.rotate(by: .radians(particle.spin * age + particle.phase + particle.glideTilt(at: age)))
            local.scaleBy(x: 1, y: max(abs(turn), glideRate == nil ? 0.12 : 0.3))
            // Petals (shape 3) fade in where they appear; paper bursts out of a cannon or popper at full strength.
            let fadeIn = Int(particle.trail) >= 3 ? min(1, age / 0.4) : 1
            local.opacity = fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
            let sheet = particle.material == .paper || particle.material == .foil
            let sheetColor = sheet ? EffectAdvanced.flipShade(particle.color, turn: turn, material: particle.material ?? .paper) : particle.color
            let shape: Path
            switch Int(particle.trail) {
            case 1: shape = Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
            case 2: shape = Path(roundedRect: CGRect(x: -side * 0.2, y: -side * 1.6, width: side * 0.4, height: side * 3.2), cornerRadius: side * 0.2)
            case 3:
                var petal = Path()
                petal.move(to: CGPoint(x: 0, y: -side * 0.7))
                petal.addQuadCurve(to: CGPoint(x: 0, y: side * 0.7), control: CGPoint(x: side * 0.75, y: -side * 0.1))
                petal.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.7), control: CGPoint(x: -side * 0.75, y: -side * 0.1))
                shape = petal
            case 4:
                // Three deterministic botanical leaf species (maple, veined broadleaf, pointed birch) keyed by phase.
                let species = Int(abs(particle.phase * 100)) % 3
                if species == 0 {
                    var maple = Path()
                    maple.move(to: CGPoint(x: 0, y: -side * 1.12))
                    maple.addLine(to: CGPoint(x: side * 0.24, y: -side * 0.52))
                    maple.addLine(to: CGPoint(x: side * 0.88, y: -side * 0.56))
                    maple.addLine(to: CGPoint(x: side * 0.54, y: -side * 0.06))
                    maple.addLine(to: CGPoint(x: side * 0.96, y: side * 0.22))
                    maple.addLine(to: CGPoint(x: side * 0.46, y: side * 0.44))
                    maple.addLine(to: CGPoint(x: side * 0.52, y: side * 0.72))
                    maple.addLine(to: CGPoint(x: 0, y: side * 0.56))
                    maple.addLine(to: CGPoint(x: -side * 0.52, y: side * 0.72))
                    maple.addLine(to: CGPoint(x: -side * 0.46, y: side * 0.44))
                    maple.addLine(to: CGPoint(x: -side * 0.96, y: side * 0.22))
                    maple.addLine(to: CGPoint(x: -side * 0.54, y: -side * 0.06))
                    maple.addLine(to: CGPoint(x: -side * 0.88, y: -side * 0.56))
                    maple.addLine(to: CGPoint(x: -side * 0.24, y: -side * 0.52))
                    maple.closeSubpath()
                    local.fill(maple, with: .color(particle.color))
                    var veins = Path()
                    veins.move(to: CGPoint(x: 0, y: side * 1.18))
                    veins.addLine(to: CGPoint(x: 0, y: -side * 0.82))
                    veins.move(to: CGPoint(x: 0, y: side * 0.22))
                    veins.addLine(to: CGPoint(x: side * 0.62, y: -side * 0.34))
                    veins.move(to: CGPoint(x: 0, y: side * 0.22))
                    veins.addLine(to: CGPoint(x: -side * 0.62, y: -side * 0.34))
                    veins.move(to: CGPoint(x: 0, y: side * 0.42))
                    veins.addLine(to: CGPoint(x: side * 0.66, y: side * 0.18))
                    veins.move(to: CGPoint(x: 0, y: side * 0.42))
                    veins.addLine(to: CGPoint(x: -side * 0.66, y: side * 0.18))
                    local.stroke(veins, with: .color(.black.opacity(0.22)), lineWidth: max(0.55, side * 0.065))
                } else if species == 1 {
                    var oval = Path()
                    oval.move(to: CGPoint(x: 0, y: -side))
                    oval.addCurve(to: CGPoint(x: 0, y: side),
                                  control1: CGPoint(x: side * 0.85, y: -side * 0.45),
                                  control2: CGPoint(x: side * 0.75, y: side * 0.5))
                    oval.addCurve(to: CGPoint(x: 0, y: -side),
                                  control1: CGPoint(x: -side * 0.75, y: side * 0.5),
                                  control2: CGPoint(x: -side * 0.85, y: -side * 0.45))
                    local.fill(oval, with: .color(particle.color))
                    var veins = Path()
                    veins.move(to: CGPoint(x: 0, y: -side * 0.8))
                    veins.addLine(to: CGPoint(x: 0, y: side * 1.2))
                    for off in [-0.32, 0.02, 0.34] {
                        let py = side * off
                        veins.move(to: CGPoint(x: 0, y: py))
                        veins.addQuadCurve(to: CGPoint(x: side * 0.48, y: py - side * 0.22),
                                           control: CGPoint(x: side * 0.32, y: py - side * 0.12))
                        veins.move(to: CGPoint(x: 0, y: py))
                        veins.addQuadCurve(to: CGPoint(x: -side * 0.48, y: py - side * 0.22),
                                           control: CGPoint(x: -side * 0.32, y: py - side * 0.12))
                    }
                    local.stroke(veins, with: .color(.black.opacity(0.20)), lineWidth: max(0.55, side * 0.065))
                } else {
                    var birch = Path()
                    birch.move(to: CGPoint(x: 0, y: -side * 1.08))
                    birch.addQuadCurve(to: CGPoint(x: 0, y: side * 1.02), control: CGPoint(x: side * 0.72, y: -side * 0.12))
                    birch.addQuadCurve(to: CGPoint(x: 0, y: -side * 1.08), control: CGPoint(x: -side * 0.72, y: -side * 0.12))
                    local.fill(birch, with: .color(particle.color))
                    var rib = Path()
                    rib.move(to: CGPoint(x: 0, y: -side * 0.82))
                    rib.addLine(to: CGPoint(x: 0, y: side * 1.22))
                    local.stroke(rib, with: .color(.black.opacity(0.20)), lineWidth: max(0.55, side * 0.065))
                }
                return
            case 5:
                // Four-leaf clover: four rounded heart-like leaflets around a tiny stem.
                for lobe in 0..<4 {
                    let angle = Double(lobe) * .pi / 2 + .pi / 4
                    let cx = cos(angle) * side * 0.42, cy = sin(angle) * side * 0.42
                    local.fill(circle(CGPoint(x: cx, y: cy), side * 0.44), with: .color(particle.color))
                }
                var stem = Path()
                stem.move(to: .zero)
                stem.addQuadCurve(to: CGPoint(x: side * 0.2, y: side * 1.15), control: CGPoint(x: -side * 0.15, y: side * 0.7))
                local.stroke(stem, with: .color(particle.color.opacity(0.85)), style: StrokeStyle(lineWidth: max(1, side * 0.14), lineCap: .round))
                return
            case 6:
                // Metallic coin disc with specular rim and inner glint.
                let disc = circle(.zero, side * 0.78)
                local.fill(disc, with: .color(sheetColor))
                local.stroke(disc, with: .color(.white.opacity(0.65)), lineWidth: max(0.8, side * 0.12))
                local.fill(circle(CGPoint(x: -side * 0.2, y: -side * 0.2), side * 0.22), with: .color(.white.opacity(0.55)))
                return
            case 7:
                // Fluttering banknote / envelope rectangle with crisp inner border.
                let rect = CGRect(x: -side * 1.1, y: -side * 0.62, width: side * 2.2, height: side * 1.24)
                local.fill(Path(roundedRect: rect, cornerRadius: side * 0.14), with: .color(sheetColor))
                local.stroke(Path(roundedRect: rect.insetBy(dx: side * 0.18, dy: side * 0.16), cornerRadius: side * 0.06),
                             with: .color(.white.opacity(0.55)), lineWidth: max(0.7, side * 0.08))
                return
            case 8:
                // Glossy wrapped candy with twisted side tails.
                var leftTail = Path()
                leftTail.move(to: CGPoint(x: -side * 0.65, y: 0))
                leftTail.addLine(to: CGPoint(x: -side * 1.25, y: -side * 0.48))
                leftTail.addLine(to: CGPoint(x: -side * 1.25, y: side * 0.48))
                leftTail.closeSubpath()
                var rightTail = Path()
                rightTail.move(to: CGPoint(x: side * 0.65, y: 0))
                rightTail.addLine(to: CGPoint(x: side * 1.25, y: -side * 0.48))
                rightTail.addLine(to: CGPoint(x: side * 1.25, y: side * 0.48))
                rightTail.closeSubpath()
                local.fill(leftTail, with: .color(particle.color.opacity(0.82)))
                local.fill(rightTail, with: .color(particle.color.opacity(0.82)))
                let body = Path(ellipseIn: CGRect(x: -side * 0.72, y: -side * 0.52, width: side * 1.44, height: side * 1.04))
                local.fill(body, with: .color(particle.color))
                local.fill(Path(ellipseIn: CGRect(x: -side * 0.4, y: -side * 0.34, width: side * 0.52, height: side * 0.22)),
                           with: .color(.white.opacity(0.55)))
                return
            case 9:
                // Mini heart confetti.
                local.fill(heartPath(side * 1.4), with: .color(particle.color))
                return
            case 10:
                // Faceted diamond confetti glint.
                var gem = Path()
                gem.move(to: CGPoint(x: 0, y: -side))
                gem.addLine(to: CGPoint(x: side * 0.7, y: 0))
                gem.addLine(to: CGPoint(x: 0, y: side))
                gem.addLine(to: CGPoint(x: -side * 0.7, y: 0))
                gem.closeSubpath()
                local.fill(gem, with: .color(particle.color))
                local.stroke(gem, with: .color(.white.opacity(0.65)), lineWidth: 0.7)
                return
            case 11:
                // Notched cherry-blossom (sakura) petal with delicate top cleft and soft blush gradient.
                var sakura = Path()
                sakura.move(to: CGPoint(x: 0, y: side * 0.78))
                sakura.addCurve(to: CGPoint(x: side * 0.24, y: -side * 0.72),
                                control1: CGPoint(x: side * 0.78, y: side * 0.35),
                                control2: CGPoint(x: side * 0.76, y: -side * 0.52))
                sakura.addLine(to: CGPoint(x: 0, y: -side * 0.44))
                sakura.addLine(to: CGPoint(x: -side * 0.24, y: -side * 0.72))
                sakura.addCurve(to: CGPoint(x: 0, y: side * 0.78),
                                control1: CGPoint(x: -side * 0.76, y: -side * 0.52),
                                control2: CGPoint(x: -side * 0.78, y: side * 0.35))
                sakura.closeSubpath()
                local.fill(sakura, with: .linearGradient(
                    Gradient(colors: [particle.color.opacity(0.95), .white.opacity(0.92)]),
                    startPoint: CGPoint(x: 0, y: side * 0.75), endPoint: CGPoint(x: 0, y: -side * 0.7)
                ))
                return
            case 12:
                // Puffy buttered popcorn kernel (multi-lobe organic cloud + warm butter crevice + hull).
                local.fill(circle(CGPoint(x: 0, y: side * 0.24), side * 0.36), with: .color(Color(red: 0.78, green: 0.52, blue: 0.16)))
                let lobes: [(Double, Double, Double)] = [
                    (-0.42, -0.18, 0.46), (0.42, -0.14, 0.44), (0.0, -0.44, 0.48), (-0.18, 0.26, 0.38), (0.26, 0.22, 0.36),
                ]
                for (lx, ly, lr) in lobes {
                    let lobe = circle(CGPoint(x: lx * side, y: ly * side), lr * side)
                    local.fill(lobe, with: .color(particle.color))
                    local.stroke(lobe, with: .color(Color(red: 0.74, green: 0.48, blue: 0.12).opacity(0.48)), lineWidth: max(0.85, side * 0.065))
                }
                local.fill(circle(CGPoint(x: 0, y: -side * 0.05), side * 0.28), with: .color(Color(red: 0.98, green: 0.80, blue: 0.26).opacity(0.75)))
                local.fill(circle(CGPoint(x: -side * 0.2, y: -side * 0.36), side * 0.18), with: .color(.white.opacity(0.55)))
                return
            case 13:
                // Beveled 5-point heraldic gold star (distinct from 4-point sparkle glints).
                var star5 = Path()
                for corner in 0..<10 {
                    let angle = Double(corner) * .pi / 5 - .pi / 2
                    let reach = corner.isMultiple(of: 2) ? side : side * 0.44
                    let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                    if corner == 0 { star5.move(to: vertex) } else { star5.addLine(to: vertex) }
                }
                star5.closeSubpath()
                local.fill(star5, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.95), particle.color, Color(red: 0.82, green: 0.52, blue: 0.08)]),
                    startPoint: CGPoint(x: -side * 0.5, y: -side), endPoint: CGPoint(x: side * 0.5, y: side)
                ))
                local.stroke(star5, with: .color(.white.opacity(0.55)), lineWidth: max(0.8, side * 0.06))
                return
            case 14:
                // Broad tropical hibiscus/floral petal with warm central vein.
                var bloom = Path()
                bloom.move(to: CGPoint(x: 0, y: side * 0.85))
                bloom.addCurve(to: CGPoint(x: 0, y: -side * 0.85),
                               control1: CGPoint(x: side * 0.95, y: side * 0.25),
                               control2: CGPoint(x: side * 0.82, y: -side * 0.72))
                bloom.addCurve(to: CGPoint(x: 0, y: side * 0.85),
                               control1: CGPoint(x: -side * 0.82, y: -side * 0.72),
                               control2: CGPoint(x: -side * 0.95, y: side * 0.25))
                bloom.closeSubpath()
                local.fill(bloom, with: .linearGradient(
                    Gradient(colors: [particle.color, particle.color.opacity(0.75)]),
                    startPoint: CGPoint(x: 0, y: -side * 0.8), endPoint: CGPoint(x: 0, y: side * 0.8)
                ))
                var vein = Path()
                vein.move(to: CGPoint(x: 0, y: side * 0.7))
                vein.addLine(to: CGPoint(x: 0, y: -side * 0.35))
                local.stroke(vein, with: .color(Color(red: 1, green: 0.92, blue: 0.55).opacity(0.55)), lineWidth: max(0.7, side * 0.08))
                return
            default: shape = Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5))
            }
            local.fill(shape, with: .color(sheetColor))
        }
    }

    // MARK: Express shapes

    /// A heart `size` wide, its point down, centred on the origin.
    static func heartPath(_ size: Double) -> Path {
        let s = size / 2
        var path = Path()
        path.move(to: CGPoint(x: 0, y: s * 0.95))
        path.addCurve(to: CGPoint(x: -s, y: -s * 0.15), control1: CGPoint(x: -s * 0.25, y: s * 0.65), control2: CGPoint(x: -s, y: s * 0.3))
        path.addCurve(to: CGPoint(x: 0, y: -s * 0.55), control1: CGPoint(x: -s, y: -s * 0.85), control2: CGPoint(x: -s * 0.15, y: -s * 0.95))
        path.addCurve(to: CGPoint(x: s, y: -s * 0.15), control1: CGPoint(x: s * 0.15, y: -s * 0.95), control2: CGPoint(x: s, y: -s * 0.85))
        path.addCurve(to: CGPoint(x: 0, y: s * 0.95), control1: CGPoint(x: s, y: s * 0.3), control2: CGPoint(x: s * 0.25, y: s * 0.65))
        path.closeSubpath()
        return path
    }

    /// A drawn heart: it eases in, rocks gently, swells on each beat, and glows when `twinkle` is set.
    private static func drawHeart(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let late = min(1, age / 0.3) - 1
        var scale = max(0.01, 1 + 2 * late * late * late + 1.1 * late * late)
        for beat in particle.beats {
            let since = age - beat
            if since >= 0, since < 0.24 { scale *= 1 + 0.28 * sin(since / 0.24 * .pi) }
        }
        local.opacity = progress < 0.72 ? 1 : (1 - progress) / 0.28
        local.rotate(by: .radians(particle.spin * sin(particle.swayRate * age + particle.phase)))
        local.scaleBy(x: scale, y: scale)
        let side = particle.size
        if particle.twinkle {
            local.fill(circle(.zero, side * 1.1),
                       with: .radialGradient(Gradient(colors: [particle.color.opacity(0.45), particle.color.opacity(0)]),
                                             center: .zero, startRadius: side * 0.2, endRadius: side * 1.1))
        }
        let heart = heartPath(side)
        local.fill(heart, with: .linearGradient(Gradient(colors: [particle.color.opacity(0.85), particle.color]),
                                                startPoint: CGPoint(x: 0, y: -side / 2), endPoint: CGPoint(x: 0, y: side / 2)))
        local.fill(Path(ellipseIn: CGRect(x: -side * 0.34, y: -side * 0.3, width: side * 0.2, height: side * 0.13)),
                   with: .color(.white.opacity(0.45)))
    }

    /// A soap bubble: iridescent rim, luminous inner sheen, twin specular highlights, and delicate pop droplets.
    private static func drawBubble(_ particle: EffectScript.Particle, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let popping = max(0, progress - 0.88) / 0.12
        local.opacity = min(1, progress / 0.08) * (1 - popping * 0.92)
        local.scaleBy(x: 1 + popping * 0.45, y: 1 + popping * 0.45)
        let ball = circle(.zero, side)
        local.fill(ball, with: .radialGradient(
            Gradient(colors: [particle.color.opacity(0.04), particle.color.opacity(0.14), particle.color.opacity(0.32)]),
            center: CGPoint(x: -side * 0.2, y: -side * 0.2), startRadius: 0, endRadius: side
        ))
        local.stroke(ball, with: .color(particle.color.opacity(0.75)), lineWidth: max(1, side * 0.075))
        local.fill(Path(ellipseIn: CGRect(x: -side * 0.56, y: -side * 0.62, width: side * 0.42, height: side * 0.26)),
                   with: .color(.white.opacity(0.82)))
        local.fill(circle(CGPoint(x: side * 0.36, y: side * 0.36), side * 0.11), with: .color(.white.opacity(0.5)))
        if popping > 0.08 {
            for dot in 0..<6 {
                let a = Double(dot) * .pi / 3 + particle.phase
                let dist = side * (1.05 + popping * 0.65)
                local.fill(circle(CGPoint(x: cos(a) * dist, y: sin(a) * dist), max(0.9, side * 0.11 * (1 - popping))),
                           with: .color(.white.opacity(0.75 * (1 - popping))))
            }
        }
    }

    /// Winged/organic aerial silhouettes (`trail`: 0 butterfly, 1 gothic flapping bat, 2 fiery phoenix plume, 3 dandelion parachute seed).
    private static func drawButterfly(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.25) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        if !particle.orientToPath {
            local.rotate(by: .radians(particle.spin * sin(particle.swayRate * age + particle.phase)))
        }
        switch Int(particle.trail) {
        case 1:
            // Gothic flapping bat with pointed ears and scalloped wings.
            let flap = sin(particle.flip * .pi * age + particle.phase) * side * 0.55
            var bat = Path()
            bat.move(to: CGPoint(x: 0, y: -side * 0.22))
            bat.addLine(to: CGPoint(x: -side * 0.18, y: -side * 0.48))
            bat.addLine(to: CGPoint(x: -side * 0.28, y: -side * 0.18))
            bat.addQuadCurve(to: CGPoint(x: -side * 1.35, y: -side * 0.35 + flap),
                             control: CGPoint(x: -side * 0.75, y: -side * 0.65 + flap * 0.6))
            bat.addQuadCurve(to: CGPoint(x: -side * 0.65, y: side * 0.22 + flap * 0.3),
                             control: CGPoint(x: -side * 0.95, y: side * 0.15 + flap * 0.5))
            bat.addQuadCurve(to: CGPoint(x: 0, y: side * 0.32), control: CGPoint(x: -side * 0.3, y: side * 0.08))
            bat.addQuadCurve(to: CGPoint(x: side * 0.65, y: side * 0.22 + flap * 0.3),
                             control: CGPoint(x: side * 0.3, y: side * 0.08))
            bat.addQuadCurve(to: CGPoint(x: side * 1.35, y: -side * 0.35 + flap),
                             control: CGPoint(x: side * 0.95, y: side * 0.15 + flap * 0.5))
            bat.addQuadCurve(to: CGPoint(x: side * 0.28, y: -side * 0.18),
                             control: CGPoint(x: side * 0.75, y: -side * 0.65 + flap * 0.6))
            bat.addLine(to: CGPoint(x: side * 0.18, y: -side * 0.48))
            bat.closeSubpath()
            local.fill(bat, with: .color(particle.color))
            local.stroke(bat, with: .color(Color(red: 1, green: 0.62, blue: 0.2).opacity(0.45)), lineWidth: 0.9)
            return
        case 2:
            // Luminous curved phoenix feather plume.
            let sway = sin(age * 6 + particle.phase) * side * 0.16
            var feather = Path()
            feather.move(to: CGPoint(x: 0, y: -side * 1.35))
            feather.addQuadCurve(to: CGPoint(x: sway, y: side * 1.25), control: CGPoint(x: side * 0.72, y: -side * 0.1))
            feather.addQuadCurve(to: CGPoint(x: 0, y: -side * 1.35), control: CGPoint(x: -side * 0.52, y: side * 0.2))
            local.fill(feather, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.95), particle.color, Color(red: 1, green: 0.22, blue: 0.08).opacity(0.8)]),
                startPoint: CGPoint(x: 0, y: -side * 1.3), endPoint: CGPoint(x: 0, y: side * 1.2)
            ))
            var quill = Path()
            quill.move(to: CGPoint(x: 0, y: -side * 1.15))
            quill.addQuadCurve(to: CGPoint(x: sway, y: side * 1.35), control: CGPoint(x: side * 0.1, y: 0))
            local.stroke(quill, with: .color(.white.opacity(0.7)), lineWidth: max(0.9, side * 0.08))
            return
        case 3:
            // Delicate dandelion parachute seed (pappus filaments + slender stalk + achene).
            var pappus = Path()
            for filament in 0..<7 {
                let angle = -.pi * 0.85 + Double(filament) / 6.0 * (.pi * 0.7)
                pappus.move(to: CGPoint(x: 0, y: -side * 0.25))
                pappus.addLine(to: CGPoint(x: cos(angle) * side * 0.95, y: -side * 0.25 + sin(angle) * side * 0.85))
            }
            pappus.move(to: CGPoint(x: 0, y: -side * 0.25))
            pappus.addLine(to: CGPoint(x: 0, y: side * 0.82))
            local.stroke(pappus, with: .color(particle.color.opacity(0.88)),
                         style: StrokeStyle(lineWidth: max(0.8, side * 0.08), lineCap: .round))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.12, y: side * 0.7, width: side * 0.24, height: side * 0.36)),
                       with: .color(Color(red: 0.96, green: 0.86, blue: 0.62)))
            local.fill(circle(CGPoint(x: 0, y: -side * 0.55), side * 0.42),
                       with: .radialGradient(Gradient(colors: [.white.opacity(0.45), .white.opacity(0)]),
                                             center: CGPoint(x: 0, y: -side * 0.55), startRadius: 0, endRadius: side * 0.42))
            return
        default:
            let flap = 0.20 + 0.80 * abs(sin(particle.flip * .pi * age + particle.phase))
            var wings = local
            wings.scaleBy(x: flap, y: 1)
            for direction in [-1.0, 1.0] {
                var forewing = Path()
                forewing.move(to: CGPoint(x: direction * side * 0.06, y: -side * 0.14))
                forewing.addCurve(to: CGPoint(x: direction * side * 1.15, y: -side * 0.76),
                                  control1: CGPoint(x: direction * side * 0.36, y: -side * 0.88),
                                  control2: CGPoint(x: direction * side * 0.92, y: -side * 1.02))
                forewing.addCurve(to: CGPoint(x: direction * side * 0.08, y: side * 0.12),
                                  control1: CGPoint(x: direction * side * 1.18, y: -side * 0.24),
                                  control2: CGPoint(x: direction * side * 0.62, y: side * 0.14))
                forewing.closeSubpath()
                wings.fill(forewing, with: .linearGradient(
                    Gradient(colors: [particle.color, particle.color.opacity(0.76)]),
                    startPoint: .zero, endPoint: CGPoint(x: direction * side * 1.1, y: -side * 0.72)
                ))
                var hindwing = Path()
                hindwing.move(to: CGPoint(x: direction * side * 0.08, y: side * 0.04))
                hindwing.addCurve(to: CGPoint(x: direction * side * 0.72, y: side * 0.66),
                                  control1: CGPoint(x: direction * side * 0.74, y: side * 0.06),
                                  control2: CGPoint(x: direction * side * 0.92, y: side * 0.44))
                hindwing.addCurve(to: CGPoint(x: direction * side * 0.06, y: side * 0.42),
                                  control1: CGPoint(x: direction * side * 0.48, y: side * 0.84),
                                  control2: CGPoint(x: direction * side * 0.18, y: side * 0.70))
                hindwing.closeSubpath()
                wings.fill(hindwing, with: .color(particle.color.opacity(0.84)))
                var vein = Path()
                vein.move(to: CGPoint(x: direction * side * 0.1, y: -side * 0.1))
                vein.addQuadCurve(to: CGPoint(x: direction * side * 0.92, y: -side * 0.62),
                                  control: CGPoint(x: direction * side * 0.54, y: -side * 0.56))
                vein.move(to: CGPoint(x: direction * side * 0.1, y: side * 0.08))
                vein.addQuadCurve(to: CGPoint(x: direction * side * 0.56, y: side * 0.48),
                                  control: CGPoint(x: direction * side * 0.42, y: side * 0.22))
                wings.stroke(vein, with: .color(.white.opacity(0.32)), lineWidth: max(0.6, side * 0.045))
                wings.fill(circle(CGPoint(x: direction * side * 0.78, y: -side * 0.52), side * 0.11), with: .color(.white.opacity(0.68)))
                wings.fill(circle(CGPoint(x: direction * side * 0.46, y: side * 0.44), side * 0.08), with: .color(.white.opacity(0.45)))
            }
            local.fill(Path(roundedRect: CGRect(x: -side * 0.06, y: -side * 0.58, width: side * 0.12, height: side * 1.12), cornerRadius: side * 0.06),
                       with: .color(Color(red: 0.18, green: 0.14, blue: 0.12)))
            var antennae = Path()
            for dir in [-1.0, 1.0] {
                antennae.move(to: CGPoint(x: 0, y: -side * 0.54))
                antennae.addQuadCurve(to: CGPoint(x: dir * side * 0.22, y: -side * 0.92),
                                      control: CGPoint(x: dir * side * 0.06, y: -side * 0.78))
            }
            local.stroke(antennae, with: .color(Color(red: 0.2, green: 0.16, blue: 0.14).opacity(0.75)),
                         style: StrokeStyle(lineWidth: max(0.6, side * 0.04), lineCap: .round))
        }
    }

    /// Soft beams fanning out from a sun, turning slowly.
    private static func drawRays(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint, in context: GraphicsContext) {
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
        context.fill(beams, with: .radialGradient(Gradient(colors: [particle.color.opacity(alpha), particle.color.opacity(0)]),
                                                  center: center, startRadius: 0, endRadius: particle.size))
    }

    /// An aurora curtain: a wavy band across the whole sky (at the particle's height) that fades downwards and ripples as it glows and fades.
    private static func drawRibbon(_ particle: EffectScript.Particle, age: Double, progress: Double, width: Double, in context: GraphicsContext) {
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
                Gradient(colors: [particle.color.opacity(0), particle.color.opacity(alpha * 0.24),
                                  particle.color.opacity(alpha * 0.08), particle.color.opacity(0)]),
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
                        .init(color: particle.color.opacity(0), location: 0.0),
                        .init(color: .white.opacity(rayA * 0.42), location: 0.10),
                        .init(color: particle.color.opacity(rayA * 0.72), location: 0.28),
                        .init(color: upperViolet.opacity(rayA * 0.28), location: 0.72),
                        .init(color: upperViolet.opacity(0), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: 0, y: ryBase + depth * 0.10),
                    endPoint: CGPoint(x: 0, y: ryBase - rayH)
                ))
            }
            return
        }
        context.fill(band, with: .linearGradient(Gradient(colors: [particle.color.opacity(0), particle.color.opacity(alpha),
                                                                   particle.color.opacity(alpha * 0.35), particle.color.opacity(0)]),
                                                 startPoint: CGPoint(x: 0, y: minimum), endPoint: CGPoint(x: 0, y: minimum + depth + wave * 2.8)))
    }

    /// A directional light cone with soft concentric lateral falloff (spotlight, tractor beam, prism ray, siren sweep).
    private static func drawBeam(_ particle: EffectScript.Particle, age: Double, progress: Double, origin: CGPoint,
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
                Gradient(colors: [particle.color.opacity(a), particle.color.opacity(a * 0.45), particle.color.opacity(0)]),
                startPoint: origin, endPoint: tip
            ))
        }
    }

    /// A glowing luminous curved arc (rainbow band, solar eclipse corona, protective shield arc, cosmic halo).
    private static func drawArc(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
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
        context.stroke(arc, with: .color(particle.color.opacity(alpha * 0.35)),
                       style: StrokeStyle(lineWidth: thickness * 2.2, lineCap: .round))
        context.stroke(arc, with: .color(particle.color.opacity(alpha)),
                       style: StrokeStyle(lineWidth: thickness, lineCap: .round))
    }

    /// A faceted crystalline diamond shard with specular highlight and subtle twinkle.
    private static func drawShard(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let glint = particle.twinkle ? (0.65 + 0.35 * sin(age * 14 + particle.phase)) : 1.0
        local.opacity = min(1, age / 0.16) * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * glint
        local.rotate(by: .radians(particle.spin * age + particle.phase))
        var diamond = Path()
        diamond.move(to: CGPoint(x: 0, y: -side))
        diamond.addLine(to: CGPoint(x: side * 0.56, y: 0))
        diamond.addLine(to: CGPoint(x: 0, y: side))
        diamond.addLine(to: CGPoint(x: -side * 0.56, y: 0))
        diamond.closeSubpath()
        local.fill(diamond, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.9), particle.color, particle.color.opacity(0.65)]),
            startPoint: CGPoint(x: 0, y: -side), endPoint: CGPoint(x: 0, y: side)
        ))
        local.stroke(diamond, with: .color(.white.opacity(0.75)), lineWidth: max(0.7, side * 0.08))
    }

    /// An organic asymmetric swaying flame tongue with heat aura and slender incandescent core.
    private static func drawFlame(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let flicker = 0.86 + 0.18 * sin(age * 19 + particle.phase)
        let swell = min(1, age / 0.12) * (1 - progress * 0.42)
        local.opacity = min(1, age / 0.1) * (progress < 0.65 ? 1 : (1 - progress) / 0.35)
        local.scaleBy(x: swell * (1.88 - 0.88 * flicker), y: swell * flicker)
        // Feathered radiant heat aura around the base.
        let auraR = side * 1.25
        local.fill(circle(CGPoint(x: 0, y: side * 0.22), auraR), with: .radialGradient(
            Gradient(colors: [particle.color.opacity(0.32), particle.color.opacity(0)]),
            center: CGPoint(x: 0, y: side * 0.22), startRadius: 0, endRadius: auraR
        ))
        let tipX = sin(age * 13 + particle.phase) * side * 0.36
        let midLean = cos(age * 9.5 + particle.phase * 1.3) * side * 0.22
        var tongue = Path()
        tongue.move(to: CGPoint(x: 0, y: side * 0.72))
        tongue.addCurve(to: CGPoint(x: tipX, y: -side * 1.32),
                        control1: CGPoint(x: side * 0.82, y: side * 0.42),
                        control2: CGPoint(x: side * 0.48 + midLean, y: -side * 0.45))
        tongue.addCurve(to: CGPoint(x: 0, y: side * 0.72),
                        control1: CGPoint(x: -side * 0.36 + midLean, y: -side * 0.48),
                        control2: CGPoint(x: -side * 0.82, y: side * 0.42))
        tongue.closeSubpath()
        local.fill(tongue, with: .linearGradient(
            Gradient(stops: [
                .init(color: particle.color.opacity(0.92), location: 0.0),
                .init(color: Color(red: 1, green: 0.66, blue: 0.14).opacity(0.95), location: 0.52),
                .init(color: Color(red: 1, green: 0.94, blue: 0.52), location: 1.0),
            ]),
            startPoint: CGPoint(x: tipX, y: -side * 1.25), endPoint: CGPoint(x: 0, y: side * 0.7)
        ))
        // Slender inner incandescent flame core (tapered tongue, not a round bulb dot).
        var core = Path()
        core.move(to: CGPoint(x: 0, y: side * 0.54))
        core.addCurve(to: CGPoint(x: tipX * 0.45, y: -side * 0.56),
                      control1: CGPoint(x: side * 0.36, y: side * 0.34),
                      control2: CGPoint(x: side * 0.22 + midLean * 0.5, y: -side * 0.14))
        core.addCurve(to: CGPoint(x: 0, y: side * 0.54),
                      control1: CGPoint(x: -side * 0.18 + midLean * 0.5, y: -side * 0.14),
                      control2: CGPoint(x: -side * 0.36, y: side * 0.34))
        core.closeSubpath()
        local.fill(core, with: .linearGradient(
            Gradient(colors: [Color(red: 1, green: 0.96, blue: 0.72).opacity(0.75), .white.opacity(0.92)]),
            startPoint: CGPoint(x: 0, y: -side * 0.5), endPoint: CGPoint(x: 0, y: side * 0.52)
        ))
    }

    /// A drawn musical eighth note with oval head, stem, and curved flag.
    private static func drawNote(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.18) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        local.rotate(by: .radians(0.18 * sin(particle.swayRate * age + particle.phase)))
        let head = Path(ellipseIn: CGRect(x: -side * 0.45, y: side * 0.1, width: side * 0.62, height: side * 0.44))
        local.fill(head, with: .color(particle.color))
        var stem = Path()
        stem.move(to: CGPoint(x: side * 0.12, y: side * 0.28))
        stem.addLine(to: CGPoint(x: side * 0.12, y: -side * 0.78))
        stem.addQuadCurve(to: CGPoint(x: side * 0.56, y: -side * 0.22), control: CGPoint(x: side * 0.62, y: -side * 0.62))
        local.stroke(stem, with: .color(particle.color), style: StrokeStyle(lineWidth: max(1.4, side * 0.13), lineCap: .round, lineJoin: .round))
    }

    /// A glowing calligraphic trim-path (`points` drawn progressively from 0 to 1, optionally trailing as a luminous segment).
    private static func drawStroke(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var pts = particle.points
        if particle.morphTarget.count == pts.count, !pts.isEmpty {
            // Shape & Growth morph: ease from the first shape to the second across the stroke's life.
            let u = progress < 0.5 ? 4 * progress * progress * progress : 1 - pow(-2 * progress + 2, 3) / 2
            pts = zip(pts, particle.morphTarget).map { a, b in CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u) }
        }
        guard pts.count >= 2 else { return }
        let alpha = min(1, age / 0.1) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        guard alpha > 0.005 else { return }
        let headFrac: Double
        let tailFrac: Double
        if particle.trail > 0.01 {
            headFrac = min(1, progress / (1 - particle.trail * 0.45))
            tailFrac = max(0, headFrac - particle.trail)
        } else {
            headFrac = min(1, progress / 0.42)
            tailFrac = 0
        }
        guard headFrac > tailFrac + 0.002 else { return }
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
        var path = Path()
        let startPt = sample(tailFrac)
        let endPt = sample(headFrac)
        path.move(to: startPt)
        if startIdx <= endIdx {
            for idx in startIdx...endIdx where idx >= 0 && idx < pts.count {
                path.addLine(to: pts[idx])
            }
        }
        path.addLine(to: endPt)
        let w = max(1, particle.size)
        if particle.twinkle || w <= 8 {
            context.stroke(path, with: .color(particle.color.opacity(alpha * 0.28)),
                           style: StrokeStyle(lineWidth: w * 3.2, lineCap: .round, lineJoin: .round))
        }
        context.stroke(path, with: .color(particle.color.opacity(alpha * 0.94)),
                       style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
        if particle.twinkle || w <= 8 {
            context.stroke(path, with: .color(.white.opacity(alpha * 0.65)),
                           style: StrokeStyle(lineWidth: max(0.8, w * 0.35), lineCap: .round, lineJoin: .round))
        }
        if particle.twinkle, headFrac < 0.995 {
            context.fill(circle(endPt, w * 2.2),
                         with: .radialGradient(Gradient(colors: [.white.opacity(alpha), particle.color.opacity(alpha * 0.55), particle.color.opacity(0)]),
                                               center: endPt, startRadius: 0, endRadius: w * 2.2))
        }
    }

    /// Volumetric 3D spheres & celestial props (`trail`: 0 moon, 1 boba pearl, 2 black hole, 3 eclipse disc, 4 disco ball, 5 sky lantern, 6 sun core).
    private static func drawOrb(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let r = particle.size
        let alpha = min(1, age / 0.2) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        guard alpha > 0.005 else { return }
        local.opacity = alpha
        for beat in particle.beats {
            let since = age - beat
            if since >= 0, since < 0.24 {
                let pulse = 1 + 0.14 * sin(since / 0.24 * .pi)
                local.scaleBy(x: pulse, y: pulse)
            }
        }
        switch Int(particle.trail) {
        case 1:
            // Glossy dark boba tapioca pearl.
            let ball = circle(.zero, r)
            local.fill(ball, with: .radialGradient(
                Gradient(colors: [Color(red: 0.38, green: 0.22, blue: 0.12), Color(red: 0.14, green: 0.07, blue: 0.04), Color(red: 0.06, green: 0.03, blue: 0.02)]),
                center: CGPoint(x: -r * 0.28, y: -r * 0.28), startRadius: 0, endRadius: r
            ))
            local.fill(Path(ellipseIn: CGRect(x: -r * 0.45, y: -r * 0.52, width: r * 0.38, height: r * 0.24)),
                       with: .color(.white.opacity(0.62)))
        case 2:
            // Black hole event horizon with glowing relativistic photon ring.
            local.fill(circle(.zero, r * 2.1), with: .radialGradient(
                Gradient(colors: [particle.color.opacity(0.95), particle.color.opacity(0.35), particle.color.opacity(0)]),
                center: .zero, startRadius: r * 0.72, endRadius: r * 2.1
            ))
            local.fill(circle(.zero, r * 0.92), with: .color(.black))
            local.stroke(circle(.zero, r * 0.98), with: .color(.white.opacity(0.85)), lineWidth: max(1.5, r * 0.07))
            local.stroke(circle(.zero, r * 1.15), with: .color(particle.color.opacity(0.75)), lineWidth: max(2.0, r * 0.1))
        case 3:
            // Solar eclipse occulting lunar disc with blazing golden corona rim.
            local.fill(circle(.zero, r * 1.65), with: .radialGradient(
                Gradient(colors: [particle.color.opacity(0.9), particle.color.opacity(0.35), particle.color.opacity(0)]),
                center: .zero, startRadius: r * 0.85, endRadius: r * 1.65
            ))
            local.fill(circle(.zero, r), with: .color(Color(red: 0.02, green: 0.02, blue: 0.05)))
            local.stroke(circle(.zero, r * 1.02), with: .color(particle.color.opacity(0.9)), lineWidth: max(1.4, r * 0.055))
        case 4:
            // Faceted rotating disco mirror ball suspended from a ceiling cord.
            var cord = Path()
            cord.move(to: CGPoint(x: 0, y: -r * 6))
            cord.addLine(to: CGPoint(x: 0, y: -r))
            local.stroke(cord, with: .color(.white.opacity(0.45)), lineWidth: 1.5)
            local.fill(circle(.zero, r * 1.4), with: .radialGradient(
                Gradient(colors: [particle.color.opacity(0.35), particle.color.opacity(0)]),
                center: .zero, startRadius: r * 0.4, endRadius: r * 1.4
            ))
            local.fill(circle(.zero, r), with: .radialGradient(
                Gradient(colors: [.white, Color(white: 0.72), Color(white: 0.28)]),
                center: CGPoint(x: -r * 0.25, y: -r * 0.25), startRadius: 0, endRadius: r
            ))
            let rot = age * max(0.8, abs(particle.spin))
            for row in -2...2 {
                let y = Double(row) * r * 0.34
                let rowW = sqrt(max(0, r * r - y * y)) * 0.88
                for col in 0..<5 {
                    let phase = (Double(col) / 5.0 * .pi) + rot
                    let x = cos(phase) * rowW
                    let glint = pow(max(0, sin(phase * 2 + Double(row))), 3)
                    let tileW = r * 0.22 * max(0.25, abs(sin(phase)))
                    let tile = Path(CGRect(x: x - tileW / 2, y: y - r * 0.12, width: tileW, height: r * 0.24))
                    local.fill(tile, with: .color(.white.opacity(0.22 + 0.72 * glint)))
                }
            }
        case 5:
            // Glowing golden Kongming paper sky lantern with flickering inner flame.
            let flicker = 0.85 + 0.15 * sin(age * 14 + particle.phase)
            let h = r * 1.35
            var lantern = Path()
            lantern.move(to: CGPoint(x: -r * 0.65, y: -h * 0.5))
            lantern.addQuadCurve(to: CGPoint(x: r * 0.65, y: -h * 0.5), control: CGPoint(x: 0, y: -h * 0.68))
            lantern.addQuadCurve(to: CGPoint(x: r * 0.42, y: h * 0.45), control: CGPoint(x: r * 0.85, y: 0))
            lantern.addLine(to: CGPoint(x: -r * 0.42, y: h * 0.45))
            lantern.addQuadCurve(to: CGPoint(x: -r * 0.65, y: -h * 0.5), control: CGPoint(x: -r * 0.85, y: 0))
            lantern.closeSubpath()
            local.fill(lantern, with: .radialGradient(
                Gradient(colors: [.white.opacity(0.95 * flicker), Color(red: 1, green: 0.84, blue: 0.35), particle.color]),
                center: CGPoint(x: 0, y: h * 0.22), startRadius: 0, endRadius: h * 0.82
            ))
            local.stroke(lantern, with: .color(Color(red: 0.72, green: 0.28, blue: 0.08).opacity(0.45)), lineWidth: 0.9)
            local.fill(circle(CGPoint(x: 0, y: h * 0.36), r * 0.16 * flicker), with: .color(.white.opacity(0.92)))
        case 6:
            // Blazing golden sun core.
            local.fill(circle(.zero, r * 1.9), with: .radialGradient(
                Gradient(colors: [.white, particle.color.opacity(0.9), particle.color.opacity(0.3), particle.color.opacity(0)]),
                center: .zero, startRadius: 0, endRadius: r * 1.9
            ))
        default:
            // Luminous celestial harvest moon with subtle maria craters.
            local.fill(circle(.zero, r * 1.6), with: .radialGradient(
                Gradient(colors: [particle.color.opacity(0.55), particle.color.opacity(0)]),
                center: .zero, startRadius: r * 0.65, endRadius: r * 1.6
            ))
            local.fill(circle(.zero, r), with: .radialGradient(
                Gradient(colors: [.white, particle.color, particle.color.opacity(0.82)]),
                center: CGPoint(x: -r * 0.22, y: -r * 0.22), startRadius: 0, endRadius: r
            ))
            for (cx, cy, cr) in [(-0.28, -0.15, 0.22), (0.24, 0.18, 0.26), (0.12, -0.34, 0.14), (-0.12, 0.32, 0.16)] {
                local.fill(circle(CGPoint(x: cx * r, y: cy * r), cr * r),
                           with: .color(Color(red: 0.68, green: 0.62, blue: 0.5).opacity(0.18)))
            }
        }
    }

    /// Genuine soft photographic out-of-focus lens bokeh (center-weighted radial defocus, zero soap-bubble rim).
    private static func drawBokeh(_ particle: EffectScript.Particle, age: Double, progress: Double,
                                  center: CGPoint, in context: GraphicsContext) {
        let shimmer = particle.twinkle ? (0.78 + 0.22 * sin(age * 4.5 + particle.phase)) : 1.0
        let alpha = 0.26 * pow(sin(progress * .pi), 0.7) * shimmer
        guard alpha > 0.004 else { return }
        let r = particle.size * (0.97 + 0.03 * sin(age * 2.2 + particle.phase))
        let disc = circle(center, r)
        context.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: particle.color.opacity(alpha * 0.65), location: 0.0),
                .init(color: particle.color.opacity(alpha * 0.50), location: 0.58),
                .init(color: particle.color.opacity(alpha * 0.16), location: 0.84),
                .init(color: particle.color.opacity(0), location: 1.0),
            ]),
            center: center, startRadius: 0, endRadius: r
        ))
    }

    /// Crisp 8-bit glowing pixel cube (`trail: 0`) or upward XP chevron (`trail: 1`).
    private static func drawPixel(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.12) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        if Int(particle.trail) == 1 {
            var chev = Path()
            chev.move(to: CGPoint(x: -side, y: side * 0.45))
            chev.addLine(to: CGPoint(x: 0, y: -side * 0.55))
            chev.addLine(to: CGPoint(x: side, y: side * 0.45))
            local.stroke(chev, with: .color(particle.color),
                         style: StrokeStyle(lineWidth: max(2.0, side * 0.32), lineCap: .square, lineJoin: .miter))
            local.stroke(chev, with: .color(.white.opacity(0.65)),
                         style: StrokeStyle(lineWidth: max(1.0, side * 0.12), lineCap: .square, lineJoin: .miter))
        } else {
            let rect = CGRect(x: -side * 0.5, y: -side * 0.5, width: side, height: side)
            local.fill(Path(rect), with: .color(particle.color))
            local.fill(Path(CGRect(x: -side * 0.3, y: -side * 0.35, width: side * 0.6, height: side * 0.22)),
                       with: .color(.white.opacity(0.55)))
        }
    }

    /// Faceted glowing hexagonal force-field / arcane tile.
    private static func drawHex(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let alpha = min(1, age / 0.16) * (progress < 0.74 ? 1 : (1 - progress) / 0.26)
        guard alpha > 0.004 else { return }
        local.opacity = alpha
        local.rotate(by: .radians(particle.spin * age + particle.phase))
        var hex = Path()
        for corner in 0..<6 {
            let a = Double(corner) * .pi / 3 - .pi / 6
            let pt = CGPoint(x: cos(a) * side, y: sin(a) * side)
            if corner == 0 { hex.move(to: pt) } else { hex.addLine(to: pt) }
        }
        hex.closeSubpath()
        local.fill(hex, with: .color(particle.color.opacity(0.24)))
        local.stroke(hex, with: .color(particle.color.opacity(0.92)), lineWidth: max(1.2, side * 0.09))
        local.stroke(hex, with: .color(.white.opacity(0.55)), lineWidth: max(0.6, side * 0.035))
    }

    // MARK: Element-Formed Text Particles (Style A)

    private static func drawTextParticle(_ particle: EffectScript.TextParticle, at time: TimeInterval, in context: GraphicsContext) {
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
                context.stroke(tail, with: .color(particle.color.opacity(alpha * 0.6)),
                               style: StrokeStyle(lineWidth: side * 0.72, lineCap: .round))
            }
            let glowRadius = side * 1.65
            let coreColor = age < 0.22 ? Color.white : particle.color
            context.fill(
                circle(pos, glowRadius),
                with: .radialGradient(
                    Gradient(colors: [coreColor.opacity(alpha), particle.color.opacity(alpha * 0.40), particle.color.opacity(0)]),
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
            local.fill(Path(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height)), with: .color(particle.color))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.28, y: -height * 0.34, width: side * 0.22, height: height * 0.30)),
                       with: .color(.white.opacity(0.45)))

        case .heart:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let beat = 1 + 0.07 * sin(time * 5 + particle.phase)
            local.scaleBy(x: beat, y: beat)
            let heart = heartPath(side * 1.15)
            local.fill(heart, with: .color(particle.color))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.32, y: -side * 0.28, width: side * 0.20, height: side * 0.13)),
                       with: .color(.white.opacity(0.42)))

        case .confetti:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            let flip = max(0.22, abs(cos(time * 6 + particle.phase)))
            local.scaleBy(x: 1, y: flip)
            local.fill(Path(CGRect(x: -side * 0.6, y: -side * 0.4, width: side * 1.2, height: side * 0.8)), with: .color(particle.color))

        case .petal:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * 0.35 * age + particle.phase))
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: -side * 0.72))
            petal.addQuadCurve(to: CGPoint(x: 0, y: side * 0.72), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            petal.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.72), control: CGPoint(x: -side * 0.75, y: -side * 0.1))
            local.fill(petal, with: .color(particle.color))

        case .leaf:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            local.rotate(by: .radians(particle.spin * 0.4 * age + particle.phase))
            var leaf = Path()
            leaf.move(to: CGPoint(x: 0, y: -side * 0.95))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: side * 0.95), control: CGPoint(x: side * 0.75, y: -side * 0.1))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: -side * 0.95), control: CGPoint(x: -side * 0.75, y: side * 0.1))
            local.fill(leaf, with: .color(particle.color))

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
                armContext.stroke(bar, with: .color(particle.color), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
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
            local.fill(star, with: .color(particle.color))
            local.fill(circle(.zero, side * 0.2), with: .color(.white.opacity(0.9)))

        case .bubble:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let radius = side * 0.85
            let ball = circle(.zero, radius)
            local.fill(ball, with: .color(particle.color.opacity(0.16)))
            local.stroke(ball, with: .color(particle.color.opacity(0.75)), lineWidth: 1)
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
                wings.fill(wing, with: .color(particle.color))
            }

        case .drop:
            var drop = Path()
            drop.move(to: CGPoint(x: pos.x, y: pos.y - side * 1.5))
            drop.addLine(to: CGPoint(x: pos.x, y: pos.y + side * 1.5))
            context.stroke(drop, with: .color(particle.color.opacity(alpha)), style: StrokeStyle(lineWidth: side * 0.85, lineCap: .round))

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
            local.fill(diamond, with: .color(particle.color.opacity(0.88)))
            local.stroke(diamond, with: .color(.white.opacity(0.75)), lineWidth: 0.8)

        case .pixel:
            var local = context
            local.translateBy(x: pos.x, y: pos.y)
            local.opacity = alpha
            let rect = CGRect(x: -side * 0.62, y: -side * 0.62, width: side * 1.24, height: side * 1.24)
            local.fill(Path(rect), with: .color(particle.color))
            local.fill(Path(CGRect(x: -side * 0.3, y: -side * 0.3, width: side * 0.6, height: side * 0.32)),
                       with: .color(.white.opacity(0.45)))

        case .ember:
            let glowRadius = side * 1.8
            context.fill(
                circle(pos, glowRadius),
                with: .radialGradient(
                    Gradient(colors: [Color.white.opacity(alpha * 0.9), particle.color.opacity(alpha * 0.55), particle.color.opacity(0)]),
                    center: pos, startRadius: 0, endRadius: glowRadius
                )
            )
            var flame = Path()
            flame.move(to: CGPoint(x: pos.x, y: pos.y - side * 1.15))
            flame.addQuadCurve(to: CGPoint(x: pos.x, y: pos.y + side * 0.85), control: CGPoint(x: pos.x + side * 0.72, y: pos.y + side * 0.15))
            flame.addQuadCurve(to: CGPoint(x: pos.x, y: pos.y - side * 1.15), control: CGPoint(x: pos.x - side * 0.72, y: pos.y + side * 0.15))
            context.fill(flame, with: .color(particle.color.opacity(alpha)))

        case .wisp:
            let radius = side * 1.55
            context.fill(
                circle(pos, radius),
                with: .radialGradient(
                    Gradient(colors: [particle.color.opacity(alpha * 0.78), particle.color.opacity(alpha * 0.28), particle.color.opacity(0)]),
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
            local.fill(disc, with: .color(particle.color))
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
            local.stroke(path, with: .color(particle.color), style: StrokeStyle(lineWidth: max(1.3, side * 0.34), lineCap: .round, lineJoin: .round))
        }
    }
}
