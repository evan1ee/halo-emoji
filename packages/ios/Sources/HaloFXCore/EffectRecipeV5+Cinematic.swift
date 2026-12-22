#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Phase 3 cinematic extensions for Schema 5: declarative 2D dynamic point lights (`visual.lights`),
/// shared scene-level force fields (`visual.forceFields`), analytical particle life/emission curves + velocity stretch,
/// and compile-time deterministic sub-emitters (`onDeath`, `onBounce`, `onInterval`, `pathHead`).
/// Platform-independent (Foundation-only, ADR-0015).
extension EffectRecipeV5 {
    package struct PointLightSpec: Sendable {
        package var id: String?
        package var at: FXAnchor
        package var color: EffectColor
        package var intensity: EffectParam
        package var radius: EffectParam
        package var start: RecipeTimeRef
        package var end: RecipeTimeRef?
        package var falloff: Double
        package var rim: Double
        /// Characters throw a shadow away from it.
        package var casts = false
    }

    package struct SceneForceFieldSpec: Sendable {
        package var id: String
        package var anchor: FXAnchor?
        package var strength: EffectParam?
        package var forces: FlowFieldModule.Forces
    }

    package struct LayerCurvesSpec: Sendable {
        package var sizeOverLife: [EffectScript.Particle.CurveKey] = []
        package var opacityOverLife: [EffectScript.Particle.CurveKey] = []
        package var colorOverLife: [EffectScript.Particle.ColorKey] = []
        package var emissionRate: [EffectScript.Particle.CurveKey] = []
    }

    package struct SubEmitterSpec: Sendable {
        package enum Trigger: String, Sendable {
            /// `onCapture`: where a field's `capture` consumed the particle, and only then.
            case onDeath, onBounce, onInterval, pathHead, onCapture
        }
        package var trigger: Trigger
        package var interval: Double
        package var count: Int
        package var shape: String
        package var layer: String?
        package var colors: [EffectColor]
        package var speed: EffectRecipe.Span
        package var angle: EffectRecipe.Span
        package var life: EffectRecipe.Span
        package var size: EffectRecipe.Span
        package var gravity: Double
        package var drag: Double
        package var trail: EffectRecipe.Span
        package var material: String?
        package var stretch: Double
        /// What the children have of their own (`visual.generations`): curves, emoji, a field that carries them, and children.
        package var curves: LayerCurvesSpec?
        package var glyphs: [String] = []
        package var forceField: String?
        package var subEmitters: [SubEmitterSpec] = []
        package var collides: [String] = []

        package var setsGenerations: Bool { curves != nil || !glyphs.isEmpty || forceField != nil || !subEmitters.isEmpty }
        /// This emitter and the deepest chain under it.
        package var depth: Int { 1 + (subEmitters.map(\.depth).max() ?? 0) }
    }

    package struct LayerExtrasSpec: Sendable {
        package var curves: LayerCurvesSpec?
        package var stretch: Double = 0
        package var forceField: String?
        package var subEmitters: [SubEmitterSpec] = []
        /// The layer's own native emoji for `glyph` particles (each particle picks one, seeded).
        package var glyphs: [String] = []
        /// Characters and events the layer is attached to (stage layers only).
        package var anchors = LayerAnchorSpec()
        /// The `visual.masks` shape it is cut to, and the `visual.colliders` it cannot pass through.
        package var mask: String?
        package var collides: [String] = []

        /// Whether anything but `glyphs` is set.
        package var changesParticles: Bool { curves != nil || stretch > 0 || forceField != nil || !subEmitters.isEmpty || !anchors.isEmpty || !collides.isEmpty }
        package var isEmpty: Bool { !changesParticles && glyphs.isEmpty }
    }

    /// A layer inside a field or an environment block: what it asks for beyond the plain layer the module spawns.
    package struct NestedLayerSpec: Sendable {
        /// `timing.start` when it names an event (beats and acts are resolved while parsing).
        package var start: RecipeTimeRef?
        package var extras = LayerExtrasSpec()
    }

    /// Registers the curves other blocks `ref` by name before anything reads them: a pass's `radius`, a ring's `size`. The
    /// blocks register the same curves again when they are composed.
    package func registerNamedCurves(on stage: inout EffectStage) {
        let timeline = stage.script.timeline, scale = stage.scale
        for shape in visualShapes where shape.shape == .ring {
            guard let name = shape.name else { continue }
            stage.namedCurves[name] = (shape.size ?? .number(shape.radius ?? 80)).resolve(timeline, named: stage.namedCurves, unit: scale)
        }
        for pass in visualPasses {
            guard let name = pass.name else { continue }
            stage.namedCurves[name] = (pass.radius ?? .number(0)).resolve(timeline, named: stage.namedCurves, unit: scale)
        }
    }

    /// Gives each of a layer's new particles a seeded pick of the layer's own emoji, which join the show's glyph table.
    package static func assignGlyphs(_ own: [String], layerName: String, from start: Int, into stage: inout EffectStage) {
        let base = stage.script.glyphs.count
        stage.script.glyphs += own
        func pick(_ particles: inout [EffectScript.Particle]) {
            for i in start..<max(start, particles.count) {
                let p = particles[i]
                let draw = abs(sin(p.phase * 12.9898 + p.origin.x * 0.0137 + p.delay * 78.233)) * 43758.5453
                particles[i].trail = Double(base + Int(draw.truncatingRemainder(dividingBy: Double(own.count))))
            }
        }
        switch layerName {
        case "back": pick(&stage.script.back)
        case "light": pick(&stage.script.light)
        default: pick(&stage.script.front)
        }
    }

    /// Gives a `bolt` layer's new particles their path. A strike is `size` long and centred where it spawns: along its velocity
    /// when it has one, else straight down. The kinks come from each particle's own phase, so nothing is drawn from the shared
    /// stream. Schema 5 only: earlier shows with `bolt` layers are pinned as they are.
    package static func strikeBolts(_ layer: EffectRecipe.Layer, from start: Int, into stage: inout EffectStage) {
        let scale = stage.scale
        func strike(_ particles: inout [EffectScript.Particle]) {
            for i in start..<max(start, particles.count) where particles[i].kind == .bolt && particles[i].points.isEmpty {
                let p = particles[i], length = p.size
                let heading = hypot(p.velocity.dx, p.velocity.dy) > 0.001 ? atan2(p.velocity.dy, p.velocity.dx) : .pi / 2
                let half = CGPoint(x: cos(heading) * length / 2, y: sin(heading) * length / 2)
                var kinks = SplitMix(seed: p.phase.bitPattern ^ UInt64(i - start))
                particles[i].points = ShapeGrowthModule.branchPath(
                    from: CGPoint(x: p.origin.x - half.x, y: p.origin.y - half.y), to: CGPoint(x: p.origin.x + half.x, y: p.origin.y + half.y),
                    kinks: 7, jitter: length * 0.12) { EffectStreams.unit(&kinks) }
                particles[i].velocity = .zero
                particles[i].size = max(1.2 * scale, length * 0.02)
            }
        }
        guard layer.kind == "bolt" else { return }
        switch layer.layer {
        case "back": strike(&stage.script.back)
        case "light": strike(&stage.script.light)
        default: strike(&stage.script.front)
        }
    }

    /// Runs a module that spawns `layer`, then applies the layer's own extras to the particles it left behind. The module has
    /// already baked their paths, so curves, stretch, sub-emitters and glyphs ride on the baked motion.
    package func compose(_ layer: EffectRecipe.Layer?, extras: LayerExtrasSpec, layerIndex: Int, into stage: inout EffectStage,
                         _ module: (inout EffectStage) -> Void) {
        guard let layer, !extras.isEmpty || layer.kind == "bolt" else { module(&stage); return }
        let start = switch layer.layer {
        case "back": stage.script.back.count
        case "light": stage.script.light.count
        default: stage.script.front.count
        }
        module(&stage)
        Self.strikeBolts(layer, from: start, into: &stage)
        if !extras.glyphs.isEmpty, layer.kind == "glyph" {
            Self.assignGlyphs(extras.glyphs, layerName: layer.layer, from: start, into: &stage)
        }
        if extras.changesParticles {
            applyLayerExtras(extras, layerIndex: layerIndex, layerName: layer.layer, startParticleIndex: start, into: &stage,
                             events: [:], eventCoords: [:], timeline: stage.script.timeline)
        }
    }

    /// Compiles `visual.lights` into `stage.script.pointLights` (capped at 8).
    package func compilePointLights(
        into stage: inout EffectStage,
        events: [String: InteractionEvent],
        eventCoords: [String: (t: Double, x: Double, y: Double)],
        timeline: EffectTimeline
    ) {
        let s = stage.scale
        for light in visualLights.prefix(8) {
            guard let startT = light.start.resolve(events: events, timeline: timeline) else { continue }
            let endT = light.end?.resolve(events: events, timeline: timeline) ?? EffectLimits.maximumDuration
            let origin = light.at.resolve(at: startT, characters: stage.script.characters, events: eventCoords,
                                          width: stage.width, height: stage.height)
            var anchorChar: String?
            var ox = 0.0, oy = 0.0
            if case let .character(cid, offX, offY) = light.at {
                anchorChar = cid
                ox = offX
                oy = offY
            }
            let intensityCurve = light.intensity.resolve(timeline, named: stage.namedCurves, unit: 1.0)
            let radiusCurve = light.radius.resolve(timeline, named: stage.namedCurves, unit: s)
            stage.script.pointLights.append(EffectScript.PointLight(
                position: origin,
                anchorCharacter: anchorChar,
                offsetX: ox,
                offsetY: oy,
                color: light.color,
                intensity: intensityCurve,
                radius: radiusCurve,
                start: startT,
                end: max(startT + 0.01, endT),
                falloff: light.falloff,
                rim: light.rim
            ))
            let last = stage.script.pointLights.count - 1
            if light.casts { stage.script.pointLights[last].casts = 0.62 }
            if let anchorChar { stage.script.pointLights[last].planeDepth = stage.script.characters.first { $0.id == anchorChar }?.planeDepth }
        }
    }

    /// Applies Phase 3 layer enhancements (over-life curves, emissionRate delay remapping, velocity stretch,
    /// shared scene forceField baking, and compile-time deterministic sub-emitters) to newly emitted particles.
    package func applyLayerExtras(
        _ extras: LayerExtrasSpec,
        layerIndex: Int,
        layerName: String,
        startParticleIndex: Int,
        into stage: inout EffectStage,
        events: [String: InteractionEvent],
        eventCoords: [String: (t: Double, x: Double, y: Double)],
        timeline: EffectTimeline,
        world: CollisionWorld = CollisionWorld()
    ) {
        let emittedCount: Int
        switch layerName {
        case "back": emittedCount = stage.script.back.count - startParticleIndex
        case "light": emittedCount = stage.script.light.count - startParticleIndex
        default: emittedCount = stage.script.front.count - startParticleIndex
        }
        guard emittedCount > 0 else { return }

        // 1. Apply curves, emissionRate, stretch, and optional shared forceField.
        let carry = carrier(extras.forceField, extras.collides, in: world, layerIndex: layerIndex, on: stage, eventCoords: eventCoords, timeline: timeline)

        // Compute emissionRate CDF if provided.
        let emissionCDF: [(u: Double, cdf: Double)] = {
            guard let rateKeys = extras.curves?.emissionRate, rateKeys.count >= 2 else { return [] }
            let sorted = rateKeys.sorted { $0.t < $1.t }
            var acc: [(Double, Double)] = [(sorted[0].t, 0)]
            var total = 0.0
            for i in 1..<sorted.count {
                let dt = max(0, sorted[i].t - sorted[i - 1].t)
                total += 0.5 * max(0, sorted[i - 1].value + sorted[i].value) * dt
                acc.append((sorted[i].t, total))
            }
            guard total > 1e-6 else { return [] }
            return acc.map { ($0.0, $0.1 / total) }
        }()

        func remapDelay(_ u: Double, minD: Double, maxD: Double) -> Double {
            guard !emissionCDF.isEmpty, maxD > minD else { return minD + (maxD - minD) * u }
            for i in 1..<emissionCDF.count {
                if u <= emissionCDF[i].cdf {
                    let span = max(emissionCDF[i].cdf - emissionCDF[i - 1].cdf, 1e-6)
                    let f = (u - emissionCDF[i - 1].cdf) / span
                    let remappedU = emissionCDF[i - 1].u + (emissionCDF[i].u - emissionCDF[i - 1].u) * f
                    return minD + (maxD - minD) * remappedU
                }
            }
            return maxD
        }

        let spawned = switch layerName {
        case "back": stage.script.back[startParticleIndex...]
        case "light": stage.script.light[startParticleIndex...]
        default: stage.script.front[startParticleIndex...]
        }
        let anchors = LayerAnchors(extras.anchors, until: (spawned.map(\.delay).max() ?? 0) + (spawned.map(\.life).max() ?? 0),
                                   on: stage, events: eventCoords)

        func transformParticle(_ p: inout EffectScript.Particle, localIndex: Int, minD: Double, maxD: Double) {
            if let curves = extras.curves {
                if !curves.sizeOverLife.isEmpty { p.sizeCurve = curves.sizeOverLife }
                if !curves.opacityOverLife.isEmpty { p.opacityCurve = curves.opacityOverLife }
                if !curves.colorOverLife.isEmpty { p.colorCurve = curves.colorOverLife }
                if !emissionCDF.isEmpty, emittedCount > 1 {
                    let frac = Double(localIndex) / Double(emittedCount - 1)
                    p.delay = remapDelay(frac, minD: minD, maxD: maxD)
                }
            }
            if extras.stretch > 0 { p.stretch = extras.stretch }
            // After `emissionRate` has settled when it is born, and before a field carries it from there.
            if let anchors { p = anchors.attach(p) }
            if let carry { p = carry(p) }
        }

        var parents: [EffectScript.Particle] = []
        switch layerName {
        case "back":
            let slice = stage.script.back[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.back.count {
                transformParticle(&stage.script.back[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if carry != nil { FlowFieldModule.Field.removeStillborn(&stage.script.back, from: startParticleIndex) }
            if !extras.collides.isEmpty { CollisionWorld.removeStillborn(&stage.script.back, from: startParticleIndex) }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.back[startParticleIndex...]) }
        case "light":
            let slice = stage.script.light[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.light.count {
                transformParticle(&stage.script.light[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if carry != nil { FlowFieldModule.Field.removeStillborn(&stage.script.light, from: startParticleIndex) }
            if !extras.collides.isEmpty { CollisionWorld.removeStillborn(&stage.script.light, from: startParticleIndex) }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.light[startParticleIndex...]) }
        default:
            let slice = stage.script.front[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.front.count {
                transformParticle(&stage.script.front[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if carry != nil { FlowFieldModule.Field.removeStillborn(&stage.script.front, from: startParticleIndex) }
            if !extras.collides.isEmpty { CollisionWorld.removeStillborn(&stage.script.front, from: startParticleIndex) }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.front[startParticleIndex...]) }
        }

        // 2. Compile-time deterministic sub-emitters baked into flat `EffectScript` arrays.
        for (subIdx, sub) in extras.subEmitters.enumerated() {
            compileSubEmitter(sub, parents: parents, layerIndex: layerIndex, subIndex: subIdx, defaultLayer: layerName, into: &stage,
                              eventCoords: eventCoords, timeline: timeline, world: world)
        }
    }

    /// Carries a particle through the shared field `id`. An anchored field is centred on its anchor at every moment, so it
    /// follows a character that moves.
    private func carrier(
        _ field: String?, _ collides: [String], in world: CollisionWorld, layerIndex: Int, on stage: EffectStage,
        eventCoords: [String: (t: Double, x: Double, y: Double)], timeline: EffectTimeline
    ) -> ((EffectScript.Particle) -> EffectScript.Particle)? {
        let solid = world.only(collides)
        guard let spec = field.flatMap({ id in visualForceFields.first { $0.id == id } }) else { return solid.map { solid in { solid.bake($0) } } }
        let strength = spec.strength?.resolve(timeline, named: stage.namedCurves, unit: 1.0)
        let field = FlowFieldModule.Field(spec.forces, stage: stage, seed: EffectNoise.derive(stage.seed, UInt64(0xF00D + layerIndex)))
        let width = stage.width, height = stage.height, characters = stage.script.characters
        let center: ((Double) -> CGPoint)? = spec.anchor.map { anchor in
            { t in anchor.resolve(at: t, characters: characters, events: eventCoords, width: width, height: height) }
        }
        if let solid { return { solid.bake($0, field: field, strength: strength, center: center) } }
        return { field.bake($0, step: 1.0 / 30, strength: strength, center: center) }
    }

    private func compileSubEmitter(
        _ sub: SubEmitterSpec,
        parents: [EffectScript.Particle],
        layerIndex: Int,
        subIndex: Int,
        defaultLayer: String,
        into stage: inout EffectStage,
        eventCoords: [String: (t: Double, x: Double, y: Double)],
        timeline: EffectTimeline,
        world: CollisionWorld,
        path: UInt64? = nil
    ) {
        guard let kind = EffectRecipe.kinds[sub.shape] else { return }
        var children: [EffectScript.Particle] = []
        let targetLayer = sub.layer ?? defaultLayer
        let material = sub.material.flatMap { EffectRecipe.materials[$0] }
        let s = stage.scale

        func emitChild(at pos: CGPoint, time: Double, parentColor: EffectColor, rng: inout SplitMix) {
            guard time <= EffectLimits.maximumDuration else { return }
            let uAngle = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
            let uSpeed = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
            let uLife = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
            let uSize = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
            let uTrail = Double(rng.next() >> 11) / Double(UInt64(1) << 53)
            let angle = sub.angle.at(uAngle)
            let speed = sub.speed.at(uSpeed) * s
            let life = max(0.05, sub.life.at(uLife))
            let size = max(0.5, sub.size.at(uSize) * s)
            let trail = sub.trail.at(uTrail)
            let color = sub.colors.isEmpty ? parentColor : sub.colors[Int(rng.next() % UInt64(sub.colors.count))]
            var child = EffectScript.Particle(
                kind: kind, color: color, origin: pos,
                velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                gravity: sub.gravity * s, drag: sub.drag, delay: time, life: life, size: size, trail: trail,
                material: material
            )
            child.stretch = sub.stretch
            children.append(child)
        }

        for (pIdx, parent) in parents.enumerated() {
            // Later generations draw from a seed of their own place in the family, so adding one never moves another.
            let subSeed = path.map { EffectNoise.derive($0, UInt64(pIdx)) }
                ?? EffectNoise.derive(stage.seed, UInt64(0x5B00_0000 ^ (layerIndex << 16) ^ (subIndex << 12) ^ pIdx))
            var rng = SplitMix(seed: subSeed)
            switch sub.trigger {
            case .onDeath, .onCapture:
                if sub.trigger == .onCapture, parent.captured == nil { continue }
                let deathTime = parent.delay + parent.life
                let deathPos = parent.position(at: parent.life)
                for _ in 0..<sub.count {
                    emitChild(at: deathPos, time: deathTime, parentColor: parent.color, rng: &rng)
                }
            case .onBounce:
                guard let hit = parent.landing else { continue }
                for _ in 0..<sub.count {
                    emitChild(at: hit.point, time: parent.delay + hit.age, parentColor: parent.color, rng: &rng)
                }
            case .onInterval:
                let step = max(0.03, sub.interval)
                var age = step
                var bursts = 0
                while age < parent.life && bursts < 24 {
                    let pos = parent.position(at: age)
                    for _ in 0..<sub.count {
                        emitChild(at: pos, time: parent.delay + age, parentColor: parent.color, rng: &rng)
                    }
                    age += step
                    bursts += 1
                }
            case .pathHead:
                guard parent.points.count >= 2 else { continue }
                let totalSteps = max(2, sub.count)
                let resampled = ShapeGrowthModule.resample(parent.points, totalSteps)
                for (k, pt) in resampled.enumerated() {
                    let u = Double(k) / Double(max(1, resampled.count - 1))
                    let t = parent.delay + u * parent.life
                    emitChild(at: pt, time: t, parentColor: parent.color, rng: &rng)
                }
            }
        }

        if let curves = sub.curves {
            for i in children.indices {
                children[i].sizeCurve = curves.sizeOverLife
                children[i].opacityCurve = curves.opacityOverLife
                children[i].colorCurve = curves.colorOverLife
            }
        }
        if let carry = carrier(sub.forceField, sub.collides, in: world, layerIndex: layerIndex, on: stage, eventCoords: eventCoords, timeline: timeline) {
            children = children.map(carry)
            FlowFieldModule.Field.removeStillborn(&children, from: 0)
            if !sub.collides.isEmpty { CollisionWorld.removeStillborn(&children, from: 0) }
        }
        let first: Int
        switch targetLayer {
        case "back": first = stage.script.back.count; children.forEach { stage.back($0) }
        case "light": first = stage.script.light.count; children.forEach { stage.light($0) }
        default: first = stage.script.front.count; children.forEach { stage.front($0) }
        }
        if !sub.glyphs.isEmpty, sub.shape == "glyph" { Self.assignGlyphs(sub.glyphs, layerName: targetLayer, from: first, into: &stage) }

        let family = path ?? EffectNoise.derive(stage.seed, UInt64(0x5C00_0000 ^ (layerIndex << 16) ^ (subIndex << 12)))
        for (index, next) in sub.subEmitters.enumerated() {
            compileSubEmitter(next, parents: children, layerIndex: layerIndex, subIndex: index, defaultLayer: targetLayer, into: &stage,
                              eventCoords: eventCoords, timeline: timeline, world: world, path: EffectNoise.derive(family, UInt64(0x6E00 + index)))
        }
    }

    /// How many particles one layer and all its generations have, at the busiest moment and altogether, from the recipe alone
    /// (S22). Births are taken as even over their window and every life as its longest, so it errs high. Mirrors
    /// `familySize` in `tools/spec-check/src/semantic.mjs`.
    package static func familySize(count: Double, delay: EffectRecipe.Span, life: EffectRecipe.Span, subEmitters: [SubEmitterSpec]) -> (live: Int, total: Int) {
        struct Wave { var count, from, to, shortest, longest: Double }
        var waves = [Wave(count: count.rounded(.down), from: min(delay.low, delay.high), to: max(delay.low, delay.high),
                          shortest: min(life.low, life.high), longest: max(life.low, life.high))]
        func add(_ subs: [SubEmitterSpec], to parent: Wave) {
            for sub in subs {
                var bursts = Double(sub.count), from = parent.from, to = parent.to + parent.longest
                switch sub.trigger {
                case .onDeath: from += parent.shortest
                case .onBounce, .onCapture: break
                case .pathHead: bursts = Double(max(2, sub.count))
                case .onInterval:
                    let step = max(0.03, sub.interval)
                    from += step
                    bursts *= max(0, min(24, (parent.longest / step - 1e-9).rounded(.down)))
                    to = max(from, to)
                }
                let wave = Wave(count: parent.count * bursts, from: from, to: to, shortest: min(sub.life.low, sub.life.high), longest: max(sub.life.low, sub.life.high))
                waves.append(wave)
                add(sub.subEmitters, to: wave)
            }
        }
        add(subEmitters, to: waves[0])
        func live(_ t: Double) -> Double {
            waves.reduce(0) { sum, w in
                if w.to - w.from < 1e-9 { return sum + (t >= w.from && t <= w.from + w.longest ? w.count : 0) }
                return sum + w.count * max(0, min(t, w.to) - max(t - w.longest, w.from)) / (w.to - w.from)
            }
        }
        let busiest = waves.flatMap { [$0.from, $0.to, $0.from + $0.longest, $0.to + $0.longest] }.map(live).max() ?? 0
        return (Int(busiest.rounded(.up)), Int(waves.map(\.count).reduce(0, +)))
    }

    static let maximumGenerations = 3
    static let maximumFamily = 2000
}
