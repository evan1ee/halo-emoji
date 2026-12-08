import SwiftUI

/// Draws one frame of a script into a `Canvas` (the engine's visual renderer). Stateless: a frame is a pure function of
/// the script and the time since the show started, so the picture can't drift from the sound and haptics, which were
/// scheduled from the same script at the same moment. Layers, back to front: the veil and screen flashes, smoke and glows,
/// added light (sparks, comets, burst flashes), then paper, emoji, balloons, snow and stars.
///
/// Express effects add drawn shapes so effects have their own look rather than emoji on a path: hearts with a glow, soap
/// bubbles that pop, butterflies that flap, rain streaks, shock rings, comic bursts, lightning, sun rays and aurora curtains.
enum EffectRenderer {
    static func draw(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext, size: CGSize) {
        let screen = Path(CGRect(origin: .zero, size: size))
        if script.backdrop > 0, script.duration > 0 {
            let fadeIn = min(1, time / 0.35), fadeOut = min(1, max(0, script.duration - time) / 0.6)
            context.fill(screen, with: .color(script.backdropColor.opacity(script.backdrop * min(fadeIn, fadeOut))))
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
        for particle in script.back { drawBack(particle, at: time, in: scene, width: size.width) }
        var light = scene
        light.blendMode = .plusLighter
        for (index, particle) in script.light.enumerated() { drawLight(particle, index: index, at: time, in: light) }
        let glyphs = script.glyphs.map { scene.resolve(Text($0).font(.system(size: 64))) }
        for particle in script.front { drawFront(particle, glyphs: glyphs, at: time, in: scene) }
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

    private static func drawBack(_ particle: EffectScript.Particle, at time: TimeInterval, in context: GraphicsContext, width: Double) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let center = particle.position(at: age)
        switch particle.kind {
        case .ray: return drawRays(particle, age: age, progress: progress, center: center, in: context)
        case .ribbon: return drawRibbon(particle, age: age, progress: progress, width: width, in: context)
        case .beam: return drawBeam(particle, age: age, progress: progress, origin: center, in: context)
        case .arc: return drawArc(particle, age: age, progress: progress, center: center, in: context)
        default: break
        }
        let radius: Double, alpha: Double
        if particle.kind == .glow {
            radius = particle.size * (0.8 + 0.2 * progress)
            alpha = 0.55 * pow(sin(progress * .pi), 0.8)
        } else {
            radius = particle.size * (0.4 + 1.2 * progress)
            alpha = 0.3 * (1 - progress) * min(1, age / 0.1)
        }
        context.fill(circle(center, radius),
                     with: .radialGradient(Gradient(colors: [particle.color.opacity(alpha), particle.color.opacity(0)]),
                                           center: center, startRadius: 0, endRadius: radius))
    }

    // MARK: Light

    private static func drawLight(_ particle: EffectScript.Particle, index: Int, at time: TimeInterval, in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let head = particle.position(at: age)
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
        if particle.twinkle, progress > 0.4 {
            let tick = UInt32(truncatingIfNeeded: Int(time * 22))
            let hash = (UInt32(truncatingIfNeeded: index) &* 0x9E37_79B1) ^ (tick &* 0x85EB_CA77)
            if (hash >> 7) & 3 == 0 { alpha *= 0.12 }
        }
        let hot = age < 0.07
        let color = hot ? Color.white : particle.color
        if particle.trail > 0 {
            let tail = particle.position(at: max(0, age - particle.trail))
            let middle = particle.position(at: max(0, age - particle.trail * 0.4))
            var far = Path(); far.move(to: tail); far.addLine(to: middle)
            var near = Path(); near.move(to: middle); near.addLine(to: head)
            context.stroke(far, with: .color(particle.color.opacity(alpha * 0.28)),
                           style: StrokeStyle(lineWidth: particle.size * 1.1, lineCap: .round))
            context.stroke(near, with: .color(particle.color.opacity(alpha * 0.65)),
                           style: StrokeStyle(lineWidth: particle.size * 1.5, lineCap: .round))
        }
        context.fill(circle(head, particle.size * (hot ? 1.7 : 1)), with: .color(color.opacity(alpha)))
        if particle.kind == .comet {
            context.fill(circle(head, particle.size * 3.4), with: .color(particle.color.opacity(alpha * 0.22)))
        }
    }

    // MARK: Front

    private static func drawFront(_ particle: EffectScript.Particle, glyphs: [GraphicsContext.ResolvedText], at time: TimeInterval,
                                  in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let point = particle.position(at: age)
        var local = context
        local.translateBy(x: point.x, y: point.y)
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
            if particle.spin != 0 { local.rotate(by: .radians(particle.spin * age + particle.phase)) }
            local.scaleBy(x: scale, y: scale)
            local.draw(glyphs[min(Int(particle.trail), glyphs.count - 1)], at: .zero)
        case .balloon:
            local.rotate(by: .radians(0.12 * sin(particle.swayRate * age + particle.phase)))
            local.opacity = min(1, age / 0.15)
            let height = side * 1.2
            var string = Path()
            string.move(to: CGPoint(x: 0, y: height / 2))
            string.addCurve(to: CGPoint(x: 0, y: height / 2 + side * 1.1), control1: CGPoint(x: side * 0.18, y: height / 2 + side * 0.35),
                            control2: CGPoint(x: -side * 0.18, y: height / 2 + side * 0.75))
            local.stroke(string, with: .color(Color(white: 0.55).opacity(0.7)), lineWidth: 1)
            var knot = Path()
            knot.move(to: CGPoint(x: 0, y: height / 2 - 1))
            knot.addLine(to: CGPoint(x: -side * 0.07, y: height / 2 + side * 0.08))
            knot.addLine(to: CGPoint(x: side * 0.07, y: height / 2 + side * 0.08))
            knot.closeSubpath()
            local.fill(knot, with: .color(particle.color))
            local.fill(Path(ellipseIn: CGRect(x: -side / 2, y: -height / 2, width: side, height: height)), with: .color(particle.color))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.3, y: -height * 0.36, width: side * 0.22, height: height * 0.3)),
                       with: .color(.white.opacity(0.4)))
        case .flake:
            local.opacity = min(1, age / 0.4) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
            if particle.twinkle {
                // Crystalline 6-arm snowflake for foreground depth layer.
                local.rotate(by: .radians(particle.spin * age + particle.phase))
                var crystal = Path()
                for arm in 0..<6 {
                    let angle = Double(arm) * .pi / 3
                    let tip = CGPoint(x: cos(angle) * side, y: sin(angle) * side)
                    crystal.move(to: .zero)
                    crystal.addLine(to: tip)
                    let mid = CGPoint(x: cos(angle) * side * 0.58, y: sin(angle) * side * 0.58)
                    let branchLen = side * 0.32
                    for branchSide in [-1.0, 1.0] {
                        let bAngle = angle + branchSide * 0.62
                        crystal.move(to: mid)
                        crystal.addLine(to: CGPoint(x: mid.x + cos(bAngle) * branchLen, y: mid.y + sin(bAngle) * branchLen))
                    }
                }
                local.stroke(crystal, with: .color(particle.color.opacity(0.95)),
                             style: StrokeStyle(lineWidth: max(0.9, side * 0.14), lineCap: .round))
                local.fill(circle(.zero, side * 0.18), with: .color(.white.opacity(0.9)))
            } else {
                let flake = circle(.zero, side)
                local.fill(flake, with: .color(particle.color.opacity(0.92)))
                // A faint rim keeps white snow visible on a white timeline.
                local.stroke(flake, with: .color(Color(red: 0.5, green: 0.62, blue: 0.82).opacity(0.55)), lineWidth: 0.8)
            }
        case .star:
            let swell = sin(progress * .pi)
            local.opacity = swell
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: 0.4 + 0.6 * swell, y: 0.4 + 0.6 * swell)
            var star = Path()
            for corner in 0..<8 {
                let angle = Double(corner) * .pi / 4 - .pi / 2
                let reach = corner % 2 == 0 ? side : side * 0.28
                let vertex = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                if corner == 0 { star.move(to: vertex) } else { star.addLine(to: vertex) }
            }
            star.closeSubpath()
            local.fill(star, with: .color(particle.color))
            local.fill(circle(.zero, side * 0.16), with: .color(.white.opacity(0.9)))
        case .heart: drawHeart(particle, age: age, progress: progress, in: local)
        case .bubble: drawBubble(particle, progress: progress, in: local)
        case .butterfly: drawButterfly(particle, age: age, progress: progress, in: local)
        case .shard: drawShard(particle, age: age, progress: progress, in: local)
        case .flame: drawFlame(particle, age: age, progress: progress, in: local)
        case .note: drawNote(particle, age: age, progress: progress, in: local)
        case .ring:
            let eased = 1 - pow(1 - progress, 3)
            let radius = side * (0.15 + 0.85 * eased)
            if particle.flip > 0 { local.scaleBy(x: 1, y: particle.flip) }
            local.stroke(circle(.zero, radius), with: .color(particle.color.opacity(0.85 * (1 - progress))),
                         lineWidth: max(1, side * 0.05 * (1 - progress) + 1))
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
            let turn = cos(particle.flip * age * 2 * .pi + particle.phase)
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: 1, y: max(abs(turn), 0.12))
            // Petals (shape 3) fade in where they appear; paper bursts out of a cannon or popper at full strength.
            let fadeIn = Int(particle.trail) >= 3 ? min(1, age / 0.4) : 1
            local.opacity = fadeIn * (progress < 0.75 ? 1 : (1 - progress) / 0.25) * (turn < 0 ? 0.7 : 1)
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
                var leaf = Path()
                leaf.move(to: CGPoint(x: 0, y: -side))
                leaf.addQuadCurve(to: CGPoint(x: 0, y: side), control: CGPoint(x: side * 0.8, y: -side * 0.1))
                leaf.addQuadCurve(to: CGPoint(x: 0, y: -side), control: CGPoint(x: -side * 0.8, y: side * 0.1))
                local.fill(leaf, with: .color(particle.color))
                var rib = Path()
                rib.move(to: CGPoint(x: 0, y: -side * 0.85))
                rib.addLine(to: CGPoint(x: 0, y: side * 1.25))
                local.stroke(rib, with: .color(.black.opacity(0.22)), lineWidth: max(0.6, side * 0.08))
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
                local.fill(disc, with: .color(particle.color))
                local.stroke(disc, with: .color(.white.opacity(0.65)), lineWidth: max(0.8, side * 0.12))
                local.fill(circle(CGPoint(x: -side * 0.2, y: -side * 0.2), side * 0.22), with: .color(.white.opacity(0.55)))
                return
            case 7:
                // Fluttering banknote / envelope rectangle with crisp inner border.
                let rect = CGRect(x: -side * 1.1, y: -side * 0.62, width: side * 2.2, height: side * 1.24)
                local.fill(Path(roundedRect: rect, cornerRadius: side * 0.14), with: .color(particle.color))
                local.stroke(Path(roundedRect: rect.insetBy(dx: side * 0.18, dy: side * 0.16), cornerRadius: side * 0.06),
                             with: .color(.white.opacity(0.55)), lineWidth: max(0.7, side * 0.08))
                return
            default: shape = Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5))
            }
            local.fill(shape, with: .color(particle.color))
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

    /// A soap bubble: a thin tinted rim, a faint fill and a highlight; it pops (swells and vanishes) at the end.
    private static func drawBubble(_ particle: EffectScript.Particle, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let popping = max(0, progress - 0.9) / 0.1
        local.opacity = min(1, progress / 0.08) * (1 - popping)
        local.scaleBy(x: 1 + popping * 0.5, y: 1 + popping * 0.5)
        let ball = circle(.zero, side)
        local.fill(ball, with: .color(particle.color.opacity(0.1)))
        local.stroke(ball, with: .color(particle.color.opacity(0.65)), lineWidth: max(1, side * 0.07))
        local.fill(Path(ellipseIn: CGRect(x: -side * 0.55, y: -side * 0.6, width: side * 0.4, height: side * 0.26)),
                   with: .color(.white.opacity(0.75)))
    }

    /// A butterfly seen from above: four wings that flap (narrowing and widening) around a dark body, facing where it flies.
    private static func drawButterfly(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.3) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        local.rotate(by: .radians(particle.spin * sin(particle.swayRate * age + particle.phase)))
        let flap = 0.22 + 0.78 * abs(sin(particle.flip * .pi * age + particle.phase))
        var wings = local
        wings.scaleBy(x: flap, y: 1)
        let edge = Color.black.opacity(0.3)
        for direction in [-1.0, 1.0] {
            let upper = Path(ellipseIn: CGRect(x: direction < 0 ? -side * 1.05 : side * 0.05, y: -side * 0.85, width: side, height: side * 0.85))
            let lower = Path(ellipseIn: CGRect(x: direction < 0 ? -side * 0.8 : side * 0.08, y: -side * 0.05, width: side * 0.72, height: side * 0.7))
            wings.fill(upper, with: .color(particle.color))
            wings.stroke(upper, with: .color(edge), lineWidth: 1)
            wings.fill(lower, with: .color(particle.color.opacity(0.85)))
            wings.stroke(lower, with: .color(edge), lineWidth: 1)
            wings.fill(circle(CGPoint(x: direction * side * 0.55, y: -side * 0.45), side * 0.14), with: .color(.white.opacity(0.6)))
        }
        local.fill(Path(roundedRect: CGRect(x: -side * 0.08, y: -side * 0.7, width: side * 0.16, height: side * 1.3), cornerRadius: side * 0.08),
                   with: .color(Color(white: 0.15)))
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
        context.fill(band, with: .linearGradient(Gradient(colors: [particle.color.opacity(0), particle.color.opacity(alpha),
                                                                   particle.color.opacity(alpha * 0.35), particle.color.opacity(0)]),
                                                 startPoint: CGPoint(x: 0, y: minimum), endPoint: CGPoint(x: 0, y: minimum + depth + wave * 2.8)))
    }

    /// A directional light cone (spotlight, tractor beam, prism ray, siren sweep).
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
        let p1 = CGPoint(x: origin.x + cos(angle - spread) * length, y: origin.y + sin(angle - spread) * length)
        let p2 = CGPoint(x: origin.x + cos(angle + spread) * length, y: origin.y + sin(angle + spread) * length)
        let tip = CGPoint(x: origin.x + cos(angle) * length, y: origin.y + sin(angle) * length)
        var cone = Path()
        cone.move(to: origin)
        cone.addLine(to: p1)
        cone.addLine(to: p2)
        cone.closeSubpath()
        context.fill(cone, with: .linearGradient(
            Gradient(colors: [particle.color.opacity(alpha), particle.color.opacity(alpha * 0.45), particle.color.opacity(0)]),
            startPoint: origin, endPoint: tip
        ))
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

    /// An organic rising flame teardrop with flickering outer tongue and hot bright core.
    private static func drawFlame(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let flicker = 0.88 + 0.16 * sin(age * 19 + particle.phase)
        let swell = min(1, age / 0.12) * (1 - progress * 0.45)
        local.opacity = min(1, age / 0.1) * (progress < 0.65 ? 1 : (1 - progress) / 0.35)
        local.rotate(by: .radians(0.14 * sin(age * 11 + particle.phase)))
        local.scaleBy(x: swell * (2 - flicker), y: swell * flicker)
        var tongue = Path()
        tongue.move(to: CGPoint(x: 0, y: -side * 1.2))
        tongue.addQuadCurve(to: CGPoint(x: 0, y: side * 0.75), control: CGPoint(x: side * 0.9, y: side * 0.25))
        tongue.addQuadCurve(to: CGPoint(x: 0, y: -side * 1.2), control: CGPoint(x: -side * 0.9, y: side * 0.25))
        local.fill(tongue, with: .linearGradient(
            Gradient(colors: [particle.color.opacity(0.95), Color(red: 1, green: 0.92, blue: 0.45)]),
            startPoint: CGPoint(x: 0, y: -side), endPoint: CGPoint(x: 0, y: side * 0.6)
        ))
        local.fill(circle(CGPoint(x: 0, y: side * 0.15), side * 0.28), with: .color(.white.opacity(0.75)))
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
