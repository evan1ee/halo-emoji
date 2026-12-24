#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// `visual.chains` (registry 25, ADR-0038): its spec, parsing and checks, how a chain hangs on characters, and how a character
/// hangs on a chain.
extension EffectRecipeV5 {
    package struct ChainSpec: Sendable {
        package struct Push: Sendable {
            package var t: RecipeTimeRef
            package var angle: Double
            package var speed: Double
        }
        package var look: EffectScript.Particle.Chain.Look
        package var at: FXAnchor
        package var to: FXAnchor?
        package var carries: String?
        package var grip: CGPoint?
        package var length: EffectParam
        package var links = 12
        package var angle: Double?
        package var gravity = 700.0
        package var drag = 0.6
        package var stiffness = 0.0
        package var wag: (amplitude: Double, rate: Double)?
        package var pushes: [Push] = []
        package var release: RecipeTimeRef?
        package var forceField: String?
        package var collides: [String] = []
        package var colors: [EffectColor] = []
        package var width: Double?
        package var taper: Double?
        package var front = false
        package var mask: String?
        package var start: RecipeTimeRef?
        package var end: RecipeTimeRef?

        var holder: String? { if case let .character(id, _, _, _) = at { id } else { nil } }
    }

    static func parseChains(_ visual: [String: Any]) -> [ChainSpec] {
        (visual["chains"] as? [[String: Any]] ?? []).compactMap { d in
            guard let look = (d["look"] as? String).flatMap(EffectScript.Particle.Chain.Look.init(rawValue:)), let at = anchor(d["at"]),
                  let length = param(d["length"]) else { return nil }
            var spec = ChainSpec(look: look, at: at, to: anchor(d["to"]), length: length)
            if let held = d["carries"] as? [String: Any] {
                spec.carries = held["character"] as? String
                spec.grip = point(held["offset"]).map { CGPoint(x: $0[0], y: $0[1]) }
            }
            spec.links = min(max((d["links"] as? NSNumber)?.intValue ?? spec.links, 2), 32)
            spec.angle = num(d["angle"])
            spec.gravity = num(d["gravity"]) ?? spec.gravity
            spec.drag = num(d["drag"]) ?? spec.drag
            spec.stiffness = num(d["stiffness"]) ?? 0
            if let wag = d["wag"] as? [String: Any], let a = num(wag["amplitude"]), let r = num(wag["rate"]) { spec.wag = (a, r) }
            spec.pushes = (d["pushes"] as? [[String: Any]] ?? []).map { .init(t: timeRef($0["t"]), angle: num($0["angle"]) ?? 0, speed: num($0["speed"]) ?? 0) }
            spec.release = d["release"].map(timeRef)
            spec.forceField = d["forceField"] as? String
            spec.collides = d["collides"] as? [String] ?? []
            spec.colors = (d["colors"] as? [Any] ?? []).compactMap(parseColor)
            (spec.width, spec.taper) = (num(d["width"]), num(d["taper"]))
            spec.front = d["layer"] as? String == "front"
            spec.mask = d["mask"] as? String
            (spec.start, spec.end) = (d["start"].map(timeRef), d["end"].map(timeRef))
            return spec
        }
    }

    /// Mirrors the chains part of tools/spec-check/src/semantic.mjs.
    func checkChains(_ check: SceneChecks, masked: (String?, String) -> Void, stopped: ([String], String) -> Void) {
        var carried = Set<String>()
        for (i, c) in scene.chains.enumerated() {
            let path = "/visual/chains/\(i)"
            masked(c.mask, path)
            stopped(c.collides, path)
            check.anchor(c.at, "\(path)/at")
            if let to = c.to { check.anchor(to, "\(path)/to") }
            check.param(c.length, "\(path)/length")
            if let field = c.forceField, !visualForceFields.contains(where: { $0.id == field }) { check.report("\(path)/forceField: unknown force field `\(field)` (S3)") }
            for (k, push) in c.pushes.enumerated() { check.time(push.t, "\(path)/pushes/\(k)/t") }
            for (key, ref) in [("release", c.release), ("start", c.start), ("end", c.end)] { if let ref { check.time(ref, "\(path)/\(key)") } }
            if c.colors.count > 2 { check.report("\(path)/colors: a chain shows two colours, at its held end and at its free one (S5)") }
            if c.to != nil {
                if c.angle != nil { check.report("\(path)/angle: with two held ends it hangs between them (S5)") }
                if c.stiffness > 0 { check.report("\(path)/stiffness: only a chain with a free end can stand out (S5)") }
                if c.carries != nil { check.report("\(path)/carries: with `to`, no end is free to carry anything (S5)") }
            }
            if c.wag != nil, c.stiffness <= 0 { check.report("\(path)/wag: only a chain with `stiffness` can beat (S5)") }
            guard let id = c.carries else { continue }
            check.anchor(.character(id: id, offsetX: 0, offsetY: 0), "\(path)/carries")
            if !carried.insert(id).inserted { check.report("\(path)/carries: `\(id)` already hangs on another chain (S5)") }
            if c.start != nil || c.end != nil { check.report("\(path): a chain that carries a character lasts as long as it does, without `start` or `end` (S5)") }
            if let ch = characters.first(where: { $0.id == id }) {
                if ch.rotation ?? 0 != 0 || (ch.keyframes ?? []).contains(where: { $0.at != nil || $0.rotation != nil }) {
                    check.report("\(path)/carries: the chain places and turns `\(id)`, so it cannot have a `rotation` or keys with `at` (S5)")
                }
            }
            var above = c.holder, seen: Set<String> = [id]
            while let next = above {
                if !seen.insert(next).inserted { check.report("\(path)/carries: `\(id)` would hang from itself (S5)"); break }
                above = scene.chains.first { $0.carries == next }?.holder
            }
        }
    }

    // MARK: Compiling

    /// Where `offset` (stage fractions from the middle of the character as it is in `drawn`) is at `t`, and how far it has turned.
    /// From a `part` of its artwork, if one is named.
    private static func hold(_ track: CharacterTrack, as drawn: CharacterKeyframe?, _ offset: CGPoint, _ part: EmojiPart? = nil, at t: Double, _ stage: EffectStage) -> ChainSolver.Hold? {
        guard let drawn, let pose = track.pose(at: min(max(t, track.start), track.end)) else { return nil }
        let flipped = pose.flipX != drawn.flipX
        func grown(_ now: Double, _ then: Double) -> Double { abs(then) > 1e-6 ? now / then : 1 }
        let x = offset.x * stage.width * grown(pose.scaleX, drawn.scaleX) * (flipped ? -1 : 1), y = offset.y * stage.height * grown(pose.scaleY, drawn.scaleY)
        let c = cos(pose.rotation), s = sin(pose.rotation), reach = part.map { pose.reach(to: $0, on: CGSize(width: stage.width, height: stage.height)) } ?? .zero
        return .init(CGPoint(x: pose.x * stage.width + reach.x + x * c - y * s, y: pose.y * stage.height + reach.y + x * s + y * c), turn: pose.rotation, mirrored: flipped)
    }

    /// Where a character is held when the recipe does not say: near the edge of its glyph.
    private static func grip(_ spec: ChainSpec, _ track: CharacterTrack, _ stage: EffectStage) -> CGPoint {
        spec.grip ?? CGPoint(x: 0, y: (spec.gravity < 0 ? 0.36 : -0.36) * 96 * stage.scale * (track.keyframes.first?.scaleY ?? 1) / stage.height)
    }

    /// The character without its entrance, expressions and jelly. Chains are worked out on a cast of these: popping in or
    /// making a face is not a pull. The ends are drawn where the characters really are.
    private static func bare(_ track: CharacterTrack) -> CharacterTrack {
        var t = track
        (t.enterStyle, t.exitStyle, t.expressions, t.wobbles) = (.none, .none, [], [])
        return t
    }

    private func solver(_ spec: ChainSpec, index: Int, _ context: SceneContext, world: CollisionWorld) -> ChainSolver {
        let stage = context.stage, s = stage.scale, cast = stage.script.characters
        func track(_ id: String?) -> CharacterTrack? { id.flatMap { id in cast.first { $0.id == id } } }
        let holder = track(spec.holder), load = track(spec.carries)
        let start = load?.start ?? context.time(spec.start) ?? holder?.start ?? 0
        let last = cast.map(\.end).max() ?? start + 3
        let end = min(max(load?.end ?? context.time(spec.end) ?? last, start + ChainSolver.step), EffectLimits.maximumDuration)

        /// An end, sampled as often as the chain is and read between samples.
        func sampled(_ anchor: FXAnchor) -> (Double) -> ChainSolver.Hold {
            guard case let .character(id, dx, dy, part) = anchor, let track = track(id) else {
                let fixed = ChainSolver.Hold(context.point(anchor, start))
                return { _ in fixed }
            }
            let count = Int(((end - start) / ChainSolver.step).rounded(.up)) + 1
            let holds = (0...count).map { Self.hold(track, as: track.keyframes.first, CGPoint(x: dx, y: dy), part, at: start + Double($0) * ChainSolver.step, stage) ?? .init(context.point(anchor, start)) }
            return { t in
                let u = min(max((t - start) / ChainSolver.step, 0), Double(count)), i = min(Int(u), count - 1), f = u - Double(i), a = holds[i], b = holds[i + 1]
                return .init(CGPoint(x: a.point.x + (b.point.x - a.point.x) * f, y: a.point.y + (b.point.y - a.point.y) * f), turn: a.turn + (b.turn - a.turn) * f, mirrored: a.mirrored)
            }
        }
        var solver = ChainSolver(
            links: spec.links, length: context.curve(spec.length, unit: s) ?? .constant(100 * s), angle: spec.angle, gravity: spec.gravity * s, drag: spec.drag,
            stiffness: spec.stiffness, wag: spec.wag, release: context.time(spec.release), start: start, end: end, held: sampled(spec.at))
        solver.far = spec.to.map(sampled).map { held in { held($0).point } }
        solver.thickness = (spec.width ?? spec.look.width) * s / 2
        solver.world = world.only(spec.collides)
        solver.pushes = spec.pushes.compactMap { push in
            context.time(push.t).map { .init(time: $0, speed: EffectVector(dx: cos(push.angle) * push.speed * s, dy: sin(push.angle) * push.speed * s)) }
        }
        if let load {
            let grip = Self.grip(spec, load, stage), whole = hypot(grip.x * stage.width, grip.y * stage.height)
            let first = load.keyframes.first
            solver.load = whole < 1 ? { _ in 0 } : { t in
                guard let first, abs(first.scaleY) > 1e-6, let pose = load.pose(at: min(max(t, load.start), load.end)) else { return whole }
                return whole * abs(pose.scaleY / first.scaleY)
            }
        }
        if let field = spec.forceField.flatMap({ id in visualForceFields.first { $0.id == id } }) {
            let strength = field.strength?.resolve(context.timeline, named: stage.namedCurves, unit: 1)
            let flow = FlowFieldModule.Field(field.forces, stage: stage, seed: EffectNoise.derive(stage.seed, 0xC4A1_0000 + UInt64(index)))
            solver.wind = { p, t in
                let here = field.anchor.map { flow.centered(on: context.point($0, t)) } ?? flow, power = strength?.value(at: t) ?? 1
                let air = here.velocity(at: p, time: t), pull = here.acceleration(at: p)
                return (EffectVector(dx: air.dx * power, dy: air.dy * power), EffectVector(dx: pull.dx * power, dy: pull.dy * power), flow.coupling * min(1, abs(power)))
            }
        }
        return solver
    }

    /// The characters that hang on chains, where their chains take them. `act` plays the actions on a cast. Returns `base` with
    /// new keys for those that hang, ready to be acted on, and the cast every chain is worked out with.
    func hang(_ base: [CharacterTrack], on stage: EffectStage, events: [String: InteractionEvent],
              act: ([CharacterTrack]) -> [CharacterTrack]) -> (tracks: [CharacterTrack], still: [CharacterTrack]) {
        var waiting = scene.chains.enumerated().filter { $0.element.carries != nil }, out = base
        var trial = stage
        trial.script.timeline.events = events.mapValues(\.time)
        registerNamedCurves(on: &trial)
        trial.script.characters = act(base.map(Self.bare))
        while !waiting.isEmpty {
            // Whatever holds a chain is in place before what hangs on it.
            let next = waiting.firstIndex { item in !waiting.contains { $0.element.carries == item.element.holder } } ?? 0
            let (index, spec) = waiting.remove(at: next)
            guard let k = out.firstIndex(where: { $0.id == spec.carries }) else { continue }
            let context = SceneContext(stage: trial, events: events, timeline: trial.script.timeline, coords: events.mapValues { (t: $0.time, x: $0.x, y: $0.y) })
            let solver = solver(spec, index: index, context, world: collisionWorld(context)), path = solver.solve()
            let bare = Self.bare(out[k]), load = trial.script.characters[k], grip = Self.grip(spec, load, trial), drawn = bare.keyframes.first
            let rest = atan2(-grip.y * trial.height, -grip.x * trial.width), turns = path.load.first.map { _ in (solver.load?(solver.start) ?? 0) > 0.5 } ?? false
            var before = 0.0
            let keys = path.load.enumerated().compactMap { sample, middle -> CharacterKeyframe? in
                let t = min(solver.start + Double(sample) * ChainSolver.step, bare.end)
                guard var key = bare.pose(at: t).map({ CharacterKeyframe(time: t, x: middle.x / trial.width, y: middle.y / trial.height, scaleX: $0.scaleX, scaleY: $0.scaleY,
                                                                        rotation: 0, opacity: $0.opacity, flipX: $0.flipX, emoji: $0.emoji, ease: .linear) }) else { return nil }
                if turns {
                    let end = path.points[sample * path.joints + path.joints - 1], upright = key.flipX == drawn?.flipX ? rest : .pi - rest
                    let turn = atan2(middle.y - end.y, middle.x - end.x) - upright
                    // The nearest of the equal angles, so it never spins back between two samples.
                    before = turn + ((before - turn) / (2 * .pi)).rounded() * 2 * .pi
                    key.rotation = before
                }
                return key
            }
            guard !keys.isEmpty else { continue }
            out[k].keyframes = keys
            out[k].smoothPath = false
            trial.script.characters = act(out.map(Self.bare))
        }
        return (out, trial.script.characters)
    }

    /// `still` comes from `hang`.
    func compileChains(into stage: inout EffectStage, _ real: SceneContext, still: [CharacterTrack]) {
        var trial = stage
        trial.script.characters = still
        let context = SceneContext(stage: trial, events: real.events, timeline: real.timeline, coords: real.coords)
        let world = collisionWorld(context), cast = stage.script.characters
        for (index, spec) in scene.chains.enumerated() {
            let solver = solver(spec, index: index, context, world: world), path = solver.solve()
            let holder = cast.first { $0.id == spec.holder }, load = cast.first { $0.id == spec.carries }
            let grip = still.first { $0.id == spec.carries }.map { Self.grip(spec, $0, stage) } ?? .zero, samples = path.points.count / path.joints
            var points: [SIMD2<Float>] = [], opacity: [Float] = []
            points.reserveCapacity(path.points.count)
            for k in 0..<samples {
                let t = solver.start + Double(k) * ChainSolver.step, row = path.points[(k * path.joints)..<((k + 1) * path.joints)]
                // An entrance, an expression or an action moves what an end is fixed to: the chain goes along, less and less
                // toward its other end.
                func off(_ track: CharacterTrack?, _ offset: CGPoint, _ part: EmojiPart? = nil, _ from: SIMD2<Double>) -> SIMD2<Double> {
                    guard let track, let hand = Self.hold(track, as: still.first { $0.id == track.id }?.keyframes.first, offset, part, at: t, stage) else { return .zero }
                    return SIMD2(hand.point.x, hand.point.y) - from
                }
                var near = SIMD2<Double>.zero, away = near
                if case let .character(_, dx, dy, part) = spec.at, t < solver.release ?? .infinity { near = off(holder, CGPoint(x: dx, y: dy), part, row[row.startIndex]) }
                if case let .character(id, dx, dy, part)? = spec.to { away = off(cast.first { $0.id == id }, CGPoint(x: dx, y: dy), part, row[row.endIndex - 1]) }
                if load != nil { away = off(load, grip, nil, row[row.endIndex - 1]) }
                for (i, p) in row.enumerated() {
                    let u = Double(i) / Double(path.joints - 1), q = p + near * (1 - u) + away * u
                    points.append(SIMD2(Float(q.x), Float(q.y)))
                }
                func shown(_ track: CharacterTrack?, _ t: Double) -> Double { track.map { $0.pose(at: min(max(t, $0.start), $0.end))?.opacity ?? 1 } ?? 1 }
                // Once let go, it no longer fades with what held it.
                opacity.append(Float(min(max(shown(holder, min(t, solver.release ?? t)) * shown(load, t), 0), 1)))
            }
            let color = spec.colors.first ?? Self.plainColor(spec.look), width = (spec.width ?? spec.look.width) * stage.scale
            var p = EffectScript.Particle(kind: .chain, color: color, origin: .zero, velocity: .zero, delay: solver.start, life: solver.end - solver.start, size: width)
            p.chain = .init(look: spec.look, tip: spec.colors.last ?? color, width: width, tipWidth: width * (spec.taper ?? (spec.look == .tail ? 0.25 : 1)),
                            points: points, joints: path.joints, opacity: opacity)
            p.maskIndex = maskIndex(spec.mask)
            p.planeDepth = load?.planeDepth ?? context.depth(of: spec.at)
            if spec.front { stage.front(p) } else { stage.back(p) }
        }
    }

    private static func plainColor(_ look: EffectScript.Particle.Chain.Look) -> EffectColor {
        switch look {
        case .string: EffectColor(red: 0.93, green: 0.93, blue: 0.95)
        case .rope: EffectColor(red: 0.78, green: 0.6, blue: 0.38)
        case .ribbon: EffectColor(red: 0.93, green: 0.2, blue: 0.32)
        case .links: EffectColor(red: 0.72, green: 0.75, blue: 0.8)
        case .tail: EffectColor(red: 0.72, green: 0.48, blue: 0.28)
        }
    }
}
