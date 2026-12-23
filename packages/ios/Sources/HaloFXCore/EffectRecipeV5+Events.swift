#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Events from more than actions (`timeline.events`, ADR-0035): a key a character reaches, a moment in an FX cue, the first
/// particle to land or to be consumed, a wave reaching a character.
///
/// Keys and FX cues are timed from the recipe alone, with the actions. When something lands, is consumed or is reached is only
/// known by running the show, so `compile(into:)` runs it on a copy of the stage first: once for each group of events that
/// waits for the one before. The same seed therefore always gives the same times; another seed may give others.
extension EffectRecipeV5 {
    /// Which event waits for what (S20). Mirrors `eventGraph` in `tools/spec-check/src/events.mjs`: both read the expanded
    /// recipe, so both refuse the same loops. An event's time and its place are separate questions: an action's time never
    /// depends on where its characters are, so a character may be keyed by the event of its own action. And an action that
    /// starts when something happens changes nothing before it happens, so a character may react to a wave reaching it.
    struct EventGraph {
        private struct Edge: Hashable { let from: String, to: String }
        /// Edges that only matter after the event they wait for.
        private var later = Set<Edge>()

        private typealias Item = [String: Any]

        private(set) var events = Set<String>()
        private(set) var problems: [String] = []
        private(set) var observed: [Observation] = []

        private var edges: [String: Set<String>] = [:]
        private var paths: [(event: String, path: String)] = []
        private var world: [String] = []

        init(_ recipe: [String: Any]) {
            func items(_ holder: Any?, _ key: String) -> [Item] { (holder as? Item)?[key] as? [Item] ?? [] }
            let visual = recipe["visual"]
            let actions = items(recipe, "actions"), characters = items(recipe, "characters")
            let layers = items(visual, "layers"), fields = items(visual, "forceFields")
            let cast = characters.compactMap { $0["id"] as? String }

            func moves(_ act: Item) -> [String] {
                let kind = (act["kind"] as? String).flatMap(InteractionActionKind.init)
                return [act["actor"], kind?.movesTarget == true ? act["target"] : nil].compactMap { $0 as? String } + (act["actors"] as? [String] ?? [])
            }
            // A key that waits for an event also bends the way there, before it; so does an action that starts ahead of it.
            var keyed = Set(characters.flatMap { ch in
                (Self.refs(ch["start"]) + Self.refs(ch["keyframes"])).map { Edge(from: "pose:\(ch["id"] as? String ?? "")", to: $0) }
            })
            for act in actions where ((act["start"] as? Item)?["offset"] as? NSNumber)?.doubleValue ?? 0 < 0 {
                for c in moves(act) { keyed.formUnion(Self.refs(act["start"]).map { Edge(from: "pose:\(c)", to: $0) }) }
            }
            for (i, act) in actions.enumerated() {
                let time = Self.refs(act["start"])
                let named = [act["actor"], act["target"]].compactMap { $0 as? String } + (act["actors"] as? [String] ?? [])
                var names = Set<String>()
                if let id = act["id"] as? String { names = ["\(id).start", "\(id).peak", "\(id).end"] }
                if let emits = act["emits"] as? String { names.insert(emits) }
                for event in names.sorted() { produce(event, "/actions/\(i)", time: time, place: named.map { "pose:\($0)" }, action: true) }
                let seen = named + [act["from"] as? String].compactMap { $0 }
                for c in moves(act) {
                    for t in time where !keyed.contains(Edge(from: "pose:\(c)", to: t)) { later.insert(Edge(from: "pose:\(c)", to: t)) }
                    link("pose:\(c)", time + seen.filter { $0 != c }.map { "pose:\($0)" })
                }
            }
            for (i, ch) in characters.enumerated() {
                let id = ch["id"] as? String ?? ""
                link("pose:\(id)", Self.refs(ch["start"]) + Self.refs(ch["keyframes"]))
                for (k, key) in items(ch, "keyframes").enumerated() {
                    if let event = key["emits"] as? String { produce(event, "/characters/\(i)/keyframes/\(k)", time: Self.refs(key["t"]), place: ["pose:\(id)"]) }
                }
            }
            for (i, fx) in items(recipe, "fx").enumerated() {
                if let event = fx["emits"] as? String { produce(event, "/fx/\(i)", time: Self.refs(fx["start"]), place: Self.refs(fx["at"])) }
            }

            for field in fields { link("field:\(field["id"] as? String ?? "")", Self.refs(field["anchor"]) + Self.refs(field["strength"])) }
            for solid in items(visual, "colliders") { link("collider:\(solid["id"] as? String ?? "")", Self.refs(solid)) }
            for chain in items(visual, "chains") {
                // Who hangs on a chain is wherever the chain is. Being let go or pushed changes nothing before it happens.
                guard let id = (chain["carries"] as? Item)?["character"] as? String else { continue }
                let pose = "pose:\(id)"
                for t in Self.refs(chain["release"]) + items(chain, "pushes").flatMap({ Self.refs($0["t"]) }) where !keyed.contains(Edge(from: pose, to: t)) {
                    later.insert(Edge(from: pose, to: t))
                }
                link(pose, Self.refs(chain).filter { $0 != pose })
            }
            for pass in items(visual, "passes") { if let name = pass["name"] as? String { link("curve:\(name)", Self.refs(pass["radius"])) } }
            for shape in items(visual, "shapes") { if let name = shape["name"] as? String { link("curve:\(name)", Self.refs(shape["size"])) } }
            for (i, layer) in layers.enumerated() {
                if let event = (layer["motion"] as? Item)?["emits"] as? String { observe(event, "/visual/layers/\(i)", Self.refs(layer)) }
            }
            func announced(_ forces: Any?) -> [String] { items(forces, "attractors").compactMap { $0["emits"] as? String } }
            for (i, field) in fields.enumerated() {
                let node = "field:\(field["id"] as? String ?? "")"
                let users = layers.map { Self.refs($0) }.filter { $0.contains(node) }.flatMap { $0 }
                for event in announced(field) { observe(event, "/visual/forceFields/\(i)", [node] + users) }
            }
            for (i, solid) in items(visual, "colliders").enumerated() {
                guard let event = solid["emits"] as? String else { continue }
                let node = "collider:\(solid["id"] as? String ?? "")"
                let users = (layers + items(visual, "liquids")).map { Self.refs($0) }.filter { $0.contains(node) }.flatMap { $0 }
                observe(event, "/visual/colliders/\(i)", [node] + users)
            }
            for key in ["fields", "shapes", "environment"] {
                for (i, block) in items(visual, key).enumerated() {
                    for event in announced(key == "fields" ? block : block["then"]) { observe(event, "/visual/\(key)/\(i)", Self.refs(block)) }
                }
            }
            for (i, pass) in items(visual, "passes").enumerated() {
                guard let emits = pass["emits"] as? String else { continue }
                for id in cast { observe("\(emits).\(id)", "/visual/passes/\(i)", Self.refs(pass) + ["pose:\(id)"]) }
            }
            order()
        }

        private static func refs(_ value: Any?) -> [String] {
            if let list = value as? [Any] { return list.flatMap { refs($0) } }
            guard let item = value as? Item else { return [] }
            return item.flatMap { key, value -> [String] in
                if key == "collides", let ids = value as? [String] { return ids.map { "collider:\($0)" } }
                guard let name = value as? String else { return key == "params" ? [] : refs(value) }
                return switch key {
                case "on": ["time:\(name)"]
                case "event": ["place:\(name)", "time:\(name)"]
                case "character": ["pose:\(name)"]
                case "forceField": ["field:\(name)"]
                case "ref": ["curve:\(name)"]
                default: []
                }
            }
        }

        private mutating func link(_ node: String, _ to: [String]) { edges[node, default: []].formUnion(to) }

        private var byAction = Set<String>()

        private mutating func produce(_ event: String, _ path: String, time: [String], place: [String], action: Bool = false) {
            if events.contains(event), !(action && byAction.contains(event)) { problems.append("\(path): event `\(event)` is announced twice (S20)") }
            if events.insert(event).inserted { paths.append((event, path)) }
            if action { byAction.insert(event) }
            link("time:\(event)", time)
            link("place:\(event)", ["time:\(event)"] + place)
        }

        private mutating func observe(_ event: String, _ path: String, _ deps: [String]) {
            produce(event, path, time: deps, place: deps)
            world.append(event)
        }

        /// Everything `node` waits for, directly or through others (itself only when it is in a loop). `before` leaves out what
        /// only matters once the event has happened.
        private func reach(_ node: String, before: Bool) -> Set<String> {
            func next(_ n: String) -> [String] { (edges[n] ?? []).filter { !before || !later.contains(Edge(from: n, to: $0)) } }
            var seen = Set<String>(), stack = next(node)
            while let n = stack.popLast() { if seen.insert(n).inserted { stack += next(n) } }
            return seen
        }

        private mutating func order() {
            for (event, path) in paths where ["time:\(event)", "place:\(event)"].contains(where: { reach($0, before: true).contains($0) }) {
                problems.append("\(path.hasPrefix("/actions/") ? "/actions" : path): cyclic event dependency: `\(event)` waits for itself (S20)")
            }
            let all = Set(world)
            var waits: [String: Set<String>] = [:]
            for event in all {
                let nodes = reach("place:\(event)", before: false)
                waits[event] = all.filter { $0 != event && !nodes.isDisjoint(with: ["time:\($0)", "place:\($0)"]) }
            }
            var done = Set<String>()
            while done.count < all.count {
                let ready = all.subtracting(done).filter { waits[$0]!.isSubset(of: done) }
                if !ready.isEmpty {
                    observed.append(Observation(events: ready.sorted(), inTurn: false))
                    done.formUnion(ready)
                    continue
                }
                // Characters that set each other off: whichever happens first is found first.
                let circle = all.subtracting(done).filter { event in waits[event]!.subtracting(done).allSatisfy { waits[$0]!.contains(event) } }
                let next = circle.min().map { first in circle.filter { $0 == first || waits[first]!.contains($0) } } ?? all.subtracting(done)
                observed.append(Observation(events: next.sorted(), inTurn: true))
                done.formUnion(next)
            }
        }
    }

    /// Events only running the show can time, waiting for nothing but the observations before them.
    package struct Observation: Sendable, Equatable {
        package var events: [String]
        /// They may set each other off, so they are found one at a time, earliest first.
        package var inTurn: Bool
    }

    /// What one run of the show saw happen, in stage fractions: the first time of each event, and for one that never happened
    /// the end of what it was waiting for, so what depends on it still plays.
    struct Sightings {
        private(set) var seen: [String: InteractionEvent] = [:]
        private var ends: [String: InteractionEvent] = [:]

        var events: [String: InteractionEvent] { ends.merging(seen) { _, seen in seen } }

        /// Of `ids`, the one that happens first; one that never does comes after all that do.
        func first(of ids: [String]) -> String? {
            let found = ids.filter { seen[$0] != nil }
            return (found.isEmpty ? ids : found).min { (events[$0]?.time ?? 0, $0) < (events[$1]?.time ?? 0, $1) }
        }

        private static func event(_ id: String, _ time: Double, _ point: CGPoint, _ stage: EffectStage) -> InteractionEvent {
            InteractionEvent(id: id, time: min(time, EffectLimits.maximumDuration), x: point.x / stage.width, y: point.y / stage.height)
        }

        mutating func happened(_ id: String, at time: Double, _ point: CGPoint, on stage: EffectStage) {
            if time < seen[id]?.time ?? .infinity { seen[id] = Self.event(id, time, point, stage) }
        }

        mutating func ended(_ id: String, at time: Double, _ point: CGPoint, on stage: EffectStage) {
            if time > ends[id]?.time ?? -1 { ends[id] = Self.event(id, time, point, stage) }
        }

        /// How many particles each plane holds.
        static func marks(_ stage: EffectStage) -> [Int] { [stage.script.back.count, stage.script.light.count, stage.script.front.count] }

        /// Reads the particles added since `marks`: where one lands (`landing`) and which an attractor consumed (`captures`).
        mutating func watch(landing: String? = nil, captures: [String], touches: [String] = [], since marks: [Int], on stage: EffectStage) {
            guard landing != nil || !captures.isEmpty || !touches.isEmpty else { return }
            for (plane, start) in zip([stage.script.back, stage.script.light, stage.script.front], marks) {
                watch(Array(plane[start...]), touches: touches, on: stage)
                for p in plane[start...] {
                    let death = p.delay + p.life
                    if let landing, case .bounce = p.motion {
                        ended(landing, at: death, p.position(at: p.life), on: stage)
                        if let hit = p.landing { happened(landing, at: p.delay + hit.age, hit.point, on: stage) }
                    }
                    for id in captures { ended(id, at: death, p.position(at: p.life), on: stage) }
                    if let id = p.captured?.emits { happened(id, at: death, p.position(at: p.life), on: stage) }
                }
            }
        }

        /// Where one of `particles` first touches each collider that says so.
        mutating func watch(_ particles: [EffectScript.Particle], touches: [String], on stage: EffectStage) {
            guard !touches.isEmpty else { return }
            for p in particles {
                for id in touches { ended(id, at: p.delay + p.life, p.position(at: p.life), on: stage) }
                for hit in p.hits { if let id = hit.emits { happened(id, at: p.delay + hit.age, hit.point, on: stage) } }
            }
        }

        /// When the radius of `pass` first covers each character.
        mutating func watch(_ pass: EffectPass, emits: String, on stage: EffectStage) {
            for character in stage.script.characters {
                let id = "\(emits).\(character.id)"
                func place(_ t: Double) -> CGPoint? {
                    character.pose(at: t).map { CGPoint(x: $0.x * stage.width, y: $0.y * stage.height) }
                }
                func covers(_ t: Double) -> Bool {
                    guard let at = place(t) else { return false }
                    let center = pass.center(at: t), radius = pass.radius.value(at: t)
                    return radius > 0 && hypot(at.x - center.x, at.y - center.y) <= radius
                }
                let last = min(pass.end, EffectLimits.maximumDuration)
                ended(id, at: last, place(min(max(last, character.start), character.end)) ?? pass.center(at: last), on: stage)
                let step = 1 / 240.0, steps = Int((max(0, last - pass.start) / step).rounded(.down))
                guard let k = (0...steps).first(where: { covers(pass.start + Double($0) * step) }) else { continue }
                let t = pass.start + Double(k) * step
                happened(id, at: t, place(t) ?? pass.center(at: t), on: stage)
            }
        }
    }

    /// Whether a pass has a front that can reach a character.
    static func reaches(_ pass: EffectPassSpec) -> Bool {
        if case let .number(r) = pass.radius ?? .number(0), r <= 0 { return false }
        return anchorProblem(of: pass) == nil
    }

    /// The events a shared field announces, when this layer or anything it leaves behind is carried by it.
    func announcedCaptures(_ extras: LayerExtrasSpec) -> [String] {
        func fields(_ subs: [SubEmitterSpec]) -> [String] { subs.flatMap { [$0.forceField].compactMap { $0 } + fields($0.subEmitters) } }
        let used = Set([extras.forceField].compactMap { $0 } + fields(extras.subEmitters))
        return visualForceFields.filter { used.contains($0.id) }.flatMap { ($0.forces.attractors ?? []).compactMap(\.emits) }
    }

    /// The events the colliders `ids` announce.
    func announcedTouches(_ ids: [String]) -> [String] { scene.colliders.filter { ids.contains($0.id) }.compactMap(\.emits) }

    /// The events the recipe alone can time: a character's keys and the moments of FX cues.
    var timedEvents: [InteractionSolver.TimedEvent] {
        var out: [InteractionSolver.TimedEvent] = []
        for ch in characters {
            for key in ch.keyframes ?? [] {
                guard let id = key.emits else { continue }
                out.append(.init(id: id, start: key.t, delay: 0, at: .character(id: ch.id, offsetX: 0, offsetY: 0)))
            }
        }
        for cue in fx {
            guard let id = cue.emits else { continue }
            let phase = min(max(cue.emitsAt ?? 0, 0), 1)
            out.append(.init(id: id, start: cue.start, delay: cue.duration * phase, at: cue.at))
        }
        return out
    }
}

extension EffectScript.Particle {
    /// When and where a particle first touches a floor or a collider, if it lives to.
    var landing: (age: Double, point: CGPoint)? {
        if let hit = hits.first { return (hit.age, hit.point) }
        guard case let .bounce(floorY, _) = motion, gravity > 0.001 else { return nil }
        let y0 = min(origin.y, floorY)
        let disc = max(0, velocity.dy * velocity.dy - 2 * gravity * (y0 - floorY))
        let age = (-velocity.dy + sqrt(disc)) / gravity
        return age > 0 && age < life ? (age, CGPoint(x: origin.x + velocity.dx * age, y: floorY)) : nil
    }
}
