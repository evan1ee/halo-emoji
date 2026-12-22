#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Light & Surface: per-pixel passes on the composed effect (distortion, generated volumes and rings, colour) drawn by
/// Metal stitchable shaders in `Shaders/EffectPasses.metal`. A pass is pure data in the script, uniforms are evaluated at the
/// frame's time, so frames stay a pure function of time and passes draw no random numbers.
package struct EffectPass: Sendable, Equatable {
    package enum Kind: String, Sendable, Decodable, CaseIterable {
        /// Distortion of the layer under the pass.
        case swirl, lens, shockwave, ripple, shimmer
        /// Generated light: fog volume, SDF ring with a plasma edge, sky gradient.
        case fog, ring, sky
        /// Colour on the effect layer.
        case tint, dissolve
        /// Colour grade (capability C7): each pixel keeps its luminance and moves toward the tint's hue by `strength`, so a
        /// white tint drains the scene to grey and a blue one makes it cold, without flattening its light and shade.
        case grade
        /// Bloom: the light layer spreads into a soft halo. Drawn by the renderer (a blurred additive copy of the light
        /// layer), not by a shader, so it needs no compiled shaders and is drawn wherever the light layer is.
        case bloom

        package enum Stage { case distort, generateBehind, generateFront, color, light }

        package var stage: Stage {
            switch self {
            case .swirl, .lens, .shockwave, .ripple, .shimmer: .distort
            case .fog, .sky: .generateBehind
            case .ring: .generateFront
            case .tint, .dissolve, .grade: .color
            case .bloom: .light
            }
        }

        /// The `kind` argument each shader switches on.
        package var shaderIndex: Float {
            switch self {
            case .swirl, .fog, .tint: 0
            case .lens, .ring, .dissolve: 1
            case .shockwave, .sky, .grade: 2
            case .ripple: 3
            case .shimmer: 4
            case .bloom: 0
            }
        }
    }

    package enum Target: String, Sendable, Decodable {
        /// The effect's own layer (every tier).
        case effect
        /// The timeline behind the effect, through the host hook (Tier 2 and up; otherwise falls back to `effect`).
        case timeline
    }

    package var kind: Kind
    package var target: Target = .effect
    package var center: CGPoint
    /// Where the centre is while the pass runs, from `start`, when it is attached to something that moves; `nil` stays at
    /// `center` (`visual.sceneAnchors`).
    package var centerPath: ParticleTrack?
    package var planeDepth: Double?
    /// Points: swirl/lens/shimmer extent, shockwave front, ring radius, fog region (0 = whole stage).
    package var radius: EffectCurve
    /// 0…1 typical: swirl turns (×π), lens mass, shockwave push, fog density, ring brightness, dissolve progress.
    package var strength: EffectCurve
    /// Points: shockwave thickness, ring thickness, ripple wavelength, noise cell size.
    package var width: Double = 24
    package var colorA: SIMD4<Float> = [1, 1, 1, 1]
    package var colorB: SIMD4<Float> = [0, 0, 0, 0]
    package var seed: Float = 0
    /// While the pass runs (outside it the pass is off and costs nothing).
    package var start: Double
    package var end: Double
    /// Never dropped under degradation; replaced by `substitute` when the tier can't run it.
    package var identity = false
    package var substitute: Substitute?

    package enum Substitute: String, Sendable, Decodable {
        /// Drawn expanding rings (the closed-form `ring` kind) where the pass would have been.
        case rings
    }

    package func isActive(at t: Double) -> Bool { t >= start && t <= end }

    package func center(at t: Double) -> CGPoint { centerPath?.point(at: t - start) ?? center }

    /// How far the shader may sample from a pixel (SwiftUI needs a bound for distortion passes).
    package func maxSampleOffset(at t: Double) -> CGFloat {
        let r = radius.value(at: t), s = abs(strength.value(at: t))
        return switch kind {
        case .swirl: CGFloat(r * 2)
        case .lens: CGFloat(r * 2)
        case .shockwave: CGFloat(s * width + 2)
        case .ripple, .shimmer: CGFloat(s + 2)
        default: 0
        }
    }
}

/// The recipe form of a pass (`passes` key).
package struct EffectPassSpec: Sendable, Decodable {
    package let pass: EffectPass.Kind
    package var target: EffectPass.Target?
    /// Screen fractions.
    package var at: [Double]?
    /// Design points (or a curve, or a ref).
    package var radius: EffectParam?
    package var strength: EffectParam?
    package var width: Double?
    package var colors: [EffectRecipe.RGB]?
    package var start: EffectTimeRef?
    package var end: EffectTimeRef?
    package var identity: Bool?
    package var substitute: EffectPass.Substitute?
    /// Registers `radius` under this name so other blocks can `ref` it.
    package var name: String?
    /// Names the events that fire as the radius reaches each character: `<emits>.<character>` (`timeline.events`).
    package var emits: String?
}

extension EffectStage {
    /// Adds a pass from its recipe form. Times resolve against the timeline; sizes are design points × `scale`.
    package mutating func pass(_ spec: EffectPassSpec, index: Int) {
        let timeline = script.timeline
        let radius = (spec.radius ?? .number(0)).resolve(timeline, named: namedCurves, unit: scale)
        let strength = (spec.strength ?? .number(1)).resolve(timeline, named: namedCurves)
        let at = spec.at.flatMap { $0.count == 2 ? CGPoint(x: width * $0[0], y: height * $0[1]) : nil }
            ?? CGPoint(x: width / 2, y: height / 2)
        func rgba(_ c: EffectRecipe.RGB?) -> SIMD4<Float>? { c.map { [Float($0.r), Float($0.g), Float($0.b), Float($0.a)] } }
        let curveEnd = max(radius.end, strength.end)
        var pass = EffectPass(kind: spec.pass, target: spec.target ?? .effect, center: at, radius: radius, strength: strength,
                              start: spec.start.map(timeline.resolve) ?? 0,
                              end: spec.end.map(timeline.resolve) ?? (curveEnd > 0 ? curveEnd : EffectLimits.maximumDuration))
        pass.width = (spec.width ?? 24) * scale
        pass.colorA = rgba(spec.colors?.first) ?? pass.colorA
        pass.colorB = rgba(spec.colors?.dropFirst().first) ?? pass.colorB
        // Passes never draw from the random stream: the seed derives from the stage's state and the pass's index.
        pass.seed = Float(EffectNoise.derive(UInt64(index) &+ 0x5EED, UInt64(script.passes.count)) % 9973)
        pass.identity = spec.identity ?? false
        pass.substitute = spec.substitute
        if let name = spec.name { namedCurves[name] = radius }
        script.passes.append(pass)
    }
}

extension EffectScript {
    /// Fits the passes to `tier`: identity passes first, at most `tier.passLimit` of them, timeline targets only where the host
    /// hook is allowed. A dropped pass with a substitute leaves its substitute behind, so the effect stays recognisable. Without
    /// shaders (`shadersAvailable`, a runtime fact) no pass is kept.
    package mutating func fitPasses(to tier: EffectTier, shadersAvailable: Bool) {
        self.tier = tier
        if !tier.allowsHostHook {
            for index in passes.indices where passes[index].target == .timeline { passes[index].target = .effect }
        }
        let ordered = passes.enumerated().sorted { a, b in
            a.element.identity != b.element.identity ? a.element.identity : a.offset < b.offset
        }
        // Shader passes share the tier's pass limit (none without compiled shaders). Bloom is drawn by the renderer, so it
        // needs no shaders and does not take a shader slot: the first bloom is kept at every tier, and the quality governor
        // drops it under load unless it is the effect's identity.
        let limit = shadersAvailable ? tier.passLimit : 0
        let shaderPasses = ordered.filter { $0.element.kind.stage != .light }
        var kept = Set(shaderPasses.prefix(limit).map(\.offset))
        if let bloom = ordered.first(where: { $0.element.kind == .bloom }) { kept.insert(bloom.offset) }
        for (index, pass) in passes.enumerated() where !kept.contains(index) {
            guard pass.substitute == .rings else { continue }
            let c = EffectColor(red: Double(pass.colorA.x), green: Double(pass.colorA.y), blue: Double(pass.colorA.z))
            let r = max(12, pass.radius.value(at: (pass.start + pass.end) / 2))
            for k in 0..<3 {
                let delay = pass.start + Double(k) * 0.12, life = max(0.3, min(1.2, pass.end - pass.start))
                var ring = Particle(kind: .ring, color: c, origin: pass.center, velocity: .zero, delay: delay, life: life,
                                    size: r * (1 + 0.25 * Double(k)))
                if let path = pass.centerPath {
                    let samples = Int((life / path.step).rounded(.up))
                    ring.motion = .track(ParticleTrack(step: path.step, points: (0...samples).map { pass.center(at: delay + Double($0) * path.step) }))
                }
                light.append(ring)
            }
        }
        passes = passes.enumerated().filter { kept.contains($0.offset) }.map(\.element)
    }
}
