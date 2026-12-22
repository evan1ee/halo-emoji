import SwiftUI
import HaloFXCore
import HaloFXDraw

/// The Canvas half of `EffectAdvanced`: gradients, sprites and contexts.
extension EffectAdvanced {
    /// sRGB components of a colour, resolved once at script-build time (choreographies pick materials by colour).
    package static func components(_ color: Color) -> (r: Double, g: Double, b: Double) {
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
    package static func softDisc(_ center: CGPoint, radius: Double, color: Color, alpha: Double, mid: Double?, in context: GraphicsContext) {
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
    package static func softDiscMask(mid: Double?) -> CGImage? {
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
    package static func drawCombustionFlame(_ particle: EffectScript.Particle, age: Double, progress: Double, in context: GraphicsContext) {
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
        // Fire (capability C4): the flame is drawn from the flame sprites, cross-fading between neighbouring frames so it
        // licks, leaned toward its swaying tip. The cooler envelope thins out first as a tongue dies, so a fading flame
        // stays orange instead of turning to a drop.
        let envelope = 0.95 * (1 - 0.6 * progress)
        let clock = age * 7 + particle.phase * 3
        let frame = Int(floor(clock)), blend = clock - floor(clock)
        let count = EffectFlameSprites.frames
        var body = local
        body.concatenate(CGAffineTransform(a: 1, b: 0, c: -(tipX + midX) / max(h, 1e-3), d: 1, tx: 0, ty: 0))
        let rect = CGRect(x: -w * 1.15, y: -h * 0.9, width: w * 2.3, height: h * 1.18)
        for (k, weight) in [(frame, 1 - blend), (frame + 1, blend)] where weight > 0.01 {
            let sprites = EffectFlameSprites.images[((k % count) + count) % count]
            var outer = body
            outer.opacity *= envelope * weight
            outer.addFilter(.colorMultiply(particle.color.swiftUI))
            outer.draw(sprites.envelope, in: rect)
            var hot = body
            hot.opacity *= weight
            hot.draw(sprites.core, in: rect.insetBy(dx: w * 0.12, dy: 0).offsetBy(dx: 0, dy: h * 0.06))
        }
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

    /// A billowing smoke puff: five seeded, noise-textured lobes expanding like √t, sheared upward, rolling about the centre (a
    /// solid-body vortex — the curl of ψ = r² — so the roll adds no net expansion). Density falls off as (1-p)^1.3.
    package static func drawBillowSmoke(_ particle: EffectScript.Particle, age: Double, progress: Double, center: CGPoint,
                                lightMode: Bool, in context: GraphicsContext) {
        EffectSoftShape.draw(billowLobes(particle, age: age, progress: progress, center: center, lightMode: lightMode), in: context)
    }

    /// Defocused near-field snowflake: a faint, edge-less blur (no rim, so it never reads as a bubble).
    package static func drawDefocusFlake(_ particle: EffectScript.Particle, lightMode: Bool, in context: GraphicsContext) {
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
