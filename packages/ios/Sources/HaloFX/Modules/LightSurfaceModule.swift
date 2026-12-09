import Foundation

/// Light & Surface: per-pixel passes on the composed effect (distortion, generated volumes and rings, colour) drawn by
/// Metal stitchable shaders in `Shaders/EffectPasses.metal`. A pass is pure data in the script, uniforms are evaluated at the
/// frame's time, so frames stay a pure function of time and passes draw no random numbers.
struct EffectPass: Sendable, Equatable {
    enum Kind: String, Sendable, Decodable, CaseIterable {
        /// Distortion of the layer under the pass.
        case swirl, lens, shockwave, ripple, shimmer
        /// Generated light: fog volume, SDF ring with a plasma edge, sky gradient.
        case fog, ring, sky
        /// Colour on the effect layer.
        case tint, dissolve

        enum Stage { case distort, generateBehind, generateFront, color }

        var stage: Stage {
            switch self {
            case .swirl, .lens, .shockwave, .ripple, .shimmer: .distort
            case .fog, .sky: .generateBehind
            case .ring: .generateFront
            case .tint, .dissolve: .color
            }
        }

        /// The `kind` argument each shader switches on.
        var shaderIndex: Float {
            switch self {
            case .swirl, .fog, .tint: 0
            case .lens, .ring, .dissolve: 1
            case .shockwave, .sky: 2
            case .ripple: 3
            case .shimmer: 4
            }
        }
    }

    enum Target: String, Sendable, Decodable {
        /// The effect's own layer (every tier).
        case effect
        /// The timeline behind the effect, through the host hook (Tier 2 and up; otherwise falls back to `effect`).
        case timeline
    }

    var kind: Kind
    var target: Target = .effect
    var center: CGPoint
    /// Points: swirl/lens/shimmer extent, shockwave front, ring radius, fog region (0 = whole stage).
    var radius: EffectCurve
    /// 0…1 typical: swirl turns (×π), lens mass, shockwave push, fog density, ring brightness, dissolve progress.
    var strength: EffectCurve
    /// Points: shockwave thickness, ring thickness, ripple wavelength, noise cell size.
    var width: Double = 24
    var colorA: SIMD4<Float> = [1, 1, 1, 1]
    var colorB: SIMD4<Float> = [0, 0, 0, 0]
    var seed: Float = 0
    /// While the pass runs (outside it the pass is off and costs nothing).
    var start: Double
    var end: Double
    /// Never dropped under degradation; replaced by `substitute` when the tier can't run it.
    var identity = false
    var substitute: Substitute?

    enum Substitute: String, Sendable, Decodable {
        /// Drawn expanding rings (the closed-form `ring` kind) where the pass would have been.
        case rings
    }

    func isActive(at t: Double) -> Bool { t >= start && t <= end }

    /// How far the shader may sample from a pixel (SwiftUI needs a bound for distortion passes).
    func maxSampleOffset(at t: Double) -> CGFloat {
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
struct EffectPassSpec: Sendable, Decodable {
    let pass: EffectPass.Kind
    var target: EffectPass.Target?
    /// Screen fractions.
    var at: [Double]?
    /// Design points (or a curve, or a ref).
    var radius: EffectParam?
    var strength: EffectParam?
    var width: Double?
    var colors: [EffectRecipe.RGB]?
    var start: EffectTimeRef?
    var end: EffectTimeRef?
    var identity: Bool?
    var substitute: EffectPass.Substitute?
    /// Registers `radius` under this name so other blocks can `ref` it.
    var name: String?
}

extension EffectStage {
    /// Adds a pass from its recipe form. Times resolve against the timeline; sizes are design points × `scale`.
    mutating func pass(_ spec: EffectPassSpec, index: Int) {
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
    mutating func fitPasses(to tier: EffectTier, shadersAvailable: Bool) {
        self.tier = tier
        if !tier.allowsHostHook {
            for index in passes.indices where passes[index].target == .timeline { passes[index].target = .effect }
        }
        let ordered = passes.enumerated().sorted { a, b in
            a.element.identity != b.element.identity ? a.element.identity : a.offset < b.offset
        }
        let limit = shadersAvailable ? tier.passLimit : 0
        let kept = Set(ordered.prefix(limit).map(\.offset))
        for (index, pass) in passes.enumerated() where !kept.contains(index) {
            guard pass.substitute == .rings else { continue }
            let c = EffectColor(red: Double(pass.colorA.x), green: Double(pass.colorA.y), blue: Double(pass.colorA.z))
            let r = max(12, pass.radius.value(at: (pass.start + pass.end) / 2))
            for k in 0..<3 {
                light.append(.init(kind: .ring, color: c, origin: pass.center, velocity: .zero,
                                   delay: pass.start + Double(k) * 0.12, life: max(0.3, min(1.2, pass.end - pass.start)),
                                   size: r * (1 + 0.25 * Double(k))))
            }
        }
        passes = passes.enumerated().filter { kept.contains($0.offset) }.map(\.element)
    }
}
