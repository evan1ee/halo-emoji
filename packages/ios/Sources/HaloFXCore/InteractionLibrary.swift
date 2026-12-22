#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Portable Interaction Library & Deterministic 60 Hz Solver (ADR-0030, Phase 5).
/// Evaluates multi-character movement, relationships, actions/reactions, and event triggers at composition time,
/// baking results into immutable `CharacterTrack` keyframes and an `EventTable` so `frame = f(plan, t)` stays pure.
/// Platform-independent (ADR-0015): imports only `Foundation`.
package enum InteractionActionKind: String, CaseIterable, Codable, Sendable, Equatable {
    case moveApproach = "interaction.move.approach"
    case moveRetreat = "interaction.move.retreat"
    case moveOrbit = "interaction.move.orbit"
    case moveJump = "interaction.move.jump"
    case moveDodge = "interaction.move.dodge"
    case moveFly = "interaction.move.fly"
    case relationFaceEachOther = "interaction.relation.face-each-other"
    case relationAttract = "interaction.relation.attract"
    case relationRepel = "interaction.relation.repel"
    case relationGroup = "interaction.relation.group"
    case actionAttack = "interaction.action.attack"
    case actionDodge = "interaction.action.dodge"
    case actionBlock = "interaction.action.block"
    case actionHit = "interaction.action.hit"
    case actionRecoil = "interaction.action.recoil"
    case actionCelebrate = "interaction.action.celebrate"
    case actionHug = "interaction.action.hug"
    case actionKiss = "interaction.action.kiss"
    case actionGive = "interaction.action.give"
    case actionReceive = "interaction.action.receive"
    case fxShatter = "interaction.fx.shatter"
    case fxDissolve = "interaction.fx.dissolve"
    case fxIgnite = "interaction.fx.ignite"
    case fxFreeze = "interaction.fx.freeze"
    case fxAssemble = "interaction.fx.assemble"
    case forceImpulse = "interaction.force.impulse"
    case moveLaunch = "interaction.move.launch"
    case actionAbsorb = "interaction.action.absorb"
    case actionMerge = "interaction.action.merge"
    case actionSplit = "interaction.action.split"
    case actionShield = "interaction.action.shield"
    case actionCarry = "interaction.action.carry"
    case actionThrow = "interaction.action.throw"
}

/// Unified time reference supporting absolute seconds, timeline beats (`{ "at": id, "offset": s }`),
/// timeline acts (`{ "act": id, "u": 0...1 }`), and interaction events (`{ "on": eventId, "offset": s }`).
package enum RecipeTimeRef: Sendable, Equatable {
    case seconds(Double)
    case beat(id: String, offset: Double = 0)
    case act(id: String, u: Double = 0)
    case event(id: String, offset: Double = 0)

    package func resolve(events: [String: InteractionEvent], timeline: EffectTimeline = EffectTimeline()) -> Double? {
        switch self {
        case let .seconds(t): return max(0, t)
        case let .beat(id, offset):
            guard let base = timeline.beats[id] ?? timeline.act(id)?.start else { return nil }
            return max(0, base + offset)
        case let .act(id, u):
            guard let act = timeline.act(id) else { return nil }
            return max(0, act.start + (act.end - act.start) * u)
        case let .event(id, offset):
            guard let ev = events[id] else { return nil }
            return max(0, ev.time + offset)
        }
    }
}

extension RecipeTimeRef: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    package init(floatLiteral value: Double) { self = .seconds(value) }
    package init(integerLiteral value: Int) { self = .seconds(Double(value)) }

    /// The same reference in its solver form.
    package init(_ ref: EffectTimeRef) {
        self = switch ref {
        case let .seconds(t): .seconds(t)
        case let .beat(id, offset): .beat(id: id, offset: offset)
        case let .act(id, u): .act(id: id, u: u)
        case let .event(id, offset): .event(id: id, offset: offset)
        }
    }
}

/// A resolved interaction event recorded during composition-time simulation.
package struct InteractionEvent: Sendable, Equatable {
    package var id: String
    package var time: Double
    package var x: Double
    package var y: Double
    package var actors: [String]

    package init(id: String, time: Double, x: Double, y: Double, actors: [String] = []) {
        self.id = id
        self.time = time
        self.x = x
        self.y = y
        self.actors = actors
    }
}

package struct ActionSpec: Sendable, Equatable {
    package var id: String?
    package var kind: String
    package var actor: String?
    package var actors: [String]
    package var target: String?
    package var from: String?
    package var to: [Double]?
    package var start: RecipeTimeRef
    package var duration: Double
    package var intensity: Double
    package var distance: Double?
    package var emits: String?
    package var emitsAt: Double?
    package var ease: CharacterEase?
    package var persist: Bool?
    package var params: [String: FXParamValue]

    package init(
        id: String? = nil,
        kind: String,
        actor: String? = nil,
        actors: [String] = [],
        target: String? = nil,
        from: String? = nil,
        to: [Double]? = nil,
        start: RecipeTimeRef,
        duration: Double,
        intensity: Double = 1.0,
        distance: Double? = nil,
        emits: String? = nil,
        emitsAt: Double? = nil,
        ease: CharacterEase? = nil,
        persist: Bool? = nil,
        params: [String: FXParamValue] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.actor = actor
        self.actors = actors
        self.target = target
        self.from = from
        self.to = to
        self.start = start
        self.duration = max(duration, 0.05)
        self.intensity = min(max(intensity, 0.05), 1.0)
        self.distance = distance
        self.emits = emits
        self.emitsAt = emitsAt
        self.ease = ease
        self.persist = persist
        self.params = params
    }
}

package enum InteractionSolver {
    /// Fixed deterministic simulation rate (60 Hz).
    package static let sampleRate: Double = 60.0

    struct ResolvedAction {
        let spec: ActionSpec
        let kind: InteractionActionKind
        let start: Double
        let peak: Double
        let end: Double
    }

    struct SimState {
        var x: Double
        var y: Double
        var scaleX: Double
        var scaleY: Double
        var rotation: Double
        var opacity: Double
        var flipX: Bool
        var emoji: String
    }

    /// The cast an action cannot do without (S19), or nil. Mirrors `missingCast` in `tools/spec-check/src/semantic.mjs`.
    package static func missingCast(_ act: ActionSpec) -> String? {
        guard let kind = InteractionActionKind(rawValue: act.kind) else { return nil }
        let group: Set<InteractionActionKind> = [.actionHug, .moveApproach, .relationAttract, .relationRepel]
        switch kind {
        case .relationFaceEachOther, .relationGroup: return act.actors.count >= 2 ? nil : "two or more `actors`"
        case .forceImpulse: return act.actor != nil || !act.actors.isEmpty ? nil : "an `actor` or `actors`"
        case _ where group.contains(kind): return act.actor != nil || act.actors.count >= 2 ? nil : "an `actor` or two `actors`"
        case _ where kind.isHandover: return kind.missingHandoverCast(act)
        default: return act.actor != nil ? nil : "an `actor`"
        }
    }

    /// When every action runs and every event fires. This needs no characters, so a character's own times (`start`, keyframe
    /// `t`) can name an event: the solver then only adds where each event happened.
    /// An event whose time the recipe alone gives: a character's key or a moment of an FX cue.
    package struct TimedEvent: Sendable {
        package let id: String
        package let start: RecipeTimeRef
        package let delay: Double
        package let at: FXAnchor
    }

    private static func schedule(
        _ actions: [ActionSpec], timed: [TimedEvent], observed: [String: InteractionEvent], timeline: EffectTimeline
    ) -> (resolved: [Int: ResolvedAction], events: [String: InteractionEvent]) {
        // Timestamps resolve iteratively in DAG order, until nothing more can be timed.
        var events = observed
        var resolved: [Int: ResolvedAction] = [:]
        while true {
            var progressed = false
            for event in timed where events[event.id] == nil {
                guard let start = event.start.resolve(events: events, timeline: timeline) else { continue }
                events[event.id] = InteractionEvent(id: event.id, time: min(start + event.delay, EffectLimits.maximumDuration), x: 0.5, y: 0.5)
                progressed = true
            }
            for (idx, spec) in actions.enumerated() where resolved[idx] == nil {
                guard let kind = InteractionActionKind(rawValue: spec.kind),
                      let startT = spec.start.resolve(events: events, timeline: timeline) else { continue }
                let endT = min(startT + spec.duration, EffectLimits.maximumDuration)
                let peakT = startT + (endT - startT) * kind.phase(spec)
                resolved[idx] = ResolvedAction(spec: spec, kind: kind, start: startT, peak: peakT, end: endT)
                if let aid = spec.id {
                    events["\(aid).start"] = InteractionEvent(id: "\(aid).start", time: startT, x: 0.5, y: 0.5)
                    events["\(aid).peak"] = InteractionEvent(id: "\(aid).peak", time: peakT, x: 0.5, y: 0.5)
                    events["\(aid).end"] = InteractionEvent(id: "\(aid).end", time: endT, x: 0.5, y: 0.5)
                }
                if let emit = spec.emits {
                    events[emit] = InteractionEvent(id: emit, time: peakT, x: 0.5, y: 0.5)
                }
                progressed = true
            }
            if !progressed { break }
        }
        return (resolved, events)
    }

    /// The events of `actions` at their times (their places are only known once the characters are solved).
    package static func eventTimes(
        _ actions: [ActionSpec], timed: [TimedEvent] = [], observed: [String: InteractionEvent] = [:], timeline: EffectTimeline
    ) -> [String: InteractionEvent] {
        schedule(actions, timed: timed, observed: observed, timeline: timeline).events
    }

    /// Deterministically solves all multi-character `actions` at 60 Hz, returning baked `CharacterTrack`s
    /// and the resolved `EventTable` (with exact contact timestamps and stage-fraction coordinates).
    package static func solve(
        tracks: [CharacterTrack],
        actions: [ActionSpec],
        timed: [TimedEvent] = [],
        observed: [String: InteractionEvent] = [:],
        timeline: EffectTimeline = EffectTimeline()
    ) -> (tracks: [CharacterTrack], events: [String: InteractionEvent]) {
        guard !tracks.isEmpty, !actions.isEmpty else {
            return (tracks, schedule(tracks.isEmpty ? [] : actions, timed: timed, observed: observed, timeline: timeline).events)
        }

        // 1. Action and event times.
        let scheduled = schedule(actions, timed: timed, observed: observed, timeline: timeline)
        let resolved = scheduled.resolved
        var events = scheduled.events

        let orderedActions = (0..<actions.count).compactMap { resolved[$0] }
        let maxEnd = min(
            EffectLimits.maximumDuration,
            max(tracks.map(\.end).max() ?? 0, orderedActions.map(\.end).max() ?? 0)
        )
        let assemblies = orderedActions.filter { $0.kind == .fxAssemble }
        /// Whether `id` came apart before `time`, and whether its pieces have met again since.
        func gone(_ id: String, by time: Double) -> Bool {
            orderedActions.contains { ($0.kind == .fxShatter || $0.kind == .fxDissolve) && $0.spec.actor == id && $0.start < time }
        }
        func whole(_ id: String?, again t: Double, since start: Double) -> Bool {
            assemblies.contains { $0.spec.actor == id && $0.start >= start && $0.end <= t }
        }
        let dt = 1.0 / sampleRate
        let steps = max(1, Int((maxEnd * sampleRate).rounded(.up)))

        // 2. Sample base tracks and apply kinematic actions at each 60 Hz step.
        var bakedFrames: [String: [CharacterKeyframe]] = [:]
        var emittedCoords = Set<String>()
        for track in tracks { bakedFrames[track.id] = [] }

        for step in 0...steps {
            let t = min(Double(step) * dt, maxEnd)
            var state: [String: SimState] = [:]
            for track in tracks {
                let sampleT = min(max(t, track.start), track.end)
                if let p = track.pose(at: sampleT) {
                    state[track.id] = SimState(
                        x: p.x, y: p.y, scaleX: p.scaleX, scaleY: p.scaleY,
                        rotation: p.rotation, opacity: p.opacity, flipX: p.flipX, emoji: p.emoji
                    )
                }
            }

            // Apply active actions in deterministic declaration order.
            for act in orderedActions {
                let s = act.spec
                let span = max(act.end - act.start, 1e-6)
                let active = t >= act.start && t <= act.end
                let afterEnd = t > act.end
                let shouldPersist = s.persist ?? true
                let u = min(max((t - act.start) / span, 0), 1)
                let intensity = s.intensity

                switch act.kind {
                case .relationFaceEachOther:
                    guard active, s.actors.count >= 2,
                          var a = state[s.actors[0]], var b = state[s.actors[1]] else { continue }
                    a.flipX = b.x < a.x
                    b.flipX = a.x < b.x
                    state[s.actors[0]] = a
                    state[s.actors[1]] = b

                case .moveApproach, .relationAttract, .actionHug:
                    let applies = active || (afterEnd && shouldPersist && act.kind != .actionHug)
                    guard applies else { continue }
                    let ease = (s.ease ?? .easeInOut).evaluate(active ? u : 1.0)
                    let pull = (s.distance ?? (act.kind == .actionHug ? 0.34 : 0.24)) * intensity
                    if s.actors.count >= 2, var a = state[s.actors[0]], var b = state[s.actors[1]] {
                        let mx = (a.x + b.x) * 0.5
                        let my = (a.y + b.y) * 0.5
                        let k = act.kind == .actionHug ? sin(u * .pi) * 0.72 : ease * pull
                        a.x += (mx - a.x) * k
                        a.y += (my - a.y) * k
                        b.x += (mx - b.x) * k
                        b.y += (my - b.y) * k
                        if act.kind == .actionHug {
                            let sq = 0.12 * sin(u * .pi) * intensity
                            a.scaleX *= 1 + sq; a.scaleY *= 1 - sq * 0.5
                            b.scaleX *= 1 + sq; b.scaleY *= 1 - sq * 0.5
                        }
                        state[s.actors[0]] = a
                        state[s.actors[1]] = b
                    } else if let aid = s.actor, var a = state[aid] {
                        let tx = s.target.flatMap { state[$0]?.x } ?? s.to?.first ?? 0.5
                        let ty = s.target.flatMap { state[$0]?.y } ?? (s.to?.count ?? 0 >= 2 ? s.to![1] : a.y)
                        a.x += (tx - a.x) * ease * pull
                        a.y += (ty - a.y) * ease * pull
                        state[aid] = a
                    }

                case .moveRetreat, .relationRepel:
                    let applies = active || (afterEnd && shouldPersist)
                    guard applies else { continue }
                    let ease = (s.ease ?? .easeOut).evaluate(active ? u : 1.0)
                    let push = (s.distance ?? 0.18) * intensity * ease
                    if act.kind == .relationRepel, s.actors.count >= 2 {
                        // A group springs apart from its own centre; characters on the same spot split left and right.
                        let group = s.actors.compactMap { id in state[id].map { (id: id, pose: $0) } }
                        let cx = group.map(\.pose.x).reduce(0, +) / Double(max(group.count, 1))
                        let cy = group.map(\.pose.y).reduce(0, +) / Double(max(group.count, 1))
                        for (index, member) in group.enumerated() {
                            var c = member.pose
                            let dx = c.x - cx, dy = c.y - cy, dist = hypot(dx, dy)
                            let away = dist > 1e-4 ? (x: dx / dist, y: dy / dist) : (x: index % 2 == 0 ? -1.0 : 1.0, y: 0.0)
                            // Held on the stage, except that a character already nearer an edge than that is never pulled back in.
                            c.x = min(max(c.x + away.x * push, min(c.x, 0.08)), max(c.x, 0.92))
                            c.y = min(max(c.y + away.y * push, min(c.y, 0.08)), max(c.y, 0.92))
                            state[member.id] = c
                        }
                    } else if let aid = s.actor, var a = state[aid] {
                        let fx = s.from.flatMap { state[$0]?.x } ?? 0.5
                        let dir = a.x >= fx ? 1.0 : -1.0
                        a.x = min(max(a.x + dir * push, 0.08), 0.92)
                        state[aid] = a
                    }

                case .moveOrbit:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let cx = s.target.flatMap { state[$0]?.x } ?? s.to?.first ?? 0.5
                    let cy = s.target.flatMap { state[$0]?.y } ?? (s.to?.count ?? 0 >= 2 ? s.to![1] : 0.5)
                    let r = s.distance ?? 0.16
                    let angle = u * .pi * 2 * intensity
                    a.x = cx + cos(angle) * r
                    a.y = cy + sin(angle) * r * 0.65
                    state[aid] = a

                case .moveJump, .actionCelebrate:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let hops = act.kind == .actionCelebrate ? 2.0 : 1.0
                    let hop = abs(sin(u * .pi * hops))
                    a.y -= hop * (s.distance ?? 0.10) * intensity
                    a.scaleX *= 1 - (hop - 0.5) * 0.18 * intensity
                    a.scaleY *= 1 + (hop - 0.5) * 0.22 * intensity
                    if act.kind == .actionCelebrate {
                        a.rotation += sin(u * .pi * 4) * 0.18 * intensity
                    }
                    state[aid] = a

                case .moveFly:
                    let applies = active || (afterEnd && shouldPersist)
                    guard applies, let aid = s.actor, var a = state[aid] else { continue }
                    let tx = s.target.flatMap { state[$0]?.x } ?? s.to?.first ?? 0.5
                    let ty = s.target.flatMap { state[$0]?.y } ?? (s.to?.count ?? 0 >= 2 ? s.to![1] : a.y)
                    let evalU = active ? u : 1.0
                    let ease = (s.ease ?? .easeInOut).evaluate(evalU)
                    a.x += (tx - a.x) * ease
                    a.y += (ty - a.y) * ease - sin(evalU * .pi) * 0.12 * intensity
                    state[aid] = a

                case .moveLaunch:
                    let applies = active || (afterEnd && shouldPersist)
                    guard applies, let aid = s.actor, var a = state[aid] else { continue }
                    let tx = s.target.flatMap { state[$0]?.x } ?? s.to?.first ?? a.x
                    let ty = s.target.flatMap { state[$0]?.y } ?? (s.to?.count ?? 0 >= 2 ? s.to![1] : -0.15)
                    let evalU = active ? u : 1.0
                    let thrust = pow(evalU, s.params["exponent"]?.doubleValue ?? 2.2)
                    let dx = tx - a.x, dy = ty - a.y
                    a.x += dx * thrust
                    a.y += dy * thrust
                    if active {
                        let stretchAmt = sin(min(1, evalU * 1.4) * .pi * 0.5) * 0.28 * intensity
                        a.scaleX *= 1 - stretchAmt * 0.55
                        a.scaleY *= 1 + stretchAmt
                        if hypot(dx, dy) > 0.01 {
                            a.rotation += atan2(dy, dx) + .pi * 0.5
                        }
                    }
                    state[aid] = a

                case .forceImpulse:
                    let applies = active || (afterEnd && shouldPersist)
                    guard applies else { continue }
                    let evalU = active ? u : 1.0
                    let ease = (s.ease ?? .easeOut).evaluate(evalU)
                    let ex = s.to?.first ?? s.from.flatMap { state[$0]?.x } ?? 0.5
                    let ey = (s.to?.count ?? 0 >= 2 ? s.to![1] : nil) ?? s.from.flatMap { state[$0]?.y } ?? 0.5
                    let signedStrength = (s.params["strength"]?.doubleValue ?? (s.distance ?? 0.25)) * intensity
                    let ids = !s.actors.isEmpty ? s.actors : (s.actor.map { [$0] } ?? [])
                    for cid in ids {
                        guard var c = state[cid] else { continue }
                        let dx = c.x - ex, dy = c.y - ey
                        let dist = max(hypot(dx, dy), 0.02)
                        let nx = dx / dist, ny = dy / dist
                        c.x = min(max(c.x + nx * signedStrength * ease, 0.04), 0.96)
                        c.y = min(max(c.y + ny * signedStrength * ease, 0.04), 0.96)
                        if active {
                            c.rotation += (nx >= 0 ? 1.0 : -1.0) * sin(evalU * .pi) * 0.35 * intensity
                        }
                        state[cid] = c
                    }

                case .fxAssemble:
                    // Its pieces are on their way: the characters themselves are only there before and after.
                    if t <= act.end, let aid = s.actor, var a = state[aid], active || !gone(aid, by: act.start) {
                        a.opacity = 0
                        state[aid] = a
                    }
                    if t >= act.start, let source = s.from, var b = state[source] {
                        b.opacity = 0
                        state[source] = b
                    }

                case .fxShatter:
                    guard (active || afterEnd), !whole(s.actor, again: t, since: act.start), let aid = s.actor, var a = state[aid] else { continue }
                    if active && u < 0.18 {
                        let swell = u / 0.18
                        a.scaleX *= 1 + 0.14 * swell * intensity
                        a.scaleY *= 1 + 0.14 * swell * intensity
                    } else {
                        a.opacity = 0
                    }
                    state[aid] = a

                case .fxDissolve:
                    guard (active || afterEnd), !whole(s.actor, again: t, since: act.start), let aid = s.actor, var a = state[aid] else { continue }
                    let fade = active ? (1 - CharacterEase.easeIn.evaluate(u)) : 0
                    a.opacity *= fade
                    if active {
                        a.y -= 0.03 * u * intensity
                    }
                    state[aid] = a

                case .fxIgnite:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let heat = sin(u * .pi) * intensity
                    a.scaleX *= 1 + 0.08 * sin(u * .pi * 8) * heat
                    a.scaleY *= 1 + 0.10 * cos(u * .pi * 8) * heat
                    a.rotation += sin(u * .pi * 10) * 0.09 * heat
                    state[aid] = a

                case .fxFreeze:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let chill = sin(min(1, u * 3) * .pi) * intensity
                    a.x += sin(u * .pi * 14) * 0.008 * chill
                    a.scaleX *= 1 + 0.04 * min(1, u * 2) * intensity
                    a.scaleY *= 1 + 0.04 * min(1, u * 2) * intensity
                    state[aid] = a

                case .relationGroup:
                    guard active, s.actors.count >= 2 else { continue }
                    let activeStates = s.actors.compactMap { state[$0] }
                    guard !activeStates.isEmpty else { continue }
                    let cx = activeStates.map(\.x).reduce(0, +) / Double(activeStates.count)
                    let cy = activeStates.map(\.y).reduce(0, +) / Double(activeStates.count)
                    let k = CharacterEase.easeInOut.evaluate(u) * 0.4 * intensity
                    for cid in s.actors {
                        if var c = state[cid] {
                            c.x += (cx - c.x) * k
                            c.y += (cy - c.y) * k
                            state[cid] = c
                        }
                    }

                case .actionAttack:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let tx = s.target.flatMap { state[$0]?.x } ?? 0.5
                    let ty = s.target.flatMap { state[$0]?.y } ?? a.y
                    let dir = tx >= a.x ? 1.0 : -1.0
                    let reach = (s.distance ?? abs(tx - a.x) * 0.72) * intensity
                    if u < 0.28 {
                        // Windup pull-back.
                        let w = CharacterEase.easeIn.evaluate(u / 0.28)
                        a.x -= dir * 0.06 * w * intensity
                        a.rotation -= dir * 0.18 * w * intensity
                        a.scaleX *= 1 + 0.10 * w * intensity
                        a.scaleY *= 1 - 0.08 * w * intensity
                    } else if u < 0.55 {
                        // Fast strike lunge.
                        let w = CharacterEase.easeOut.evaluate((u - 0.28) / 0.27)
                        a.x += dir * (-0.06 + (reach + 0.06) * w)
                        a.y += (ty - a.y) * 0.25 * w
                        a.rotation += dir * 0.26 * w * intensity
                        a.scaleX *= 1 + 0.18 * w * intensity
                        a.scaleY *= 1 - 0.12 * w * intensity
                    } else {
                        // Return to stance.
                        let w = CharacterEase.easeInOut.evaluate((u - 0.55) / 0.45)
                        a.x += dir * reach * (1 - w)
                        a.rotation += dir * 0.26 * (1 - w) * intensity
                    }
                    state[aid] = a

                case .actionDodge, .moveDodge:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let fx = s.from.flatMap { state[$0]?.x } ?? 0.5
                    let dir = a.x >= fx ? 1.0 : -1.0
                    let arc = sin(u * .pi)
                    a.x = min(max(a.x + dir * (s.distance ?? 0.08) * arc * intensity, 0.08), 0.92)
                    a.y += 0.065 * arc * intensity
                    a.rotation += dir * 0.22 * arc * intensity
                    a.scaleX *= 1 + 0.16 * arc * intensity
                    a.scaleY *= 1 - 0.18 * arc * intensity
                    state[aid] = a

                case .actionBlock:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let hold = sin(u * .pi)
                    a.scaleX *= 1 + 0.12 * hold * intensity
                    a.scaleY *= 1 - 0.10 * hold * intensity
                    state[aid] = a

                case .actionHit:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let decay = exp(-u * 4.0)
                    a.scaleX *= 1 - 0.18 * decay * intensity
                    a.scaleY *= 1 + 0.18 * decay * intensity
                    a.rotation -= 0.24 * decay * intensity
                    state[aid] = a

                case .actionRecoil:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let fx = s.from.flatMap { state[$0]?.x } ?? 0.5
                    let dir = a.x >= fx ? 1.0 : -1.0
                    let impulse = sin(min(u * 2.2, 1.0) * .pi * 0.5) * exp(-u * 1.8)
                    let knock = (s.distance ?? 0.16) * intensity * impulse
                    a.x = min(max(a.x + dir * knock, 0.08), 0.92)
                    a.y -= 0.03 * impulse * intensity
                    a.rotation += dir * 0.34 * impulse * intensity
                    a.scaleX *= 1 - 0.14 * impulse * intensity
                    a.scaleY *= 1 + 0.14 * impulse * intensity
                    state[aid] = a

                case .actionKiss:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let tx = s.target.flatMap { state[$0]?.x } ?? 0.5
                    let dir = tx >= a.x ? 1.0 : -1.0
                    let lean = sin(u * .pi)
                    a.x += dir * 0.07 * lean * intensity
                    a.rotation += dir * 0.14 * lean * intensity
                    state[aid] = a

                case .actionGive:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let tx = s.target.flatMap { state[$0]?.x } ?? 0.5
                    let ty = s.target.flatMap { state[$0]?.y } ?? a.y
                    let ease = CharacterEase.easeInOut.evaluate(u)
                    let reach = s.distance ?? 0.65
                    a.x += (tx - a.x) * ease * reach
                    a.y += (ty - a.y) * ease * reach - sin(u * .pi) * 0.06
                    state[aid] = a

                case .actionReceive:
                    guard active, let aid = s.actor, var a = state[aid] else { continue }
                    let hop = sin(u * .pi)
                    a.y -= 0.04 * hop * intensity
                    a.scaleX *= 1 + 0.12 * hop * intensity
                    a.scaleY *= 1 + 0.12 * hop * intensity
                    state[aid] = a

                case .actionAbsorb, .actionMerge, .actionSplit, .actionShield, .actionCarry, .actionThrow:
                    handOver(act, at: t, state: &state)
                }

                // Stamp exact event coordinates when passing start / peak / end.
                func recordPosition(_ key: String, at targetT: Double) {
                    guard !emittedCoords.contains(key), abs(t - targetT) <= dt * 0.6 else { return }
                    emittedCoords.insert(key)
                    let actors = [s.actor, s.target].compactMap { $0 } + s.actors
                    let pts = actors.compactMap { state[$0] }
                    let ex = pts.isEmpty ? 0.5 : pts.map(\.x).reduce(0, +) / Double(pts.count)
                    let ey = pts.isEmpty ? 0.5 : pts.map(\.y).reduce(0, +) / Double(pts.count)
                    events[key] = InteractionEvent(id: key, time: targetT, x: ex, y: ey, actors: actors)
                }
                if let aid = s.id {
                    recordPosition("\(aid).start", at: act.start)
                    recordPosition("\(aid).peak", at: act.peak)
                    recordPosition("\(aid).end", at: act.end)
                }
                if let emit = s.emits {
                    recordPosition(emit, at: act.peak)
                }
            }

            // Record keyframes every 2 steps (30 fps linear interpolation is visually smooth and compact).
            if step % 2 == 0 || step == steps {
                for track in tracks {
                    guard t >= track.start - dt, t <= track.end + dt, let st = state[track.id] else { continue }
                    bakedFrames[track.id]?.append(CharacterKeyframe(
                        time: min(max(t, track.start), track.end),
                        x: st.x,
                        y: st.y,
                        scaleX: st.scaleX,
                        scaleY: st.scaleY,
                        rotation: st.rotation,
                        opacity: st.opacity,
                        flipX: st.flipX,
                        emoji: st.emoji,
                        ease: .linear
                    ))
                }
            }
        }

        let updatedTracks = tracks.map { track -> CharacterTrack in
            guard let frames = bakedFrames[track.id], !frames.isEmpty else { return track }
            // Only the transform is baked: looks, jelly, dissolves, afterimages and the shadow ride along unchanged.
            var baked = track
            baked.keyframes = frames.sorted { $0.time < $1.time }
            return baked
        }

        return (updatedTracks, events)
    }
}
