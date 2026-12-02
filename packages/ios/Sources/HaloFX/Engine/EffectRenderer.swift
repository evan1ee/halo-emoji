import SwiftUI

/// Draws one frame of a script into a `Canvas` (the engine's visual renderer, D158). Stateless: a frame is a pure function of
/// the script and the time since the show started, so the picture can't drift from the sound and haptics, which were
/// scheduled from the same script at the same moment. Layers, back to front: the veil and screen flashes, smoke and glows,
/// added light (sparks, comets, burst flashes), then paper, emoji, balloons, snow and stars.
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
        for particle in script.back { drawBack(particle, at: time, in: context) }
        var light = context
        light.blendMode = .plusLighter
        for (index, particle) in script.light.enumerated() { drawLight(particle, index: index, at: time, in: light) }
        let glyphs = script.glyphs.map { context.resolve(Text($0).font(.system(size: 64))) }
        for particle in script.front { drawFront(particle, glyphs: glyphs, at: time, in: context) }
    }

    private static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Back

    private static func drawBack(_ particle: EffectScript.Particle, at time: TimeInterval, in context: GraphicsContext) {
        let age = time - particle.delay
        guard age >= 0, age <= particle.life else { return }
        let progress = age / particle.life
        let center = particle.position(at: age)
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
            let flake = circle(.zero, side)
            local.fill(flake, with: .color(particle.color.opacity(0.92)))
            // A faint rim keeps white snow visible on a white timeline.
            local.stroke(flake, with: .color(Color(red: 0.5, green: 0.62, blue: 0.82).opacity(0.55)), lineWidth: 0.8)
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
        default:
            let turn = cos(particle.flip * age * 2 * .pi + particle.phase)
            local.rotate(by: .radians(particle.spin * age + particle.phase))
            local.scaleBy(x: 1, y: max(abs(turn), 0.12))
            // Petals (shape 3) fade in where they appear; paper bursts out of a cannon or popper at full strength.
            let fadeIn = Int(particle.trail) == 3 ? min(1, age / 0.4) : 1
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
            default: shape = Path(CGRect(x: -side / 2, y: -side * 0.75, width: side, height: side * 1.5))
            }
            local.fill(shape, with: .color(particle.color))
        }
    }
}
