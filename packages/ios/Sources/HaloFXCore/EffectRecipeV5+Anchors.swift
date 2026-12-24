#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// `visual.layerAnchors`: a Schema 5 layer born at a character or an event, carried along by a character, or drawn to one as
/// it moves. Resolved once when the show is built, against the solved character tracks, so a frame stays a pure function of
/// time: births move the closed-form path, and only a moving reference bakes a `ParticleTrack`, as a force field does.
extension EffectRecipeV5 {
    package struct LayerAnchorSpec: Sendable, Equatable {
        /// `emitter.at` when it names a character or an event.
        package var emitter: FXAnchor?
        /// `emitter.follow`: the particles keep their place relative to the character for life.
        package var follow = false
        /// `motion.to` when it names a character or an event.
        package var target: FXAnchor?

        package var isEmpty: Bool { emitter == nil && target == nil && !follow }

        /// The field to point at when a layer cannot be attached at all.
        var field: String { emitter == nil && target != nil ? "motion/to" : "emitter/at" }

        /// What is asked for that could not play as written (S5), as `(path, message)`.
        func problems(of layer: EffectRecipe.Layer, forceField: String?) -> [(String, String)] {
            var out: [(String, String)] = []
            if emitter != nil {
                if layer.kind == "stroke" { out.append(("emitter/at", "a `stroke` is drawn at its `points`, not at its emitter")) }
                if layer.lit == true { out.append(("emitter/at", "a `lit` beam lights dust from a fixed place")) }
                if layer.figureEight?.center != nil { out.append(("emitter/at", "`figureEight.center` already says where the particles are")) }
            }
            if follow {
                let placed = layer.spring != nil || layer.homing != nil || layer.bezier != nil || layer.bounce != nil
                if case .character = emitter {} else { out.append(("emitter/follow", "only a character can be followed")) }
                if placed { out.append(("emitter/follow", "this motion names a place on the stage, so it cannot move with a character")) }
                if layer.glide != nil { out.append(("emitter/follow", "a gliding plate falls through the air, not with a character")) }
                if layer.kind == "bolt" { out.append(("emitter/follow", "a `bolt` keeps the path it struck")) }
                if forceField != nil { out.append(("emitter/follow", "a force field carries these particles; anchor the field instead")) }
            }
            if target != nil, forceField != nil { out.append(("motion/to", "a force field carries these particles, so they cannot be drawn to a target")) }
            return out
        }
    }

    /// Where a pass or a grown shape stands when a character or an event says so (`visual.sceneAnchors`). A pass keeps its
    /// centre on the character; a shape is placed once, where the character is at the moment the shape appears.
    package struct SceneAnchorSpec: Sendable, Equatable {
        package var at: FXAnchor?
        package var from: FXAnchor?
        package var to: FXAnchor?

        package var all: [(key: String, anchor: FXAnchor)] {
            [("at", at), ("from", from), ("to", to)].compactMap { key, anchor in anchor.map { (key, $0) } }
        }
    }

    /// Takes `at`, `from` and `to` out of a pass's or a shape's JSON where they name a character or an event.
    static func takeSceneAnchors(_ block: inout [String: Any]) -> SceneAnchorSpec {
        var spec = SceneAnchorSpec()
        for (key, path) in [("at", \SceneAnchorSpec.at), ("from", \.from), ("to", \.to)] {
            guard block[key] is [String: Any], let anchor = anchor(block[key]) else { continue }
            spec[keyPath: path] = anchor
            block[key] = anchorPlaceholder
        }
        return spec
    }

    /// Why a pass that names a character or an event could not play as written (S5).
    static func anchorProblem(of pass: EffectPassSpec) -> String? {
        switch pass.pass {
        case .swirl, .lens, .shockwave, .ripple, .ring: nil
        case .fog, .shimmer:
            if case let .number(r) = pass.radius ?? .number(0), r <= 0 { "`\(pass.pass.rawValue)` without a `radius` covers the whole stage, so it has no centre" } else { nil }
        case .sky, .tint, .dissolve, .grade, .bloom: "`\(pass.pass.rawValue)` covers the whole stage, so it has no centre"
        }
    }

    /// The anchored places each grown shape reads.
    static func anchorKeys(of shape: ShapeGrowthModule.Shape) -> Set<String> {
        switch shape {
        case .branch, .helix: ["from", "to"]
        case .fragments, .ring, .bloom, .unfold: ["at"]
        case .morph: []
        }
    }

    /// Step of a pass's track. A distortion shows a centre that is a few points off, and there are at most a handful of
    /// tracks, so it is four times finer than the characters' own: within a point even where a key changes speed at once.
    static let passStep = 1.0 / 240

    /// Gives a pass that was just added its anchored centre, tracked while it runs.
    static func attach(_ pass: inout EffectPass, to anchor: FXAnchor, on stage: EffectStage, events: [String: (t: Double, x: Double, y: Double)]) {
        func at(_ t: Double) -> CGPoint {
            anchor.resolve(at: t, characters: stage.script.characters, events: events, width: stage.width, height: stage.height)
        }
        pass.center = at(pass.start)
        guard case let .character(id, _, _, _) = anchor else { return }
        pass.planeDepth = stage.script.characters.first { $0.id == id }?.planeDepth
        let samples = max(1, Int(((min(pass.end, EffectLimits.maximumDuration) - pass.start) / passStep).rounded(.up)))
        pass.centerPath = ParticleTrack(step: passStep, points: (0...samples).map { at(pass.start + Double($0) * passStep) })
    }

    /// Keeps the blades added since `marks` on the character they opened on.
    static func carry(bladesSince marks: [Int], on anchor: FXAnchor, _ stage: inout EffectStage, events: [String: (t: Double, x: Double, y: Double)]) {
        guard case .character = anchor else { return }
        let (characters, width, height) = (stage.script.characters, stage.width, stage.height)
        func carried(_ particles: inout [EffectScript.Particle], from first: Int) {
            guard first < particles.count else { return }
            // As fine as a pass's path, so a sudden start does not leave the wings behind; the blades share one track.
            let step = passStep
            let delay = particles[first].delay, samples = max(1, Int((particles[first].life / step).rounded(.up)))
            let track = ParticleTrack(step: step, points: (0...samples).map {
                anchor.resolve(at: delay + Double($0) * step, characters: characters, events: events, width: width, height: height)
            })
            for i in first..<particles.count { particles[i].motion = .track(track) }
        }
        carried(&stage.script.back, from: marks[0])
        carried(&stage.script.light, from: marks[1])
        carried(&stage.script.front, from: marks[2])
    }

    /// A shape with its anchored places filled in, as they are when it appears.
    static func place(_ shape: ShapeGrowthModule.Block, _ spec: SceneAnchorSpec, on stage: EffectStage,
                      events: [String: (t: Double, x: Double, y: Double)]) -> ShapeGrowthModule.Block {
        var block = shape
        let time = (shape.shape == .fragments ? shape.release ?? shape.delay : shape.delay).map { stage.time($0) } ?? 0
        func point(_ anchor: FXAnchor) -> [Double] {
            let p = anchor.resolve(at: time, characters: stage.script.characters, events: events, width: stage.width, height: stage.height)
            return [p.x / stage.width, p.y / stage.height]
        }
        if let at = spec.at { block.at = point(at) }
        if let from = spec.from { block.from = point(from) }
        if let to = spec.to { block.to = point(to) }
        return block
    }

    /// Where an unresolved anchor stands while its layer is spawned, as stage fractions.
    static let anchorPlaceholder = [0.5, 0.5]

    /// Takes the anchors out of a layer's JSON, leaving the plain points the shared layer parser reads. An anchor that cannot
    /// be read stays, so the layer is refused rather than played somewhere else.
    static func takeAnchors(_ layer: inout [String: Any]) -> LayerAnchorSpec {
        var spec = LayerAnchorSpec()
        if var emitter = layer["emitter"] as? [String: Any] {
            spec.follow = emitter.removeValue(forKey: "follow") as? Bool ?? false
            if emitter["at"] is [String: Any], let at = anchor(emitter["at"]) {
                spec.emitter = at
                emitter["at"] = anchorPlaceholder
            }
            layer["emitter"] = emitter
        }
        if var motion = layer["motion"] as? [String: Any], motion["to"] is [String: Any], let to = anchor(motion["to"]) {
            spec.target = to
            motion["to"] = anchorPlaceholder
            layer["motion"] = motion
        }
        return spec
    }

    /// A layer's anchors resolved on one stage.
    struct LayerAnchors {
        enum Place {
            case fixed(CGPoint)
            case moving(ParticleTrack)

            func at(_ time: Double) -> CGPoint {
                switch self {
                case let .fixed(point): point
                case let .moving(track): track.point(at: time)
                }
            }
        }

        /// The step character tracks are solved at, so a followed particle keeps up with every move.
        static let step = 1.0 / 60

        let home: Place?
        let target: Place?
        let follow: Bool
        let placeholder: CGPoint

        /// `until` is the last moment any of the layer's particles is alive.
        init?(_ spec: LayerAnchorSpec, until end: Double, on stage: EffectStage, events: [String: (t: Double, x: Double, y: Double)]) {
            guard !spec.isEmpty else { return nil }
            func place(_ anchor: FXAnchor) -> Place {
                func at(_ t: Double) -> CGPoint {
                    anchor.resolve(at: t, characters: stage.script.characters, events: events, width: stage.width, height: stage.height)
                }
                guard case .character = anchor else { return .fixed(at(0)) }
                let last = Int((min(end, EffectLimits.maximumDuration) / Self.step).rounded(.up)) + 1
                return .moving(ParticleTrack(step: Self.step, points: (0...max(1, last)).map { at(Double($0) * Self.step) }))
            }
            home = spec.emitter.map(place)
            target = spec.target.map(place)
            follow = spec.follow
            placeholder = CGPoint(x: stage.width * anchorPlaceholder[0], y: stage.height * anchorPlaceholder[1])
        }

        /// `particle` born at its anchor, and baked when the thing it follows or chases moves.
        func attach(_ particle: EffectScript.Particle) -> EffectScript.Particle {
            var p = particle
            let birth = home?.at(p.delay) ?? placeholder
            if home != nil { p.translate(dx: birth.x - placeholder.x, dy: birth.y - placeholder.y) }
            if case let .fixed(point)? = target { p.aim(at: point) }
            var chased: ParticleTrack?, carried: ParticleTrack?
            if case let .moving(track)? = target { chased = track }
            if follow, case let .moving(track)? = home { carried = track }
            guard chased != nil || carried != nil else { return p }

            // Sway and bob are added when the track is drawn, so they are left out of it.
            var free = p
            (free.sway, free.bob) = (0, 0)
            // The last sample is the particle's last moment, so what is drawn to a character ends on it.
            let spans = max(1, Int((p.life / Self.step).rounded(.up)))
            let step = p.life / Double(spans)
            let points = (0...spans).map { k -> CGPoint in
                let age = Double(k) * step, now = p.delay + age
                if let chased { free.aim(at: chased.point(at: now)) }
                var point = free.position(at: age)
                if let carried {
                    let here = carried.point(at: now)
                    point.x += here.x - birth.x
                    point.y += here.y - birth.y
                }
                return point
            }
            p.motion = .track(ParticleTrack(step: step, points: points))
            return p
        }
    }
}

extension EffectScript.Particle {
    /// Moves where the particle starts. Places it names on the stage (a target, a floor) stay where they are.
    fileprivate mutating func translate(dx: Double, dy: Double) {
        func moved(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + dx, y: p.y + dy) }
        origin = moved(origin)
        points = points.map(moved)
        switch motion {
        case let .orbital(center, startRadius, radialVelocity, angularVelocity):
            motion = .orbital(center: moved(center), startRadius: startRadius, radialVelocity: radialVelocity, angularVelocity: angularVelocity)
        case let .figureEight(center, radiusX, radiusY, rate):
            motion = .figureEight(center: moved(center), radiusX: radiusX, radiusY: radiusY, rate: rate)
        default: break
        }
    }

    /// Points a motion that ends somewhere at `target`.
    fileprivate mutating func aim(at target: CGPoint) {
        switch motion {
        case let .spring(_, stiffness, damping): motion = .spring(target: target, stiffness: stiffness, damping: damping)
        case let .homing(_, arcHeight): motion = .homing(target: target, arcHeight: arcHeight)
        case let .bezier(control1, control2, _): motion = .bezier(control1: control1, control2: control2, target: target)
        default: break
        }
    }
}
