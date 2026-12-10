import SwiftUI
import HaloFXCore

/// The front layer's drawn figures (express shapes): hearts, emblems, bubbles, winged silhouettes, shards, flames, notes,
/// orbs, pixels, hex tiles, emoji glyphs, rings, rain streaks and comic bursts.
extension EffectRenderer {
    /// An emoji or lettering glyph that pops in with a little overshoot, swells on its beats and fades over its last 30 %.
    static func drawGlyph(_ particle: EffectScript.Particle, age: Double, progress: Double, glyphs: [GraphicsContext.ResolvedText],
                          in context: GraphicsContext) {
        var local = context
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
    }

    /// An expanding shock ring, optionally foreshortened (`flip`).
    static func drawRing(_ particle: EffectScript.Particle, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let eased = 1 - pow(1 - progress, 3)
        let radius = side * (0.15 + 0.85 * eased)
        if particle.flip > 0 { local.scaleBy(x: 1, y: particle.flip) }
        let ringPath = circle(.zero, radius)
        let lineW = max(1, side * 0.048 * (1 - progress) + 1)
        local.stroke(ringPath, with: .color(particle.color.swiftUI.opacity(0.32 * (1 - progress))), lineWidth: lineW * 2.6)
        local.stroke(ringPath, with: .color(particle.color.swiftUI.opacity(0.9 * (1 - progress))), lineWidth: lineW)
        local.stroke(ringPath, with: .color(.white.opacity(0.45 * (1 - progress))), lineWidth: max(0.6, lineW * 0.35))
    }

    /// A rain streak from the particle's position `trail` seconds ago to `head`.
    static func drawDrop(_ particle: EffectScript.Particle, age: Double, progress: Double, head point: CGPoint, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let tail = particle.position(at: max(0, age - particle.trail))
        var streak = Path()
        streak.move(to: CGPoint(x: tail.x - point.x, y: tail.y - point.y))
        streak.addLine(to: .zero)
        local.opacity = min(1, age / 0.1) * (progress < 0.85 ? 1 : (1 - progress) / 0.15)
        local.stroke(streak, with: .color(particle.color.swiftUI), style: StrokeStyle(lineWidth: side, lineCap: .round))
    }

    /// A jagged comic burst that pops in and spins.
    static func drawBurst(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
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
        local.fill(burst, with: .color(particle.color.swiftUI))
        local.stroke(burst, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: max(1.5, side * 0.03), lineJoin: .round))
    }

    /// A heart `size` wide, its point down, centred on the origin.
    package static func heartPath(_ size: Double) -> Path {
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
    static func drawHeart(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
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
                       with: .radialGradient(Gradient(colors: [particle.color.swiftUI.opacity(0.45), particle.color.swiftUI.opacity(0)]),
                                             center: .zero, startRadius: side * 0.2, endRadius: side * 1.1))
        }
        let heart = heartPath(side)
        local.fill(heart, with: .linearGradient(Gradient(colors: [particle.color.swiftUI.opacity(0.85), particle.color.swiftUI]),
                                                startPoint: CGPoint(x: 0, y: -side / 2), endPoint: CGPoint(x: 0, y: side / 2)))
        local.fill(Path(ellipseIn: CGRect(x: -side * 0.34, y: -side * 0.3, width: side * 0.2, height: side * 0.13)),
                   with: .color(.white.opacity(0.45)))
    }

    /// A drawn symbol (`EffectEmblem`): pops in with a little overshoot (unless it continues one already on screen), pulses
    /// on its beats, sways by `spin`, tumbles at `flip` turns per second like a falling coin, and fades out over its last
    /// quarter. Each part is shaded from the particle's colour by its role, the base parts lit from above, so one geometry
    /// takes any palette; `foil` sweeps a specular glint across the silhouette, `twinkle` adds a halo behind.
    static func drawEmblem(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let late = min(1, age / 0.32) - 1
        var scale = EffectEmblem.isSettled(trail: particle.trail) ? 1 : max(0.01, 1 + 2 * late * late * late + 1.1 * late * late)
        for beat in particle.beats {
            let since = age - beat
            if since >= 0, since < 0.26 { scale *= 1 + 0.22 * sin(since / 0.26 * .pi) }
        }
        local.opacity = progress < 0.75 ? 1 : (1 - progress) / 0.25
        local.rotate(by: .radians(particle.spin * sin(particle.swayRate * age + particle.phase)))
        // A tumble foreshortens the emblem and shows its darker back on the far half of each turn.
        let tumble = particle.flip == 0 ? 1 : cos(2 * .pi * particle.flip * age + particle.phase)
        local.scaleBy(x: scale * max(abs(tumble), 0.06), y: scale)
        let side = particle.size
        let base = particle.color
        let color = tumble < 0 ? EffectColor(red: base.red * 0.72, green: base.green * 0.72, blue: base.blue * 0.72, opacity: base.opacity) : base
        if particle.twinkle {
            local.fill(circle(.zero, side * 0.85),
                       with: .radialGradient(Gradient(colors: [color.swiftUI.opacity(0.5), color.swiftUI.opacity(0)]),
                                             center: .zero, startRadius: side * 0.1, endRadius: side * 0.85))
        }
        func mix(_ target: Double, _ amount: Double) -> Color {
            Color(red: color.red + (target - color.red) * amount, green: color.green + (target - color.green) * amount,
                  blue: color.blue + (target - color.blue) * amount)
        }
        let shapes = EffectEmblem(trail: particle.trail).shapes.map { (role: $0.role, path: emblemPath($0.commands, side: side)) }
        var silhouette = Path()
        for shape in shapes where shape.role == .base || shape.role == .shade { silhouette.addPath(shape.path) }
        drawEmblemSetting(silhouette, color: color, side: side, in: local)
        for shape in shapes {
            switch shape.role {
            case .base:
                // Volume: lit from the upper left, falling off to the lower right.
                local.fill(shape.path, with: .radialGradient(
                    Gradient(stops: [.init(color: mix(1, 0.45), location: 0), .init(color: color.swiftUI, location: 0.5),
                                     .init(color: mix(0, 0.18), location: 1)]),
                    center: CGPoint(x: -side * 0.22, y: -side * 0.28), startRadius: 0, endRadius: side * 1.1))
            case .shade: local.fill(shape.path, with: .color(mix(0, 0.38)))
            case .light: local.fill(shape.path, with: .color(mix(1, 0.6)))
            case .ink: local.fill(shape.path, with: .color(Color(red: 40 / 255, green: 26 / 255, blue: 20 / 255)))
            case let .accent(accent): local.fill(shape.path, with: .color(accent.swiftUI))
            }
        }
        drawEmblemLighting(silhouette, side: side, in: local)
        if particle.material == .foil {
            // A bright band crossing the silhouette diagonally once per 1.4 s, starting just after the pop-in.
            let sweep = ((age - 0.25) / 1.4).truncatingRemainder(dividingBy: 1)
            guard age > 0.25 else { return }
            var glint = local
            glint.clip(to: silhouette)
            let center = -side * 0.9 + sweep * side * 1.8
            glint.fill(Path(CGRect(x: -side, y: -side, width: side * 2, height: side * 2)), with: .linearGradient(
                Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.75), location: 0.5),
                                 .init(color: .white.opacity(0), location: 1)]),
                startPoint: CGPoint(x: center - side * 0.16, y: center - side * 0.16 - side * 0.3),
                endPoint: CGPoint(x: center + side * 0.16, y: center + side * 0.16 - side * 0.3)))
        }
    }

    /// An emblem in its scene (capability C1): a soft shadow under it and a little of its colour cast as light around it,
    /// so it sits in the light instead of floating on top of it.
    static func drawEmblemSetting(_ silhouette: Path, color: EffectColor, side: Double, in context: GraphicsContext) {
        var glow = context
        glow.blendMode = .plusLighter
        glow.fill(circle(.zero, side * 1.05), with: .radialGradient(
            Gradient(colors: [color.swiftUI.opacity(0.28), color.swiftUI.opacity(0)]),
            center: .zero, startRadius: side * 0.2, endRadius: side * 1.05))
        context.drawLayer { shadow in
            shadow.addFilter(.blur(radius: side * 0.06))
            shadow.translateBy(x: side * 0.03, y: side * 0.07)
            shadow.fill(silhouette, with: .color(.black.opacity(0.4)))
        }
    }

    /// Light on an emblem's form (capability C1), from the upper left: edges darkened inward (occlusion), a rim of light
    /// along the lit edge and a soft specular highlight. All clipped to the silhouette.
    static func drawEmblemLighting(_ silhouette: Path, side: Double, in context: GraphicsContext) {
        var inside = context
        inside.clip(to: silhouette)
        inside.drawLayer { edge in
            edge.addFilter(.blur(radius: side * 0.05))
            edge.stroke(silhouette, with: .color(.black.opacity(0.18)), lineWidth: side * 0.08)
        }
        // The rim: the part of the silhouette that a copy shifted away from the light does not cover.
        inside.drawLayer { rim in
            rim.addFilter(.blur(radius: side * 0.012))
            rim.clip(to: silhouette.offsetBy(dx: side * 0.035, dy: side * 0.045), options: .inverse)
            rim.fill(silhouette, with: .color(.white.opacity(0.7)))
        }
        inside.drawLayer { spec in
            spec.addFilter(.blur(radius: side * 0.04))
            spec.translateBy(x: -side * 0.24, y: -side * 0.27)
            spec.rotate(by: .radians(-0.55))
            spec.fill(Path(ellipseIn: CGRect(x: -side * 0.19, y: -side * 0.1, width: side * 0.38, height: side * 0.2)),
                      with: .color(.white.opacity(0.5)))
        }
    }

    static func emblemPath(_ commands: [EffectEmblem.Command], side: Double) -> Path {
        var path = Path()
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * side, y: y * side) }
        for command in commands {
            switch command {
            case let .move(x, y): path.move(to: point(x, y))
            case let .line(x, y): path.addLine(to: point(x, y))
            case let .quad(cx, cy, x, y): path.addQuadCurve(to: point(x, y), control: point(cx, cy))
            case let .cubic(ax, ay, bx, by, x, y): path.addCurve(to: point(x, y), control1: point(ax, ay), control2: point(bx, by))
            case .close: path.closeSubpath()
            }
        }
        return path
    }

    /// A soap bubble: iridescent rim, luminous inner sheen, twin specular highlights, and delicate pop droplets.
    static func drawBubble(_ particle: EffectScript.Particle, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let popping = max(0, progress - 0.88) / 0.12
        local.opacity = min(1, progress / 0.08) * (1 - popping * 0.92)
        local.scaleBy(x: 1 + popping * 0.45, y: 1 + popping * 0.45)
        let ball = circle(.zero, side)
        local.fill(ball, with: .radialGradient(
            Gradient(colors: [particle.color.swiftUI.opacity(0.04), particle.color.swiftUI.opacity(0.14), particle.color.swiftUI.opacity(0.32)]),
            center: CGPoint(x: -side * 0.2, y: -side * 0.2), startRadius: 0, endRadius: side
        ))
        local.stroke(ball, with: .color(particle.color.swiftUI.opacity(0.75)), lineWidth: max(1, side * 0.075))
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
    static func drawButterfly(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.25) * (progress < 0.8 ? 1 : (1 - progress) / 0.2)
        if !particle.orientToPath {
            local.rotate(by: .radians(particle.spin * sin(particle.swayRate * age + particle.phase)))
        }
        switch EffectShapeVariants.variant(particle.trail, fallback: EffectShapeVariants.Butterfly.butterfly) {
        case .bat:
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
            local.fill(bat, with: .color(particle.color.swiftUI))
            local.stroke(bat, with: .color(Color(red: 1, green: 0.62, blue: 0.2).opacity(0.45)), lineWidth: 0.9)
            return
        case .phoenix:
            // Luminous curved phoenix feather plume.
            let sway = sin(age * 6 + particle.phase) * side * 0.16
            var feather = Path()
            feather.move(to: CGPoint(x: 0, y: -side * 1.35))
            feather.addQuadCurve(to: CGPoint(x: sway, y: side * 1.25), control: CGPoint(x: side * 0.72, y: -side * 0.1))
            feather.addQuadCurve(to: CGPoint(x: 0, y: -side * 1.35), control: CGPoint(x: -side * 0.52, y: side * 0.2))
            local.fill(feather, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.95), particle.color.swiftUI, Color(red: 1, green: 0.22, blue: 0.08).opacity(0.8)]),
                startPoint: CGPoint(x: 0, y: -side * 1.3), endPoint: CGPoint(x: 0, y: side * 1.2)
            ))
            var quill = Path()
            quill.move(to: CGPoint(x: 0, y: -side * 1.15))
            quill.addQuadCurve(to: CGPoint(x: sway, y: side * 1.35), control: CGPoint(x: side * 0.1, y: 0))
            local.stroke(quill, with: .color(.white.opacity(0.7)), lineWidth: max(0.9, side * 0.08))
            return
        case .seed:
            // Delicate dandelion parachute seed (pappus filaments + slender stalk + achene).
            var pappus = Path()
            for filament in 0..<7 {
                let angle = -.pi * 0.85 + Double(filament) / 6.0 * (.pi * 0.7)
                pappus.move(to: CGPoint(x: 0, y: -side * 0.25))
                pappus.addLine(to: CGPoint(x: cos(angle) * side * 0.95, y: -side * 0.25 + sin(angle) * side * 0.85))
            }
            pappus.move(to: CGPoint(x: 0, y: -side * 0.25))
            pappus.addLine(to: CGPoint(x: 0, y: side * 0.82))
            local.stroke(pappus, with: .color(particle.color.swiftUI.opacity(0.88)),
                         style: StrokeStyle(lineWidth: max(0.8, side * 0.08), lineCap: .round))
            local.fill(Path(ellipseIn: CGRect(x: -side * 0.12, y: side * 0.7, width: side * 0.24, height: side * 0.36)),
                       with: .color(Color(red: 0.96, green: 0.86, blue: 0.62)))
            local.fill(circle(CGPoint(x: 0, y: -side * 0.55), side * 0.42),
                       with: .radialGradient(Gradient(colors: [.white.opacity(0.45), .white.opacity(0)]),
                                             center: CGPoint(x: 0, y: -side * 0.55), startRadius: 0, endRadius: side * 0.42))
            return
        case .butterfly:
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
                    Gradient(colors: [particle.color.swiftUI, particle.color.swiftUI.opacity(0.76)]),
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
                wings.fill(hindwing, with: .color(particle.color.swiftUI.opacity(0.84)))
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

    /// A faceted crystalline diamond shard with specular highlight and subtle twinkle.
    static func drawShard(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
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
            Gradient(colors: [.white.opacity(0.9), particle.color.swiftUI, particle.color.swiftUI.opacity(0.65)]),
            startPoint: CGPoint(x: 0, y: -side), endPoint: CGPoint(x: 0, y: side)
        ))
        local.stroke(diamond, with: .color(.white.opacity(0.75)), lineWidth: max(0.7, side * 0.08))
    }

    /// An organic asymmetric swaying flame tongue with heat aura and slender incandescent core.
    static func drawFlame(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let flicker = 0.86 + 0.18 * sin(age * 19 + particle.phase)
        let swell = min(1, age / 0.12) * (1 - progress * 0.42)
        local.opacity = min(1, age / 0.1) * (progress < 0.65 ? 1 : (1 - progress) / 0.35)
        local.scaleBy(x: swell * (1.88 - 0.88 * flicker), y: swell * flicker)
        // Feathered radiant heat aura around the base.
        let auraR = side * 1.25
        local.fill(circle(CGPoint(x: 0, y: side * 0.22), auraR), with: .radialGradient(
            Gradient(colors: [particle.color.swiftUI.opacity(0.32), particle.color.swiftUI.opacity(0)]),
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
                .init(color: particle.color.swiftUI.opacity(0.92), location: 0.0),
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
    static func drawNote(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.18) * (progress < 0.75 ? 1 : (1 - progress) / 0.25)
        local.rotate(by: .radians(0.18 * sin(particle.swayRate * age + particle.phase)))
        let head = Path(ellipseIn: CGRect(x: -side * 0.45, y: side * 0.1, width: side * 0.62, height: side * 0.44))
        local.fill(head, with: .color(particle.color.swiftUI))
        var stem = Path()
        stem.move(to: CGPoint(x: side * 0.12, y: side * 0.28))
        stem.addLine(to: CGPoint(x: side * 0.12, y: -side * 0.78))
        stem.addQuadCurve(to: CGPoint(x: side * 0.56, y: -side * 0.22), control: CGPoint(x: side * 0.62, y: -side * 0.62))
        local.stroke(stem, with: .color(particle.color.swiftUI), style: StrokeStyle(lineWidth: max(1.4, side * 0.13), lineCap: .round, lineJoin: .round))
    }

    /// Volumetric 3D spheres & celestial props (`trail`: 0 moon, 1 boba pearl, 2 black hole, 3 eclipse disc, 4 disco ball, 5 sky lantern, 6 sun core).
    static func drawOrb(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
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
        switch EffectShapeVariants.variant(particle.trail, fallback: EffectShapeVariants.Orb.moon) {
        case .bobaPearl:
            // Glossy dark boba tapioca pearl.
            let ball = circle(.zero, r)
            local.fill(ball, with: .radialGradient(
                Gradient(colors: [Color(red: 0.38, green: 0.22, blue: 0.12), Color(red: 0.14, green: 0.07, blue: 0.04), Color(red: 0.06, green: 0.03, blue: 0.02)]),
                center: CGPoint(x: -r * 0.28, y: -r * 0.28), startRadius: 0, endRadius: r
            ))
            local.fill(Path(ellipseIn: CGRect(x: -r * 0.45, y: -r * 0.52, width: r * 0.38, height: r * 0.24)),
                       with: .color(.white.opacity(0.62)))
        case .blackHole:
            // Black hole event horizon with glowing relativistic photon ring.
            local.fill(circle(.zero, r * 2.1), with: .radialGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0.95), particle.color.swiftUI.opacity(0.35), particle.color.swiftUI.opacity(0)]),
                center: .zero, startRadius: r * 0.72, endRadius: r * 2.1
            ))
            local.fill(circle(.zero, r * 0.92), with: .color(.black))
            local.stroke(circle(.zero, r * 0.98), with: .color(.white.opacity(0.85)), lineWidth: max(1.5, r * 0.07))
            local.stroke(circle(.zero, r * 1.15), with: .color(particle.color.swiftUI.opacity(0.75)), lineWidth: max(2.0, r * 0.1))
        case .eclipse:
            // Solar eclipse occulting lunar disc with blazing golden corona rim.
            local.fill(circle(.zero, r * 1.65), with: .radialGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0.9), particle.color.swiftUI.opacity(0.35), particle.color.swiftUI.opacity(0)]),
                center: .zero, startRadius: r * 0.85, endRadius: r * 1.65
            ))
            local.fill(circle(.zero, r), with: .color(Color(red: 0.02, green: 0.02, blue: 0.05)))
            local.stroke(circle(.zero, r * 1.02), with: .color(particle.color.swiftUI.opacity(0.9)), lineWidth: max(1.4, r * 0.055))
        case .discoBall:
            // Faceted rotating disco mirror ball suspended from a ceiling cord.
            var cord = Path()
            cord.move(to: CGPoint(x: 0, y: -r * 6))
            cord.addLine(to: CGPoint(x: 0, y: -r))
            local.stroke(cord, with: .color(.white.opacity(0.45)), lineWidth: 1.5)
            local.fill(circle(.zero, r * 1.4), with: .radialGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0.35), particle.color.swiftUI.opacity(0)]),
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
        case .skyLantern:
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
                Gradient(colors: [.white.opacity(0.95 * flicker), Color(red: 1, green: 0.84, blue: 0.35), particle.color.swiftUI]),
                center: CGPoint(x: 0, y: h * 0.22), startRadius: 0, endRadius: h * 0.82
            ))
            local.stroke(lantern, with: .color(Color(red: 0.72, green: 0.28, blue: 0.08).opacity(0.45)), lineWidth: 0.9)
            local.fill(circle(CGPoint(x: 0, y: h * 0.36), r * 0.16 * flicker), with: .color(.white.opacity(0.92)))
        case .sunCore:
            // Blazing golden sun core.
            local.fill(circle(.zero, r * 1.9), with: .radialGradient(
                Gradient(colors: [.white, particle.color.swiftUI.opacity(0.9), particle.color.swiftUI.opacity(0.3), particle.color.swiftUI.opacity(0)]),
                center: .zero, startRadius: 0, endRadius: r * 1.9
            ))
        case .moon:
            // Luminous celestial harvest moon with subtle maria craters.
            local.fill(circle(.zero, r * 1.6), with: .radialGradient(
                Gradient(colors: [particle.color.swiftUI.opacity(0.55), particle.color.swiftUI.opacity(0)]),
                center: .zero, startRadius: r * 0.65, endRadius: r * 1.6
            ))
            local.fill(circle(.zero, r), with: .radialGradient(
                Gradient(colors: [.white, particle.color.swiftUI, particle.color.swiftUI.opacity(0.82)]),
                center: CGPoint(x: -r * 0.22, y: -r * 0.22), startRadius: 0, endRadius: r
            ))
            for (cx, cy, cr) in [(-0.28, -0.15, 0.22), (0.24, 0.18, 0.26), (0.12, -0.34, 0.14), (-0.12, 0.32, 0.16)] {
                local.fill(circle(CGPoint(x: cx * r, y: cy * r), cr * r),
                           with: .color(Color(red: 0.68, green: 0.62, blue: 0.5).opacity(0.18)))
            }
        }
    }

    /// Crisp 8-bit glowing pixel cube (`trail: 0`) or upward XP chevron (`trail: 1`).
    static func drawPixel(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        local.opacity = min(1, age / 0.12) * (progress < 0.78 ? 1 : (1 - progress) / 0.22)
        if EffectShapeVariants.variant(particle.trail, fallback: EffectShapeVariants.Pixel.cube) == .chevron {
            var chev = Path()
            chev.move(to: CGPoint(x: -side, y: side * 0.45))
            chev.addLine(to: CGPoint(x: 0, y: -side * 0.55))
            chev.addLine(to: CGPoint(x: side, y: side * 0.45))
            local.stroke(chev, with: .color(particle.color.swiftUI),
                         style: StrokeStyle(lineWidth: max(2.0, side * 0.32), lineCap: .square, lineJoin: .miter))
            local.stroke(chev, with: .color(.white.opacity(0.65)),
                         style: StrokeStyle(lineWidth: max(1.0, side * 0.12), lineCap: .square, lineJoin: .miter))
        } else {
            let rect = CGRect(x: -side * 0.5, y: -side * 0.5, width: side, height: side)
            local.fill(Path(rect), with: .color(particle.color.swiftUI))
            local.fill(Path(CGRect(x: -side * 0.3, y: -side * 0.35, width: side * 0.6, height: side * 0.22)),
                       with: .color(.white.opacity(0.55)))
        }
    }

    /// Faceted glowing hexagonal force-field / arcane tile.
    static func drawHex(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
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
        local.fill(hex, with: .color(particle.color.swiftUI.opacity(0.24)))
        local.stroke(hex, with: .color(particle.color.swiftUI.opacity(0.92)), lineWidth: max(1.2, side * 0.09))
        local.stroke(hex, with: .color(.white.opacity(0.55)), lineWidth: max(0.6, side * 0.035))
    }
}
