import SwiftUI

/// Advanced effect primitives: combustion flames, cooling embers, billowing smoke, foil/paper flip shading, beam-lit dust
/// and defocused near-field snow. Every function is a pure function of (particle, age) — no frame state — so frames stay
/// scrubbable. Mirrors `web/src/features/effects/effectAdvanced.ts` line for line; keep the two in step.
enum EffectAdvanced {
    /// sRGB components of a colour, resolved once at script-build time (choreographies pick materials by colour).
    static func components(_ color: Color) -> (r: Double, g: Double, b: Double) {
        let resolved = color.resolve(in: EnvironmentValues())
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)
        guard let space = srgb, let converted = resolved.cgColor.converted(to: space, intent: .defaultIntent, options: nil),
              let c = converted.components, c.count >= 3 else {
            return (Double(resolved.red), Double(resolved.green), Double(resolved.blue))
        }
        return (Double(c[0]), Double(c[1]), Double(c[2]))
    }

    /// A radially soft disc, opaque at its centre and clear at `radius`, with an optional mid stop (`mid` opacity at 55%).
    ///
    /// Smoke and fog are drawn as many large overlapping discs; on an iPhone 16 a `.radialGradient` fill per disc was most of
    /// `genie_lamp`'s, `lighthouse`'s and `morning_fog`'s frame time. The same profile is rasterised once into a small alpha
    /// sprite and stamped, tinted, at any size: same falloff (≤ 0.3/255 mean pixel difference on device), about 2–3 ms less per
    /// frame at p95. Renderer-only: the Web mirror keeps its gradient fills, which produce the same pixels.
    static func softDisc(_ center: CGPoint, radius: Double, color: Color, alpha: Double, mid: Double?, in context: GraphicsContext) {
        guard radius > 0.01, alpha > 0.0005 else { return }
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        // The gradient fill is the fallback only if the sprite could not be made.
        guard let sprite = mid == nil ? linearSprite : billowSprite else {
            let stops: [Gradient.Stop] = mid.map { m in
                [.init(color: color.opacity(alpha), location: 0), .init(color: color.opacity(alpha * m), location: 0.55),
                 .init(color: color.opacity(0), location: 1)]
            } ?? [.init(color: color.opacity(alpha), location: 0), .init(color: color.opacity(0), location: 1)]
            context.fill(Path(ellipseIn: rect), with: .radialGradient(Gradient(stops: stops), center: center, startRadius: 0, endRadius: radius))
            return
        }
        var image = context.resolve(sprite)
        image.shading = .color(color.opacity(alpha))
        context.draw(image, in: rect)
    }

    /// Alpha falls linearly from 1 at the centre to 0 at the rim (a two-stop radial gradient).
    private static let linearSprite = softDiscMask(mid: nil).map(sprite)
    /// Billow lobe profile: 1 → 0.5 at 55% → 0 at the rim.
    private static let billowSprite = softDiscMask(mid: 0.5).map(sprite)

    private static func sprite(_ mask: CGImage) -> Image { Image(decorative: mask, scale: 1).renderingMode(.template) }

    /// The disc profile as a 128 px white image whose alpha carries the falloff.
    static func softDiscMask(mid: Double?) -> CGImage? {
        let side = 128
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let half = Double(side) / 2
        // White with falling alpha: `.template` rendering takes the mask from alpha and the colour from `shading`.
        let components: [CGFloat] = mid.map { m in [1, 1, 1, 1, 1, 1, 1, CGFloat(m), 1, 1, 1, 0] } ?? [1, 1, 1, 1, 1, 1, 1, 0]
        let locations: [CGFloat] = mid == nil ? [0, 1] : [0, 0.55, 1]
        guard let gradient = CGGradient(colorSpace: space, colorComponents: components, locations: locations,
                                        count: locations.count) else { return nil }
        ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: half, y: half), startRadius: 0,
                               endCenter: CGPoint(x: half, y: half), endRadius: half, options: [])
        return ctx.makeImage()
    }

    /// Three incommensurate harmonics in [-1, 1]: flicker that never visibly repeats within a 5 s show.
    static func harmonicNoise(_ t: Double, _ phase: Double) -> Double {
        0.5 * sin(t * 11.3 + phase) + 0.3 * sin(t * 17.9 + phase * 1.7 + 0.9) + 0.2 * sin(t * 29.1 + phase * 0.6 + 2.3)
    }

    private static let emberStops: [(Double, Double, Double, Double)] = [
        (0.0, 0.32, 0.05, 0.02), (0.25, 0.84, 0.19, 0.05), (0.5, 1.0, 0.5, 0.12), (0.75, 1.0, 0.8, 0.36), (1.0, 1.0, 0.97, 0.86),
    ]

    /// Approximate incandescent (black-body) colour for a normalised temperature: 1 = white-hot, 0 = dull ember.
    static func emberRGB(_ heat: Double) -> (Double, Double, Double) {
        let h = min(1, max(0, heat))
        for i in 1..<emberStops.count where h <= emberStops[i].0 {
            let lo = emberStops[i - 1], hi = emberStops[i]
            let u = (h - lo.0) / (hi.0 - lo.0)
            return (lo.1 + (hi.1 - lo.1) * u, lo.2 + (hi.2 - lo.2) * u, lo.3 + (hi.3 - lo.3) * u)
        }
        return (1, 0.97, 0.86)
    }

    static func emberColor(_ heat: Double) -> Color {
        let c = emberRGB(heat)
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    /// Ember heat over life: starts white-hot, cools quickly at first (radiative loss ∝ T⁴), then lingers as a red glow.
    static func emberHeat(_ progress: Double) -> Double { pow(max(0, 1 - progress), 1.6) }

    private static func tongue(width w: Double, height h: Double, tipX: Double, midX: Double) -> Path {
        // Base at y = 0.22·h (a rounded root), tip at y = -0.78·h; widest just above the root, then a neck.
        let baseY = h * 0.22, tipY = -h * 0.78
        var path = Path()
        path.move(to: CGPoint(x: 0, y: baseY))
        path.addCurve(to: CGPoint(x: tipX, y: tipY), control1: CGPoint(x: w * 1.05, y: baseY - h * 0.02),
                      control2: CGPoint(x: w * 0.62 + midX, y: -h * 0.3))
        path.addCurve(to: CGPoint(x: 0, y: baseY), control1: CGPoint(x: -w * 0.5 + midX, y: -h * 0.32),
                      control2: CGPoint(x: -w * 1.05, y: baseY - h * 0.02))
        path.closeSubpath()
        return path
    }

    /// A combustion flame: an outer envelope, an orange mid flame and a base-anchored pale core, each feathered to
    /// transparent at its tip, so flames merge into one burning body and stacked additive flames don't clip to white.
    static func drawCombustionFlame(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
        var local = context
        let side = particle.size
        let n1 = harmonicNoise(age, particle.phase)
        let n2 = harmonicNoise(age * 0.83 + 3.1, particle.phase * 1.3)
        let grow = min(1, age / 0.14)
        let h = side * (2.25 + 0.42 * n1) * grow * (1 - 0.45 * progress)
        let w = side * (0.8 + 0.1 * n2) * (1 - 0.3 * progress)
        guard h > 0.5 else { return }
        local.opacity = min(1, age / 0.08) * (progress < 0.7 ? 1 : (1 - progress) / 0.3)
        let tipX = side * 0.55 * n2
        let midX = side * 0.22 * n1
        // The cooler envelope thins out first as a tongue dies, so a fading flame stays orange instead of turning to a drop.
        let envelope = 0.58 * (1 - 0.7 * progress)
        local.fill(tongue(width: w, height: h, tipX: tipX, midX: midX), with: .linearGradient(
            Gradient(stops: [
                .init(color: particle.color.opacity(envelope), location: 0),
                .init(color: particle.color.opacity(envelope * 0.8), location: 0.45),
                .init(color: particle.color.opacity(0), location: 1),
            ]),
            startPoint: CGPoint(x: 0, y: h * 0.22), endPoint: CGPoint(x: tipX * 0.5, y: -h * 0.78)))
        local.fill(tongue(width: w * 0.68, height: h * 0.78, tipX: tipX * 0.75, midX: midX * 0.7), with: .linearGradient(
            Gradient(stops: [
                .init(color: Color(red: 1, green: 200 / 255, blue: 70 / 255).opacity(0.95), location: 0),
                .init(color: Color(red: 1, green: 146 / 255, blue: 34 / 255).opacity(0.7), location: 0.5),
                .init(color: Color(red: 1, green: 110 / 255, blue: 20 / 255).opacity(0), location: 1),
            ]),
            startPoint: CGPoint(x: 0, y: h * 0.2), endPoint: CGPoint(x: 0, y: -h * 0.6)))
        // The hottest gas hugs the fuel: short and base-anchored, never a white bulb in the middle.
        local.fill(tongue(width: w * 0.38, height: h * 0.42, tipX: tipX * 0.3, midX: midX * 0.3), with: .linearGradient(
            Gradient(colors: [Color(red: 1, green: 246 / 255, blue: 200 / 255).opacity(0.9),
                              Color(red: 1, green: 226 / 255, blue: 120 / 255).opacity(0)]),
            startPoint: CGPoint(x: 0, y: h * 0.1), endPoint: CGPoint(x: 0, y: -h * 0.33)))
        // Late in life the tongue necks and sheds a flamelet that rises and burns out above the tip.
        if progress > 0.45 {
            let shed = (progress - 0.45) / 0.55
            let fr = side * 0.26 * (1 - shed)
            if fr > 0.3 {
                var lick = local
                lick.translateBy(x: tipX * 1.2, y: -h * 0.78 - side * 0.9 * shed)
                lick.fill(tongue(width: fr, height: fr * 2.4, tipX: fr * 0.3 * n1, midX: 0),
                          with: .color(Color(red: 1, green: 150 / 255, blue: 40 / 255).opacity(0.6 * (1 - shed))))
            }
        }
    }

    private static func hash01(_ i: Double, _ phase: Double) -> Double {
        let v = sin(i * 12.9898 + phase * 78.233) * 43758.5453
        return v - floor(v)
    }

    /// Theme-aware smoke tone: lit grey reads against a dark veil, ink grey against white chat chrome.
    static func smokeTone(_ color: Color, lightMode: Bool) -> Color {
        let c = components(color)
        let luma = 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
        let target = lightMode ? min(luma, 0.44) : max(luma, 0.55)
        let k = target / max(0.01, luma)
        return Color(red: min(1, c.r * k), green: min(1, c.g * k), blue: min(1, c.b * k))
    }

    /// A billowing smoke puff: five seeded lobes expanding like √t, sheared upward, rolling about the centre (a
    /// solid-body vortex — the curl of ψ = r² — so the roll adds no net expansion). Density falls off as (1-p)^1.3.
    static func drawBillowSmoke(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                                lightMode: Bool, in context: GraphicsContext) {
        EffectSoftShape.draw(billowLobes(particle, age: age, progress: progress, center: center, lightMode: lightMode), in: context)
    }

    /// The lobes of `drawBillowSmoke`, as soft shapes both renderers draw.
    static func billowLobes(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                            lightMode: Bool) -> [EffectSoftShape] {
        let radius = particle.size * (0.45 + 1.15 * sqrt(progress))
        // Five overlapping lobes sum to roughly the original three-disc puff's peak opacity, not double it.
        let density = (lightMode ? 0.15 : 0.13) * pow(1 - progress, 1.3) * min(1, age / 0.12)
        guard radius > 0.5, density > 0.003 else { return [] }
        let tone = smokeTone(particle.color, lightMode: lightMode)
        let roll = 0.55 * age + particle.phase
        var lobes: [EffectSoftShape] = []
        for i in 0..<5 {
            let index = Double(i)
            let a = roll + index * 2.39996 + particle.phase * 1.7
            let dist = radius * (0.18 + 0.3 * hash01(index, particle.phase))
            var lx = center.x + cos(a) * dist
            var ly = center.y + sin(a) * dist * 0.8
            let upper = ly < center.y
            if upper { ly -= radius * 0.22 * progress }
            lx += sin(age * 0.9 + index + particle.phase) * radius * 0.06
            let r = radius * (0.5 + 0.32 * hash01(index + 7, particle.phase)) * (upper ? 1 + 0.18 * progress : 1)
            let la = density * (i == 0 ? 0.95 : 0.62)
            guard r > 0.01, la > 0.0005 else { continue }
            lobes.append(.disc(CGPoint(x: lx, y: ly), r, .soft(.init(color: tone, alpha: la), billow: true)))
        }
        return lobes
    }

    /// Flip-angle material shading for confetti. Paper: Lambert-like diffuse. Foil: diffuse plus a narrow specular glint.
    static func flipShade(_ color: Color, turn: Double, material: EffectScript.Particle.Material) -> Color {
        let c = components(color)
        let facing = abs(turn)
        let foil = material == .foil
        let diffuse = foil ? 0.5 + 0.5 * facing : 0.62 + 0.38 * facing
        let glint = foil ? pow(facing, 18) : 0
        func mix(_ v: Double) -> Double { min(1, v * diffuse + glint * (1 - v * diffuse)) }
        return Color(red: mix(c.r), green: mix(c.g), blue: mix(c.b))
    }

    /// Light a cone gives a point at `time`: Gaussian across the cone × gentle distance falloff × the beam's envelope.
    static func beamIllumination(_ lights: [EffectScript.LightCone], at point: CGPoint, time: Double) -> Double {
        var best = 0.0
        for light in lights {
            let age = time - light.start
            guard age >= 0, age <= light.life else { continue }
            let env = pow(sin(age / light.life * .pi), 0.5)
            let dx = point.x - light.origin.x, dy = point.y - light.origin.y
            let dist = hypot(dx, dy)
            guard dist <= light.reach, dist >= 0.001 else { continue }
            var diff = atan2(dy, dx) - (light.angle + light.spin * age)
            diff = atan2(sin(diff), cos(diff))
            let across = diff / max(0.01, light.spread)
            best = max(best, exp(-across * across * 1.6) * (1 - 0.55 * (dist / light.reach)) * env)
        }
        return best
    }

    /// Defocused near-field snowflake: a faint, edge-less blur (no rim, so it never reads as a bubble).
    static func drawDefocusFlake(_ particle: EffectScript.Particle, lightMode: Bool, in context: GraphicsContext) {
        let r = particle.size
        let c = lightMode ? Color(red: 0.7, green: 0.8, blue: 0.93) : Color(red: 0.92, green: 0.95, blue: 1)
        let peak = lightMode ? 0.26 : 0.2
        context.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(
            Gradient(stops: [
                .init(color: c.opacity(peak), location: 0),
                .init(color: c.opacity(peak * 0.7), location: 0.45),
                .init(color: c.opacity(0), location: 1),
            ]),
            center: .zero, startRadius: 0, endRadius: r))
    }
}

extension EffectScript.Particle {
    /// Re-cast a wave-drifting leaf or petal as a falling plate, using only values it already drew (the seeded stream is
    /// untouched). Fluttering plates glide side to side, descending fastest through the bottom of each swing; tumbling
    /// plates keep their spin and wave. Mixing both regimes is what real leaf fall looks like.
    enum Plate { case leaf, petal }

    func fallingPlate(flutter: Bool, plate: Plate = .leaf) -> Self {
        guard flutter, case let .wave(amplitude, frequency) = motion else { return self }
        var copy = self
        // A leaf is heavier and broader: slow, wide swings with deep stalls. A petal is light: quick, shallow, hovering swings.
        let (ampK, rateK, liftK) = plate == .leaf ? (1.35, 0.65, 0.9) : (0.8, 1.0, 0.5)
        copy.motion = .glide(amplitude: amplitude * ampK, rate: frequency * rateK, lift: amplitude * frequency * liftK)
        copy.spin *= 0.12
        copy.sway *= 0.5
        return copy
    }

    /// Bank angle of a gliding particle: it leans into the direction of its lateral swing (0 for other motions).
    func glideTilt(at age: Double) -> Double {
        guard case let .glide(_, rate, _) = motion else { return 0 }
        return 0.85 * cos(rate * age + phase)
    }
}

extension EffectScript {
    /// Warm incandescent colours (red/orange/yellow, not white stars or cool sparks): the sparks that cool as embers.
    static func isWarmEmber(_ color: Color) -> Bool {
        let c = EffectAdvanced.components(color)
        return c.r > 0.85 && c.b < 0.5 && c.r - c.b > 0.45
    }

    /// Gold and silver tones: the confetti colours that should read as metal foil rather than paper.
    static func isMetallic(_ color: Color) -> Bool {
        let c = EffectAdvanced.components(color)
        let high = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b)
        let gold = c.r > 0.9 && c.g > 0.6 && c.b < 0.65 && c.r - c.b > 0.3
        let silver = low > 0.72 && high - low < 0.12
        return gold || silver
    }

    /// Opt finished particles of the given kinds into a material. A post-pass, so it draws nothing from the seeded
    /// stream and every position, cue and haptic stays exactly where the choreography put it.
    mutating func assignMaterial(_ kinds: Set<Particle.Kind>, _ material: Particle.Material,
                                 where filter: (Particle) -> Bool = { _ in true }) {
        func apply(_ layer: inout [Particle]) {
            for index in layer.indices where kinds.contains(layer[index].kind) && filter(layer[index]) {
                layer[index].material = material
            }
        }
        apply(&back); apply(&light); apply(&front)
    }

    /// Flat-sheet confetti shapes (rectangle, disc, streamer, coin, banknote) that flip like foil or paper. Shapes with
    /// their own drawn gradient (stars, sakura, hibiscus) keep it.
    private static let sheetShapes: Set<Int> = [0, 1, 2, 6, 7]

    /// Foil for metallic sheets, paper for the rest; petals, leaves and other drawn shapes keep their own look.
    mutating func assignSheetMaterials() {
        assignMaterial([.confetti], .foil) { Self.sheetShapes.contains(Int($0.trail)) && Self.isMetallic($0.color) }
        assignMaterial([.confetti], .paper) { Self.sheetShapes.contains(Int($0.trail)) && !Self.isMetallic($0.color) }
    }
}
