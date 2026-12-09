import SwiftUI

/// A soft fill both rasterisers draw the same way: a disc, or a round-capped segment, filled with one colour or a three-stop
/// radial falloff. Sparks, comets, burst flashes and glows (the fill-heavy kinds the GPU audit measured) are made of these,
/// so the Canvas renderer and the Metal renderer read one definition of how they look
/// ([GPU Implementation Plan](docs/effects/gpu/HALO_GPU_IMPLEMENTATION_PLAN.md) step 4).
struct EffectSoftShape: Sendable, Equatable {
    struct Stop: Sendable, Equatable {
        var color: Color
        var alpha: Double
    }

    enum Fill: Sendable, Equatable {
        case solid(Stop)
        /// Stops at 0, ½ and 1 of the radius: `inner`, `mid`, then `mid`'s colour fully transparent.
        case radial(inner: Stop, mid: Stop)
    }

    /// The segment's ends; a disc has `from == to`.
    var from: CGPoint
    var to: CGPoint
    var radius: Double
    var fill: Fill

    static func disc(_ center: CGPoint, _ radius: Double, _ fill: Fill) -> Self {
        Self(from: center, to: center, radius: radius, fill: fill)
    }

    var isDisc: Bool { from == to }

    /// Draws exactly what the Canvas renderer drew before shapes existed (same paths, styles and gradients).
    static func draw(_ shapes: [Self], in context: GraphicsContext) {
        for shape in shapes {
            switch shape.fill {
            case let .solid(stop):
                if shape.isDisc {
                    context.fill(circle(shape.from, shape.radius), with: .color(stop.color.opacity(stop.alpha)))
                } else {
                    var path = Path()
                    path.move(to: shape.from)
                    path.addLine(to: shape.to)
                    context.stroke(path, with: .color(stop.color.opacity(stop.alpha)),
                                   style: StrokeStyle(lineWidth: shape.radius * 2, lineCap: .round))
                }
            case let .radial(inner, mid):
                let gradient = Gradient(colors: [inner.color.opacity(inner.alpha), mid.color.opacity(mid.alpha), mid.color.opacity(0)])
                context.fill(circle(shape.from, shape.radius),
                             with: .radialGradient(gradient, center: shape.from, startRadius: 0, endRadius: shape.radius))
            }
        }
    }

    static func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Particle looks

    /// A back-layer glow.
    static func glow(_ particle: EffectScript.Particle, progress: Double, center: CGPoint) -> [Self] {
        let radius = particle.size * (0.8 + 0.2 * progress)
        let alpha = 0.55 * pow(sin(progress * .pi), 0.8)
        guard radius > 0.01, alpha > 0.001 else { return [] }
        return [.disc(center, radius, .radial(inner: Stop(color: particle.color, alpha: alpha),
                                              mid: Stop(color: particle.color, alpha: alpha * 0.35)))]
    }

    /// A light-layer burst flash.
    static func flash(_ particle: EffectScript.Particle, progress: Double, center: CGPoint) -> [Self] {
        let radius = particle.size * (0.35 + 0.9 * progress)
        let alpha = 1 - progress
        return [.disc(center, radius, .radial(inner: Stop(color: .white, alpha: alpha), mid: Stop(color: particle.color, alpha: alpha * 0.6)))]
    }

    /// A light-layer spark or comet: trail, head, white-hot core while it cools, and a comet's halo.
    static func spark(_ particle: EffectScript.Particle, index: Int, time: Double, age: Double, progress: Double,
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
        var shapes: [Self] = []
        if particle.trail > 0 {
            let tail = particle.position(at: max(0, age - particle.trail))
            let middle = particle.position(at: max(0, age - particle.trail * 0.4))
            shapes.append(Self(from: tail, to: middle, radius: particle.size * sizeScale * 0.55,
                               fill: .solid(Stop(color: color, alpha: alpha * 0.28))))
            shapes.append(Self(from: middle, to: head, radius: particle.size * sizeScale * 0.75,
                               fill: .solid(Stop(color: color, alpha: alpha * 0.65))))
        }
        let headRadius = particle.size * sizeScale * (1 + 0.7 * cool)
        shapes.append(.disc(head, headRadius, .solid(Stop(color: color, alpha: alpha))))
        if cool > 0.02 {
            shapes.append(.disc(head, headRadius * (0.65 + 0.35 * cool), .solid(Stop(color: .white, alpha: alpha * cool))))
        }
        if particle.kind == .comet {
            shapes.append(.disc(head, particle.size * 3.4, .solid(Stop(color: color, alpha: alpha * 0.22))))
        }
        return shapes
    }
}

/// One frame's soft fills, in draw order, for the Metal renderer, and how much of the frame they cover. A frame is a pure
/// function of the script and show time, the same one `EffectRenderer.draw` evaluates.
struct EffectFramePlan: Sendable {
    /// Back-layer glows (normal blending), then the light layer (added light).
    var back: [EffectSoftShape] = []
    var light: [EffectSoftShape] = []
    /// The scene's shake offset at this time.
    var offset: CGVector = .zero
    /// Live particles this plan draws, and live particles it leaves to the Canvas renderer.
    var covered = 0
    var uncovered = 0

    /// Whether the GPU can draw every glow and every light-layer particle of `script`, so a frame can be split into Canvas
    /// below (backdrop, screen flashes), this plan, and Canvas above (front layer, vignettes, the message) with the exact
    /// back-to-front order of `EffectRenderer.draw`. False when the script has no soft fills at all (no layer to add).
    static func coversSoftLayers(of script: EffectScript) -> Bool {
        guard !(script.back.isEmpty && script.light.isEmpty) else { return false }  // nothing for the GPU to draw
        return script.back.allSatisfy { $0.kind == .glow } && script.light.allSatisfy { [.spark, .comet, .flash].contains($0.kind) }
    }

    static func build(_ script: EffectScript, at time: TimeInterval) -> Self {
        var plan = Self()
        plan.offset = EffectRenderer.shakeOffset(script, at: time)
        for (index, raw) in script.back.enumerated() {
            let particle = EffectRenderer.organic(raw, index: index, at: time, variation: script.variation)
            let age = time - particle.delay
            guard age >= 0, age <= particle.life else { continue }
            if particle.kind == .glow {
                plan.back += EffectSoftShape.glow(particle, progress: age / particle.life, center: particle.position(at: age))
                plan.covered += 1
            } else {
                plan.uncovered += 1
            }
        }
        for (index, raw) in script.light.enumerated() {
            let particle = EffectRenderer.organic(raw, index: 10_000 + index, at: time, variation: script.variation)
            let age = time - particle.delay
            guard age >= 0, age <= particle.life else { continue }
            let progress = age / particle.life, head = particle.position(at: age)
            switch particle.kind {
            case .spark, .comet:
                plan.light += EffectSoftShape.spark(particle, index: index, time: time, age: age, progress: progress, head: head,
                                                    lights: script.lights)
                plan.covered += 1
            case .flash:
                plan.light += EffectSoftShape.flash(particle, progress: progress, center: head)
                plan.covered += 1
            default:
                plan.uncovered += 1
            }
        }
        for particle in script.front where time >= particle.delay && time - particle.delay <= particle.life { plan.uncovered += 1 }
        return plan
    }
}
