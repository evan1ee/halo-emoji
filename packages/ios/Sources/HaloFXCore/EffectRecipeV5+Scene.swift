#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Schema 5 blocks a whole scene shares (registry 24, ADR-0037): `visual.colliders`, `visual.masks`, `visual.liquids`,
/// `stage.camera.depth`, and sound and touch that change while they last. Specs, parsing, checks, and what they compile to.
extension EffectRecipeV5 {
    package struct ColliderSpec: Sendable {
        package var id: String
        package var shape: CollisionWorld.Shape
        package var at: FXAnchor
        package var to: FXAnchor?
        package var radius: EffectParam?
        package var angle = 0.0
        package var bounce = 0.4
        package var friction = 0.1
        package var absorb = false
        package var start: RecipeTimeRef?
        package var end: RecipeTimeRef?
        package var emits: String?
    }

    package struct MaskSpec: Sendable {
        package var id: String
        package var kind: EffectScript.Mask.Kind
        package var at: FXAnchor
        package var radius: EffectParam
        package var width: EffectParam?
        package var angle: EffectParam?
        package var points: [CGPoint] = []
        package var soft = 2.0
        package var outside = false
        package var start: RecipeTimeRef?
        package var end: RecipeTimeRef?
    }

    package struct LiquidSpec: Sendable {
        package struct Surface: Sendable {
            package var level: EffectParam
            package var left = 0.0
            package var right = 1.0
            package var amplitude = 3.0
            package var wavelength = 160.0
        }
        package struct Blobs: Sendable {
            package var count: Int
            package var at: FXAnchor
            package var spread = 6.0
            package var speed = EffectRecipe.Span(0, 0)
            package var angle = EffectRecipe.Span(0, .pi * 2)
            package var size: EffectRecipe.Span
            package var gravity = 700.0
            package var drag = 0.0
            package var start: RecipeTimeRef?
            package var over = 0.0
            package var life = 2.0
        }
        package struct Impact: Sendable {
            package var t: RecipeTimeRef
            package var at: FXAnchor
            package var strength = 14.0
        }
        package var colors: [EffectColor]
        package var opacity = 0.85
        package var refraction = 0.5
        package var thickness = 0.2
        package var surface: Surface?
        package var blobs: Blobs?
        package var impacts: [Impact] = []
        package var behind = false
        package var collides: [String] = []
        package var mask: String?
        package var start: RecipeTimeRef?
        package var end: RecipeTimeRef?
    }

    /// `audio.tracks[].events[].curves` and `at`.
    package struct SoundChangeSpec: Sendable {
        package var gain: EffectParam?
        package var pan: EffectParam?
        package var pitch: EffectParam?
        package var cutoff: EffectParam?

        package var params: [(key: String, param: EffectParam?)] { [("gain", gain), ("pan", pan), ("pitch", pitch), ("cutoff", cutoff)] }
    }

    package struct DuckSpec: Sendable, Equatable {
        package var amount = 0.6
        package var attack = 0.03
        package var release = 0.35
    }

    /// The blocks above, and who is cut to which mask.
    package struct SceneSpec: Sendable {
        package var colliders: [ColliderSpec] = []
        package var masks: [MaskSpec] = []
        package var liquids: [LiquidSpec] = []
        package var chains: [ChainSpec] = []
        /// `mask` by block: shapes, FX cues, characters. Layers carry theirs in `LayerExtrasSpec`.
        package var shapeMasks: [String?] = []
        package var fxMasks: [String?] = []
        package var duck: DuckSpec?
    }

    // MARK: Parsing

    static func parseScene(_ json: [String: Any]) -> SceneSpec {
        let visual = json["visual"] as? [String: Any] ?? [:]
        func items(_ holder: [String: Any], _ key: String) -> [[String: Any]] { holder[key] as? [[String: Any]] ?? [] }
        func time(_ raw: Any?) -> RecipeTimeRef? { raw.map(timeRef) }
        var scene = SceneSpec()
        scene.colliders = items(visual, "colliders").compactMap { d in
            guard let id = d["id"] as? String, let at = anchor(d["at"]) else { return nil }
            let shape: CollisionWorld.Shape
            switch d["kind"] as? String {
            case "circle": shape = .circle
            case "capsule": shape = .capsule
            case "slope": shape = .slope
            default: return nil
            }
            var spec = ColliderSpec(id: id, shape: shape, at: at, to: anchor(d["to"]), radius: param(d["radius"]))
            spec.angle = num(d["angle"]) ?? 0
            spec.bounce = num(d["bounce"]) ?? spec.bounce
            spec.friction = num(d["friction"]) ?? spec.friction
            spec.absorb = d["absorb"] as? Bool ?? false
            (spec.start, spec.end, spec.emits) = (time(d["start"]), time(d["end"]), d["emits"] as? String)
            return spec
        }
        scene.masks = items(visual, "masks").compactMap { d in
            guard let id = d["id"] as? String, let kind = (d["kind"] as? String).flatMap(EffectScript.Mask.Kind.init(rawValue:)),
                  let at = anchor(d["at"]), let radius = param(d["radius"]) else { return nil }
            var spec = MaskSpec(id: id, kind: kind, at: at, radius: radius, width: param(d["width"]), angle: param(d["angle"]))
            spec.points = (d["points"] as? [Any] ?? []).compactMap { point($0).map { CGPoint(x: $0[0], y: $0[1]) } }
            spec.soft = num(d["soft"]) ?? spec.soft
            spec.outside = d["keep"] as? String == "outside"
            (spec.start, spec.end) = (time(d["start"]), time(d["end"]))
            return spec
        }
        scene.liquids = items(visual, "liquids").compactMap { d in
            var spec = LiquidSpec(colors: (d["colors"] as? [Any] ?? []).compactMap(parseColor))
            guard !spec.colors.isEmpty else { return nil }
            spec.opacity = num(d["opacity"]) ?? spec.opacity
            spec.refraction = num(d["refraction"]) ?? spec.refraction
            spec.thickness = num(d["thickness"]) ?? spec.thickness
            if let s = d["surface"] as? [String: Any] {
                guard let level = param(s["level"]) else { return nil }
                let x = point(s["x"]) ?? [0, 1]
                spec.surface = .init(level: level, left: min(x[0], x[1]), right: max(x[0], x[1]), amplitude: num(s["amplitude"]) ?? 3, wavelength: num(s["wavelength"]) ?? 160)
            }
            if let b = d["blobs"] as? [String: Any] {
                guard let count = (b["count"] as? NSNumber)?.intValue, let at = anchor(b["at"]), b["size"] != nil else { return nil }
                var blobs = LiquidSpec.Blobs(count: min(max(count, 1), 24), at: at, size: parseSpan(b["size"], default: .init(8, 8)))
                blobs.spread = num(b["spread"]) ?? blobs.spread
                blobs.speed = parseSpan(b["speed"], default: blobs.speed)
                blobs.angle = parseSpan(b["angle"], default: blobs.angle)
                blobs.gravity = num(b["gravity"]) ?? blobs.gravity
                blobs.drag = num(b["drag"]) ?? 0
                blobs.start = time(b["start"])
                blobs.over = num(b["over"]) ?? 0
                blobs.life = num(b["life"]) ?? blobs.life
                spec.blobs = blobs
            }
            spec.impacts = items(d, "impacts").compactMap { i in
                anchor(i["at"]).map { .init(t: timeRef(i["t"]), at: $0, strength: num(i["strength"]) ?? 14) }
            }
            spec.behind = d["layer"] as? String == "back"
            spec.collides = d["collides"] as? [String] ?? []
            spec.mask = d["mask"] as? String
            (spec.start, spec.end) = (time(d["start"]), time(d["end"]))
            return spec
        }
        scene.chains = parseChains(visual)
        scene.shapeMasks = items(visual, "shapes").map { $0["mask"] as? String }
        scene.fxMasks = items(json, "fx").map { $0["mask"] as? String }
        if let duck = (json["audio"] as? [String: Any])?["duck"] as? [String: Any] {
            scene.duck = DuckSpec(amount: num(duck["amount"]) ?? 0.6, attack: num(duck["attack"]) ?? 0.03, release: num(duck["release"]) ?? 0.35)
        }
        return scene
    }

    static func param(_ raw: Any?) -> EffectParam? { decodeJSON(raw) ?? num(raw).map { .number($0) } }

    // MARK: Checks

    /// What the checks in `problems` know about the rest of the recipe.
    struct SceneChecks {
        var anchor: (FXAnchor, String) -> Void
        var time: (RecipeTimeRef, String) -> Void
        var param: (EffectParam?, String) -> Void
        var report: (String) -> Void
    }

    func checkScene(_ check: SceneChecks) {
        var ids = Set<String>()
        for (i, c) in scene.colliders.enumerated() {
            let path = "/visual/colliders/\(i)"
            if !ids.insert(c.id).inserted { check.report("\(path)/id: duplicate collider `\(c.id)` (S3)") }
            check.anchor(c.at, "\(path)/at")
            if let to = c.to { check.anchor(to, "\(path)/to") }
            check.param(c.radius, "\(path)/radius")
            if let start = c.start { check.time(start, "\(path)/start") }
            if let end = c.end { check.time(end, "\(path)/end") }
            if c.shape == .slope {
                if c.radius != nil { check.report("\(path)/radius: a `slope` is solid everywhere below its line (S5)") }
            } else if c.radius == nil { check.report("\(path): a `circle` and a `capsule` need a `radius` (S5)") }
            if (c.shape == .capsule) != (c.to != nil) { check.report("\(path)/to: a `capsule`, and only a capsule, has a second end (S5)") }
            if c.shape != .slope, c.angle != 0 { check.report("\(path)/angle: only a `slope` is tilted (S5)") }
        }
        var masks = Set<String>()
        for (i, m) in scene.masks.enumerated() {
            let path = "/visual/masks/\(i)"
            if !masks.insert(m.id).inserted { check.report("\(path)/id: duplicate mask `\(m.id)` (S3)") }
            check.anchor(m.at, "\(path)/at")
            for (key, value) in [("radius", m.radius), ("width", m.width), ("angle", m.angle)] { check.param(value, "\(path)/\(key)") }
            if let start = m.start { check.time(start, "\(path)/start") }
            if let end = m.end { check.time(end, "\(path)/end") }
            if (m.kind == .path) != !m.points.isEmpty { check.report("\(path)/points: a `path`, and only a path, has `points` (S5)") }
            if (m.kind == .ring) != (m.width != nil) { check.report("\(path)/width: a `ring`, and only a ring, has a `width` (S5)") }
            if m.angle != nil, m.kind == .circle || m.kind == .ring { check.report("\(path)/angle: a `\(m.kind.rawValue)` looks the same at every angle (S5)") }
        }
        func masked(_ id: String?, _ path: String) {
            if let id, !masks.contains(id) { check.report("\(path)/mask: unknown mask `\(id)` (S3)") }
        }
        func stopped(_ list: [String], _ path: String) {
            for id in list where !ids.contains(id) { check.report("\(path)/collides: unknown collider `\(id)` (S3)") }
        }
        for (i, id) in scene.shapeMasks.enumerated() {
            masked(id, "/visual/shapes/\(i)")
            if id != nil, i < visualShapes.count, visualShapes[i].shape == .ring { check.report("/visual/shapes/\(i)/mask: a `ring` is drawn by a pass, which cannot be cut (S5)") }
        }
        for (i, id) in scene.fxMasks.enumerated() { masked(id, "/fx/\(i)") }
        for (i, ch) in characters.enumerated() { masked(ch.mask, "/characters/\(i)") }
        for (i, l) in scene.liquids.enumerated() {
            let path = "/visual/liquids/\(i)"
            masked(l.mask, path)
            stopped(l.collides, path)
            if l.colors.count > 2 { check.report("\(path)/colors: a liquid has two colours, its body and the light through its edge (S5)") }
            if l.surface == nil, l.blobs == nil { check.report("\(path): a liquid needs a `surface`, `blobs`, or both (S5)") }
            if l.surface == nil, !l.impacts.isEmpty { check.report("\(path)/impacts: only a `surface` can ripple (S5)") }
            if l.blobs == nil, !l.collides.isEmpty { check.report("\(path)/collides: only `blobs` can strike a collider (S5)") }
            check.param(l.surface?.level, "\(path)/surface/level")
            if let blobs = l.blobs {
                check.anchor(blobs.at, "\(path)/blobs/at")
                if let start = blobs.start { check.time(start, "\(path)/blobs/start") }
            }
            for (k, impact) in l.impacts.enumerated() {
                check.time(impact.t, "\(path)/impacts/\(k)/t")
                check.anchor(impact.at, "\(path)/impacts/\(k)/at")
            }
            if let start = l.start { check.time(start, "\(path)/start") }
            if let end = l.end { check.time(end, "\(path)/end") }
        }
        checkChains(check, masked: masked, stopped: stopped)
        /// A layer's mask and colliders, and its children's.
        func layer(_ extras: LayerExtrasSpec, _ base: EffectRecipe.Layer?, _ path: String, carried: Bool, touch: Bool) {
            masked(extras.mask, path)
            if touch, extras.mask != nil { check.report("\(path)/mask: interaction layers are drawn over everything, uncut (S5)") }
            stopped(extras.collides, path)
            if !extras.collides.isEmpty {
                if carried || touch { check.report("\(path)/collides: only `visual.layers` can meet a collider (S5)") }
                if extras.anchors.follow { check.report("\(path)/collides: particles that follow a character cannot also be stopped (S5)") }
                if let base {
                    if extras.forceField == nil, base.movesItself { check.report("\(path)/collides: this motion keeps to its own path; use plain flight or a `forceField` (S5)") }
                    if base.sway != nil || base.bob != nil { check.report("\(path)/collides: `sway` and `bob` would carry it through the collider (S5)") }
                    if ["stroke", "beam", "bolt", "ray", "ribbon", "arc"].contains(base.kind) { check.report("\(path)/collides: a `\(base.kind)` does not fly (S5)") }
                }
            }
            func children(_ subs: [SubEmitterSpec], _ path: String) {
                for (si, sub) in subs.enumerated() {
                    stopped(sub.collides, "\(path)/subEmitters/\(si)")
                    children(sub.subEmitters, "\(path)/subEmitters/\(si)")
                }
            }
            children(extras.subEmitters, path)
        }
        for (i, extras) in visualLayerExtras.enumerated() { layer(extras, i < visualLayers.count ? visualLayers[i] : nil, "/visual/layers/\(i)", carried: false, touch: false) }
        for (i, host) in visualFieldHosts.enumerated() { layer(host.extras, nil, "/visual/fields/\(i)/layer", carried: true, touch: false) }
        for (i, host) in visualEnvironmentHosts.enumerated() { layer(host.extras, nil, "/visual/environment/\(i)/layer", carried: true, touch: false) }
        for (i, extras) in interactionExtras.enumerated() { layer(extras, nil, "/interaction/\(i)/layer", carried: false, touch: true) }

        for (i, cue) in audioCues.enumerated() {
            for (key, value) in cue.changes?.params ?? [] { check.param(value, "/audio/\(i)/curves/\(key)") }
            if let at = cue.at { check.anchor(at, "/audio/\(i)/at") }
            if cue.at != nil, cue.x != nil || cue.changes?.pan != nil { check.report("/audio/\(i)/at: say where it is once: `at`, `x` or `curves.pan` (S5)") }
        }
        for (i, event) in hapticEvents.enumerated() {
            guard let curves = event.curves else { continue }
            check.param(curves.intensity, "/haptics/\(i)/curves/intensity")
            check.param(curves.sharpness, "/haptics/\(i)/curves/sharpness")
            if !EffectRecipe.continuousTouch.contains(event.kind) { check.report("/haptics/\(i)/curves: a `\(event.kind)` is over at once; only `swell`, `pulse`, `rumble` and `ramp` last (S5)") }
        }
    }

    // MARK: Compiling

    /// Turns names and times into places on one stage.
    struct SceneContext {
        let stage: EffectStage
        let events: [String: InteractionEvent]
        let timeline: EffectTimeline
        let coords: [String: (t: Double, x: Double, y: Double)]

        func time(_ ref: RecipeTimeRef?) -> Double? { ref?.resolve(events: events, timeline: timeline) }

        func point(_ anchor: FXAnchor, _ t: Double) -> CGPoint {
            anchor.resolve(at: t, characters: stage.script.characters, events: coords, width: stage.width, height: stage.height)
        }

        func place(_ anchor: FXAnchor) -> CollisionWorld.Place {
            guard case .character = anchor else { return .fixed(point(anchor, 0)) }
            let last = Int((EffectLimits.maximumDuration / CollisionWorld.Place.step).rounded(.up))
            return .moving((0...last).map { point(anchor, Double($0) * CollisionWorld.Place.step) })
        }

        func depth(of anchor: FXAnchor) -> Double? {
            guard case let .character(id, _, _) = anchor else { return nil }
            return stage.script.characters.first { $0.id == id }?.planeDepth
        }

        func curve(_ param: EffectParam?, unit: Double = 1) -> EffectCurve? { param?.resolve(timeline, named: stage.namedCurves, unit: unit) }

        /// A named curve is in stage points; a share or a ratio that refers to one reads design points' worth.
        func share(_ param: EffectParam?) -> EffectCurve? {
            guard let param else { return nil }
            guard case .ref = param else { return curve(param) }
            return curve(param)?.scaled(1 / stage.scale)
        }
    }

    func collisionWorld(_ context: SceneContext) -> CollisionWorld {
        let used = Set(visualLayerExtras.flatMap(\.allCollides) + scene.liquids.flatMap(\.collides) + scene.chains.flatMap(\.collides))
        guard !used.isEmpty else { return CollisionWorld() }
        let s = context.stage.scale
        return CollisionWorld(colliders: scene.colliders.filter { used.contains($0.id) }.map { c in
            let radius = context.curve(c.radius, unit: s) ?? .constant(0)
            return .init(id: c.id, shape: c.shape, at: context.place(c.at), to: c.to.map(context.place),
                         radius: EffectCurve(keys: radius.keys.map { .init(t: $0.t, value: max(4 * s, $0.value), ease: $0.ease) }),
                         angle: c.angle, bounce: c.bounce, friction: c.friction, absorb: c.absorb,
                         start: context.time(c.start) ?? 0, end: context.time(c.end) ?? .infinity, emits: c.emits)
        }, scale: s)
    }

    /// `visual.masks` in order, so `maskIndex` is the place in the recipe.
    func compileMasks(into stage: inout EffectStage, _ context: SceneContext) {
        let s = stage.scale
        stage.script.masks = scene.masks.map { m in
            let start = context.time(m.start) ?? 0, end = context.time(m.end) ?? EffectLimits.maximumDuration
            var track: ParticleTrack?
            if case .character = m.at {
                let samples = max(1, Int(((min(end, EffectLimits.maximumDuration) - start) / Self.passStep).rounded(.up)))
                track = ParticleTrack(step: Self.passStep, points: (0...samples).map { context.point(m.at, start + Double($0) * Self.passStep) })
            }
            return .init(kind: m.kind, center: context.point(m.at, start), centerTrack: track, radius: context.curve(m.radius, unit: s) ?? .constant(0),
                         width: context.curve(m.width, unit: s) ?? .constant(0), angle: context.share(m.angle) ?? .constant(0), points: m.points,
                         soft: m.soft * s, outside: m.outside, start: start, end: end, planeDepth: context.depth(of: m.at))
        }
    }

    func maskIndex(_ id: String?) -> Int? { id.flatMap { id in scene.masks.firstIndex { $0.id == id } } }

    /// Cuts and places in depth whatever was drawn since `marks`.
    static func tag(since marks: [Int], mask: Int?, depth: Double?, _ stage: inout EffectStage) {
        guard mask != nil || depth != nil else { return }
        func tag(_ particles: inout [EffectScript.Particle], from first: Int) {
            for i in first..<max(first, particles.count) {
                if let mask { particles[i].maskIndex = mask }
                if let depth, particles[i].planeDepth == nil { particles[i].planeDepth = depth }
            }
        }
        tag(&stage.script.back, from: marks[0])
        tag(&stage.script.light, from: marks[1])
        tag(&stage.script.front, from: marks[2])
    }

    func compileLiquids(into stage: inout EffectStage, _ context: SceneContext, world: CollisionWorld) {
        let s = stage.scale
        for (index, spec) in scene.liquids.enumerated() {
            var random = SplitMix(seed: EffectNoise.derive(stage.seed, UInt64(0x11D0_0000 + index)))
            func unit() -> Double { EffectStreams.unit(&random) }
            var liquid = EffectScript.Liquid(
                colors: spec.colors, opacity: spec.opacity, refraction: spec.refraction, thickness: spec.thickness, surface: nil, blobs: [], ripples: [],
                behind: spec.behind, start: context.time(spec.start) ?? 0, end: context.time(spec.end) ?? EffectLimits.maximumDuration, scale: s, maskIndex: maskIndex(spec.mask))
            let phase = unit() * 2 * .pi
            if let surface = spec.surface {
                let level = context.share(surface.level) ?? .constant(1)
                liquid.surface = .init(level: level.scaled(stage.height), left: surface.left * stage.width, right: surface.right * stage.width,
                                       amplitude: surface.amplitude * s, wavelength: max(20, surface.wavelength) * s, phase: phase)
            }
            liquid.ripples = spec.impacts.compactMap { impact in
                context.time(impact.t).map { .init(time: $0, x: context.point(impact.at, $0).x, strength: impact.strength * s) }
            }
            if let blobs = spec.blobs {
                let start = context.time(blobs.start) ?? liquid.start, own = world.only(spec.collides)
                for k in 0..<blobs.count {
                    let draws = (0..<6).map { _ in unit() }
                    let delay = start + (blobs.count > 1 ? blobs.over * (Double(k) + (draws[0] - 0.5) * 0.7).clamped(0, Double(blobs.count - 1)) / Double(blobs.count - 1) : 0)
                    let home = context.point(blobs.at, delay), around = draws[1] * 2 * .pi, away = blobs.spread * s * draws[2].squareRoot()
                    let angle = blobs.angle.at(draws[3]), speed = blobs.speed.at(draws[4]) * s
                    var blob = EffectScript.Particle(
                        kind: .drop, color: spec.colors[0], origin: CGPoint(x: home.x + cos(around) * away, y: home.y + sin(around) * away),
                        velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed), gravity: blobs.gravity * s, drag: blobs.drag,
                        delay: delay, life: blobs.life, size: max(1, blobs.size.at(draws[5]) * s))
                    if let own { blob = own.bake(blob) }
                    if let (age, ripple) = liquid.entry(of: blob) {
                        // It goes under before it is gone, and only then.
                        blob.life = min(blob.life, age + 0.14)
                        blob.hits.removeAll { $0.age > age }
                        liquid.ripples.append(ripple)
                    }
                    if blob.life > 0 { liquid.blobs.append(blob) }
                }
            }
            stage.script.liquids.append(liquid)
        }
    }

    /// The newest `count` fragments stand where their character stands.
    static func tag(fragments count: Int, like track: CharacterTrack, _ stage: inout EffectStage) {
        guard track.maskIndex != nil || track.planeDepth != nil else { return }
        let all = stage.script.emojiFragments.count
        for i in max(0, all - count)..<all {
            stage.script.emojiFragments[i].maskIndex = track.maskIndex
            stage.script.emojiFragments[i].planeDepth = track.planeDepth
        }
    }

    /// `interaction.fx.assemble`: the actor's pieces, each on a flight played backwards, so every one lands on its own place.
    /// With `from`, they leave from that character's places and change into the actor's picture on the way.
    func compileAssembly(_ act: ActionSpec, start: Double, track: CharacterTrack, baseSide: Double, into stage: inout EffectStage, unit: () -> Double) {
        let s = stage.scale, end = min(start + act.duration, EffectLimits.maximumDuration), span = end - start
        guard span > 0.01, let pose = track.pose(at: min(max(end, track.start), track.end)) else { return }
        let source = act.from.flatMap { id in stage.script.characters.first { $0.id == id } }
        let old = source.flatMap { $0.pose(at: min(max(start, $0.start), $0.end)) }
        let grid = max(2, min(6, act.params["grid"]?.intValue ?? 4))
        let speed = (act.params["speed"]?.doubleValue ?? 260) * s * act.intensity, gravity = (act.params["gravity"]?.doubleValue ?? 320) * s

        /// Where a cell stands in a character, as it is drawn: turned, stretched, and mirrored when it faces the other way.
        func cell(_ gx: Int, _ gy: Int, _ p: CharacterPose) -> CGPoint {
            let x = (Double(gx) + 0.5 - Double(grid) * 0.5) / Double(grid) * baseSide * p.scaleX * (p.flipX ? -1 : 1)
            let y = (Double(gy) + 0.5 - Double(grid) * 0.5) / Double(grid) * baseSide * p.scaleY
            let c = cos(p.rotation), n = sin(p.rotation)
            return CGPoint(x: p.x * stage.width + x * c - y * n, y: p.y * stage.height + x * n + y * c)
        }
        for gy in 0..<grid {
            for gx in 0..<grid {
                let home = cell(gx, gy, pose), draws = (0..<4).map { _ in unit() }
                let arrive = span * (0.72 + 0.24 * draws[0])
                var piece = EffectScript.EmojiFragment(
                    emoji: pose.emoji, uvMin: SIMD2(Float(gx) / Float(grid), Float(gy) / Float(grid)),
                    uvMax: SIMD2(Float(gx + 1) / Float(grid), Float(gy + 1) / Float(grid)), origin: home, velocity: .zero, gravity: gravity, drag: 0,
                    delay: start, life: span, size: baseSide * pose.scaleX / Double(grid), spin: (draws[1] - 0.5) * 9, rotation: pose.rotation)
                piece.assembly = .init(arrive: arrive, flipX: pose.flipX, appear: old == nil ? min(0.18, span * 0.3) : 0, leave: false)
                if let old {
                    let left = cell(gx, gy, old)
                    piece.gravity = gravity * (draws[2] * 2 - 1) * 1.6
                    piece.velocity = EffectVector(dx: (left.x - home.x) / arrive, dy: (left.y - home.y) / arrive - 0.5 * piece.gravity * arrive)
                    piece.spin = (old.rotation - pose.rotation + (draws[1] < 0.5 ? -2 : 2) * .pi) / arrive
                    var away = piece
                    away.emoji = old.emoji
                    away.assembly?.flipX = old.flipX
                    away.assembly?.leave = true
                    stage.script.emojiFragments.append(away)
                } else {
                    let angle = atan2(home.y - pose.y * stage.height, home.x - pose.x * stage.width) + (draws[2] - 0.5) * 0.9
                    let fast = speed * (0.6 + 0.8 * draws[3])
                    piece.velocity = EffectVector(dx: cos(angle) * fast, dy: sin(angle) * fast)
                }
                stage.script.emojiFragments.append(piece)
            }
        }
        Self.tag(fragments: grid * grid * (old == nil ? 1 : 2), like: track, &stage)
        // The last piece clicks into place.
        stage.light(.init(kind: .flash, color: EffectColor(red: 1, green: 0.97, blue: 0.9), origin: CGPoint(x: pose.x * stage.width, y: pose.y * stage.height),
                          velocity: .zero, delay: start + span * 0.96, life: 0.16, size: 70 * s * act.intensity))
    }

    /// The changes of one cue while it sounds.
    func soundChanges(_ cue: AudioCueSpec, _ context: SceneContext) -> EffectScript.Cue.Motion? {
        guard cue.changes != nil || cue.at != nil else { return nil }
        var motion = EffectScript.Cue.Motion()
        motion.gain = context.share(cue.changes?.gain)
        motion.pitch = context.share(cue.changes?.pitch)
        motion.cutoff = context.share(cue.changes?.cutoff)
        if let pan = context.share(cue.changes?.pan) { motion.pan = EffectCurve(keys: pan.keys.map { .init(t: $0.t, value: $0.value * 2 - 1, ease: $0.ease) }) }
        if case .character? = cue.at, let at = cue.at {
            // As finely as characters are solved.
            let samples = Int((EffectLimits.maximumDuration * 30).rounded(.up)), width = context.stage.width
            let keys = (0...samples).map { k in EffectCurve.Key(t: Double(k) / 30, value: (context.point(at, Double(k) / 30).x / width * 2 - 1).clamped(-1, 1)) }
            if let first = keys.first, keys.contains(where: { $0.value != first.value }) { motion.pan = EffectCurve(keys: keys) }
        }
        return motion.isEmpty ? nil : motion
    }
}

extension EffectScript.Liquid {
    /// When a falling drop goes through the surface, and the ripple it strikes there.
    func entry(of blob: EffectScript.Particle) -> (age: Double, ripple: Ripple)? {
        guard surface != nil else { return nil }
        let step = 1.0 / 240
        func under(_ age: Double) -> Bool {
            let p = blob.position(at: age)
            return top(at: p.x, blob.delay + age).map { p.y >= $0 } ?? false
        }
        // One that starts below (a spout) strikes only when it comes back.
        var was = under(0)
        for k in 1...max(1, Int((blob.life / step).rounded(.up))) {
            let age = Double(k) * step, now = under(age)
            defer { was = now }
            guard now, !was else { continue }
            let a = blob.position(at: age - step), b = blob.position(at: age), speed = hypot(b.x - a.x, b.y - a.y) / step
            return (age, Ripple(time: blob.delay + age, x: b.x, strength: min(26 * scale, blob.size * (0.35 + speed / (900 * scale)))))
        }
        return nil
    }
}

extension EffectRecipe {
    /// Touches that last.
    package static let continuousTouch: Set<String> = ["swell", "pulse", "rumble", "ramp"]

    package struct TouchCurves: Decodable, Sendable {
        package var intensity: EffectParam?
        package var sharpness: EffectParam?
    }
}

extension EffectRecipe.Layer {
    /// Whether its motion is anything but plain flight.
    var movesItself: Bool {
        wave != nil || orbit == true || spring != nil || homing != nil || bounce != nil || figureEight != nil || bezier != nil || gust != nil || glide != nil
    }
}

extension EffectRecipeV5.LayerExtrasSpec {
    /// The colliders this layer or anything it leaves behind can meet.
    var allCollides: [String] {
        func all(_ subs: [EffectRecipeV5.SubEmitterSpec]) -> [String] { subs.flatMap { $0.collides + all($0.subEmitters) } }
        return collides + all(subEmitters)
    }
}

extension Double {
    func clamped(_ low: Double, _ high: Double) -> Double { min(max(self, low), high) }
}
