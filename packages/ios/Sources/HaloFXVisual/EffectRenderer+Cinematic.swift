import SwiftUI
import HaloFXCore

/// The cinematic features (dynamic lights, life curves, stretch, emoji fragments, elemental materials) on Canvas, and the
/// per-frame evaluation both backends share. Canvas draws every one of them, in a simpler form than the compositor's
/// shaders, so a show that falls back loses detail and not content.
extension EffectRenderer {
    /// One dynamic light at a frame's time, in stage points.
    package struct ActiveLight: Sendable {
        package var center: CGPoint
        package var radius: Double
        package var intensity: Double
        package var falloff: Double
        package var rim: Double
        package var color: EffectColor
    }

    /// The lights on at `time` (at most 8, as the compositor takes), following their characters.
    package static func activeLights(_ script: EffectScript, at time: TimeInterval, size: CGSize) -> [ActiveLight] {
        var active: [ActiveLight] = []
        for light in script.pointLights where light.isActive(at: time) {
            let intensity = light.intensity.value(at: time), radius = light.radius.value(at: time)
            guard intensity > 0.002, radius > 0.5 else { continue }
            let center = center(of: light, script, at: time, size: size)
            active.append(ActiveLight(center: center, radius: radius, intensity: intensity, falloff: light.falloff, rim: light.rim,
                                      color: light.color))
            if active.count == 8 { break }
        }
        return active
    }

    static func center(of light: EffectScript.PointLight, _ script: EffectScript, at time: TimeInterval, size: CGSize) -> CGPoint {
        guard let id = light.anchorCharacter, let track = script.characters.first(where: { $0.id == id }),
              let pose = track.pose(at: min(max(time, track.start), track.end)) else { return light.position }
        return CGPoint(x: (pose.x + light.offsetX) * size.width, y: (pose.y + light.offsetY) * size.height)
    }

    /// The light reaching a camera-facing surface at `point` (the compositor's `evalDynamicLights` with a flat normal).
    static func illumination(_ lights: [ActiveLight], at point: CGPoint) -> SIMD3<Double> {
        var sum = SIMD3<Double>.zero
        for light in lights {
            let distance = hypot(light.center.x - point.x, light.center.y - point.y)
            guard distance < light.radius else { continue }
            let falloff = pow(1 - distance / light.radius, max(light.falloff, 0.25))
            let height = light.radius * 0.35
            let facing = min(1, height / hypot(distance, height) * 0.65 + 0.35)
            sum += SIMD3(light.color.red, light.color.green, light.color.blue) * (light.intensity * falloff * (facing + 0.4))
        }
        return sum
    }

    /// `particle` with its life curves evaluated at `progress`: size and colour applied, opacity returned.
    package static func matured(_ particle: EffectScript.Particle, at progress: Double) -> (particle: EffectScript.Particle, opacity: Double) {
        var copy = particle
        if !particle.sizeCurve.isEmpty { copy.size *= particle.sizeMultiplier(at: progress) }
        if !particle.colorCurve.isEmpty { copy.color = particle.resolvedColor(at: progress) }
        return (copy, particle.opacityMultiplier(at: progress))
    }

    /// The velocity-aligned capsule of a stretched particle, nil when it has no stretch or barely moves.
    package static func stretched(_ particle: EffectScript.Particle, age: Double, progress: Double, head: CGPoint) -> EffectSoftShape? {
        guard particle.stretch > 0.01, [.spark, .comet, .shard, .drop].contains(particle.kind) else { return nil }
        let previous = particle.position(at: max(0, age - 0.016)), next = particle.position(at: min(particle.life, age + 0.016))
        let vx = (next.x - previous.x) / 0.032, vy = (next.y - previous.y) / 0.032, speed = hypot(vx, vy)
        guard speed > 8 else { return nil }
        let length = min(particle.size * 12, particle.size * (1 + particle.stretch * speed * 0.012))
        return EffectSoftShape(from: CGPoint(x: head.x - vx / speed * length, y: head.y - vy / speed * length), to: head,
                               radius: max(1.2, particle.size * 0.65),
                               fill: .solid(.init(color: particle.color, alpha: sin(min(1, progress) * .pi))))
    }

    /// Kinds the compositor lights: smoke and drawn figures. Glows and sparks are light sources themselves.
    private static func isLit(_ kind: EffectScript.Particle.Kind) -> Bool {
        kind == .smoke || EffectSoftShape.figureKinds.contains(kind)
    }

    /// Draws `raw` with its cinematic features, handing what is left to `draw` (the kind's own drawing).
    static func drawCinematic(_ raw: EffectScript.Particle, index: Int, at time: TimeInterval, lights: [ActiveLight],
                              in context: GraphicsContext, draw: (EffectScript.Particle, GraphicsContext) -> Void) {
        let age = time - raw.delay
        guard age >= 0, age <= raw.life else { return }
        let progress = age / raw.life
        var (particle, opacity) = matured(raw, at: progress)
        guard opacity > 0.002 else { return }
        let center = particle.position(at: age)
        if !lights.isEmpty, isLit(particle.kind) {
            let light = illumination(lights, at: center) * 0.7, c = particle.color
            if light.max() > 0.004 {
                particle.color = EffectColor(red: min(1, c.red + light.x), green: min(1, c.green + light.y), blue: min(1, c.blue + light.z),
                                             opacity: c.opacity)
            }
        }
        func content(_ target: GraphicsContext) {
            if let capsule = stretched(particle, age: age, progress: progress, head: center) {
                EffectSoftShape.draw([capsule], in: target)
            } else if particle.material?.isElemental == true {
                drawElemental(particle, index: index, age: age, progress: progress, center: center, in: target)
            } else {
                draw(particle, target)
            }
        }
        if opacity > 0.998 {
            content(context)
        } else {
            // A figure sets its own opacity and has parts in other colours, so the curve fades it as one layer.
            var layer = context
            layer.opacity = min(1, opacity)
            layer.drawLayer { content($0) }
        }
    }

    /// The message over the compositor's picture, shaken and framed like the scene under it.
    package static func drawMessage(_ script: EffectScript, at time: TimeInterval, in context: inout GraphicsContext, size: CGSize) {
        EffectCameraPose(script.camera, at: time, size: size).apply(to: &context, size: size)
        let shake = shakeOffset(script, at: time)
        context.translateBy(x: shake.dx, y: shake.dy)
        if script.textAdditive { context.blendMode = .plusLighter }
        for particle in script.textParticles { drawTextParticle(particle, at: time, in: context) }
    }

    // MARK: Elemental materials

    private static func drawElemental(_ particle: EffectScript.Particle, index: Int, age: Double, progress: Double, center: CGPoint,
                                      in context: GraphicsContext) {
        let alpha = sin(min(1, progress) * .pi), r = max(4, particle.size), color = particle.color.swiftUI
        guard alpha > 0.002 else { return }
        var local = context
        local.opacity = alpha
        local.translateBy(x: center.x, y: center.y)
        local.rotate(by: .radians(particle.spin * age + particle.phase + heading(particle, age: age)))
        func radial(_ at: CGPoint, _ radius: Double, _ stops: [Gradient.Stop]) {
            local.fill(circle(at, radius), with: .radialGradient(Gradient(stops: stops), center: at, startRadius: 0, endRadius: radius))
        }
        let seed = particle.phase + Double(index & 0xFFFF) * 0.73
        switch particle.material {
        case .volumetricFire:
            let ember = Color(red: 0.75, green: 0.12, blue: 0.02), flame = Color(red: 1, green: 0.36, blue: 0.04)
            let heat = 1.15 - progress * 0.55
            for lobe in 0..<6 {
                let turn = Double(lobe) * 2.39996 + seed + age * 1.7, reach = r * (0.3 + 0.14 * sin(age * 6 + Double(lobe) * 1.9 + seed))
                radial(CGPoint(x: cos(turn) * reach, y: sin(turn) * reach), r * 0.55, [
                    .init(color: flame.opacity(0.6 * min(1, heat)), location: 0),
                    .init(color: ember.opacity(0.35), location: 0.6),
                    .init(color: ember.opacity(0), location: 1),
                ])
            }
            radial(.zero, r * 0.62, [
                .init(color: Color(red: 1, green: 0.97, blue: 0.85).opacity(0.95 * min(1, heat)), location: 0),
                .init(color: Color(red: 1, green: 0.86, blue: 0.35).opacity(0.8), location: 0.35),
                .init(color: color.opacity(0.4), location: 0.7),
                .init(color: color.opacity(0), location: 1),
            ])
        case .plasmaRing:
            radial(.zero, r, [
                .init(color: color.opacity(0), location: 0.2), .init(color: color.opacity(0.55), location: 0.55),
                .init(color: .white.opacity(0.9), location: 0.62), .init(color: color.opacity(0.5), location: 0.7),
                .init(color: color.opacity(0), location: 1),
            ])
            for arc in 0..<3 {
                let start = Double(arc) * 2.1 + age * 2.4 + seed
                var sweep = Path()
                sweep.addArc(center: .zero, radius: r * 0.62, startAngle: .radians(start), endAngle: .radians(start + 1.1), clockwise: false)
                local.stroke(sweep, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: max(1, r * 0.05), lineCap: .round))
            }
        case .causticWater:
            let foam = Color(red: 0.82, green: 0.98, blue: 1)
            radial(.zero, r, [
                .init(color: color.opacity(0.5), location: 0), .init(color: color.opacity(0.65), location: 0.6),
                .init(color: foam.opacity(0.4), location: 0.8), .init(color: foam.opacity(0), location: 1),
            ])
            for vein in 0..<3 {
                let turn = Double(vein) * 2.1 + seed, drift = sin(age * 2.2 + turn) * r * 0.18
                var curve = Path()
                curve.move(to: CGPoint(x: cos(turn) * r * 0.65, y: sin(turn) * r * 0.65))
                curve.addQuadCurve(to: CGPoint(x: cos(turn + 2.4) * r * 0.6, y: sin(turn + 2.4) * r * 0.6), control: CGPoint(x: drift, y: -drift))
                local.stroke(curve, with: .color(foam.opacity(0.55)), style: StrokeStyle(lineWidth: max(0.8, r * 0.06), lineCap: .round))
            }
        case .iceCrystal:
            let frost = Color(red: 0.92, green: 0.98, blue: 1)
            func corner(_ k: Int) -> CGPoint { CGPoint(x: cos(Double(k) * .pi / 3) * r * 0.86, y: sin(Double(k) * .pi / 3) * r * 0.86) }
            var rim = Path()
            for k in 0..<6 {
                var facet = Path()
                facet.addLines([.zero, corner(k), corner(k + 1)])
                facet.closeSubpath()
                local.fill(facet, with: .color(color.opacity(0.75)))
                local.fill(facet, with: .color(frost.opacity(0.15 + 0.4 * abs(sin(Double(k) * 1.7 + seed)))))
                if k == 0 { rim.move(to: corner(0)) }
                rim.addLine(to: corner(k + 1))
            }
            local.stroke(rim, with: .color(frost.opacity(0.9)), lineWidth: max(0.8, r * 0.07))
        case .lightShaft:
            local.drawLayer { shaft in
                let box = Path(CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                shaft.fill(box, with: .linearGradient(
                    Gradient(stops: [.init(color: color.opacity(0), location: 0), .init(color: color.opacity(0.25), location: 0.3),
                                     .init(color: .white.opacity(0.75), location: 0.5), .init(color: color.opacity(0.25), location: 0.7),
                                     .init(color: color.opacity(0), location: 1)]),
                    startPoint: CGPoint(x: -r, y: 0), endPoint: CGPoint(x: r, y: 0)))
                shaft.blendMode = .destinationIn
                shaft.fill(box, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white, .white.opacity(0)]),
                                                      startPoint: CGPoint(x: 0, y: -r), endPoint: CGPoint(x: 0, y: r)))
            }
        default: break
        }
    }

    // MARK: Emoji

    /// Lights an emoji drawn by `image` in `rect`: the side facing each light brightens toward the light's colour.
    static func drawLit(_ lights: [ActiveLight], center: CGPoint, side: Double, in context: GraphicsContext, image: (GraphicsContext) -> Void) {
        let reaching = lights.compactMap { light -> (ActiveLight, Double)? in
            let amount = illumination([light], at: center).max()
            return amount > 0.02 ? (light, min(0.55, amount * 0.4)) : nil
        }
        guard !reaching.isEmpty else { return image(context) }
        image(context)
        // Light adds, so it brightens the glyph without greying it: the gradient, cut to the glyph, over the glyph.
        var added = context
        added.blendMode = .plusLighter
        added.drawLayer { layer in
            for (light, amount) in reaching {
                let dx = light.center.x - center.x, dy = light.center.y - center.y, distance = max(hypot(dx, dy), 0.001)
                let reach = side * 0.6, ux = dx / distance * reach, uy = dy / distance * reach
                layer.fill(Path(CGRect(x: center.x - side, y: center.y - side, width: side * 2, height: side * 2)), with: .linearGradient(
                    Gradient(colors: [light.color.swiftUI.opacity(amount), light.color.swiftUI.opacity(amount * 0.15)]),
                    startPoint: CGPoint(x: center.x + ux, y: center.y + uy), endPoint: CGPoint(x: center.x - ux, y: center.y - uy)))
            }
            layer.blendMode = .destinationIn
            layer.drawLayer { mask in image(mask) }
        }
    }

    /// The pieces of a shattered emoji: each shows its own part of the glyph.
    static func drawFragments(_ script: EffectScript, at time: TimeInterval, lights: [ActiveLight], in stage: GraphicsContext,
                              size: CGSize = .zero, scene: EffectScene? = nil) {
        #if canImport(CoreText) && canImport(CoreGraphics)
        for piece in script.emojiFragments {
            let age = time - piece.delay
            guard age >= 0, age <= piece.life, let glyph = EmojiGlyphCache.shared.image(for: piece.emoji) else { continue }
            let w = Double(glyph.width), h = Double(glyph.height)
            let part = CGRect(x: Double(piece.uvMin.x) * w, y: Double(piece.uvMin.y) * h,
                              width: Double(piece.uvMax.x - piece.uvMin.x) * w, height: Double(piece.uvMax.y - piece.uvMin.y) * h)
            guard let cropped = glyph.cropping(to: part) else { continue }
            let (center, turn, shown) = piece.state(at: age)
            var fading = scene?.context(.init(piece), in: stage, size: size) ?? stage
            fading.opacity = shown
            drawLit(lights, center: center, side: piece.size, in: fading) { target in
                var local = target
                local.translateBy(x: center.x, y: center.y)
                local.rotate(by: .radians(turn))
                if piece.assembly?.flipX == true { local.scaleBy(x: -1, y: 1) }
                local.draw(Image(decorative: cropped, scale: 1), in: CGRect(x: -piece.size / 2, y: -piece.size / 2, width: piece.size, height: piece.size))
            }
        }
        #endif
    }
}

// MARK: - Camera

/// The camera rig at one moment: the same zoom, pan and roll about the stage's centre as the compositor's tone-map pass.
package struct EffectCameraPose: Equatable, Sendable {
    package var zoom = 1.0
    package var pan = CGSize.zero
    package var roll = 0.0
    package var chromaticAberration = 0.0

    /// `pan` is in points.
    package init(_ camera: EffectScript.Camera?, at time: Double, size: CGSize) {
        guard let camera else { return }
        zoom = max(0.25, camera.zoom.value(at: time))
        pan = CGSize(width: camera.panX.value(at: time) * size.width, height: camera.panY.value(at: time) * size.height)
        roll = camera.roll.value(at: time)
        chromaticAberration = max(0, camera.chromaticAberration.value(at: time))
    }

    /// Where a stage point appears on screen.
    package func project(_ point: CGPoint, size: CGSize) -> CGPoint {
        let x = (point.x - size.width / 2 - pan.width) * zoom, y = (point.y - size.height / 2 - pan.height) * zoom
        return CGPoint(x: x * cos(roll) - y * sin(roll) + size.width / 2, y: x * sin(roll) + y * cos(roll) + size.height / 2)
    }

    /// Moves a context, so what is drawn next sits under the camera.
    package func apply(to context: inout GraphicsContext, size: CGSize) {
        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: .radians(roll))
        context.scaleBy(x: zoom, y: zoom)
        context.translateBy(x: -size.width / 2 - pan.width, y: -size.height / 2 - pan.height)
    }
}

/// The camera over a finished Canvas picture (its passes included). Chromatic aberration needs the compiled shaders.
package struct EffectCameraSlot: ViewModifier {
    package let pose: EffectCameraPose
    package let size: CGSize

    package init(camera: EffectScript.Camera?, time: Double, size: CGSize) {
        pose = EffectCameraPose(camera, at: time, size: size)
        self.size = size
    }

    package func body(content: Content) -> some View {
        let spread = pose.chromaticAberration * 0.025
        content
            .layerEffect(
                EffectShaders.library.haloChroma(.float2(size), .float(spread)),
                maxSampleOffset: CGSize(width: size.width * spread / 2, height: size.height * spread / 2),
                isEnabled: EffectShaders.isAvailable && pose.chromaticAberration > 0.0005
            )
            .offset(x: -pose.pan.width, y: -pose.pan.height)
            .scaleEffect(pose.zoom)
            .rotationEffect(.radians(pose.roll))
            .clipped()
    }
}
