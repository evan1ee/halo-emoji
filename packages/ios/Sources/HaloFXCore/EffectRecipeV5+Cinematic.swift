import Foundation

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
            case onDeath, onBounce, onInterval, pathHead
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
    }

    package struct LayerExtrasSpec: Sendable {
        package var curves: LayerCurvesSpec?
        package var stretch: Double = 0
        package var forceField: String?
        package var subEmitters: [SubEmitterSpec] = []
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
        timeline: EffectTimeline
    ) {
        let emittedCount: Int
        switch layerName {
        case "back": emittedCount = stage.script.back.count - startParticleIndex
        case "light": emittedCount = stage.script.light.count - startParticleIndex
        default: emittedCount = stage.script.front.count - startParticleIndex
        }
        guard emittedCount > 0 else { return }

        // 1. Apply curves, emissionRate, stretch, and optional shared forceField.
        let fieldSpec = extras.forceField.flatMap { fid in visualForceFields.first { $0.id == fid } }
        let strengthCurve = fieldSpec?.strength?.resolve(timeline, named: stage.namedCurves, unit: 1.0)
        let baseField: FlowFieldModule.Field? = fieldSpec.map { spec in
            var forces = spec.forces
            if let anchor = spec.anchor {
                let pt = anchor.resolve(at: 0, characters: stage.script.characters, events: eventCoords,
                                        width: stage.width, height: stage.height)
                let fx = pt.x / max(stage.width, 1), fy = pt.y / max(stage.height, 1)
                if var vs = forces.vortices {
                    for i in vs.indices { vs[i] = .init(at: [fx, fy], strength: vs[i].strength, radius: vs[i].radius) }
                    forces.vortices = vs
                }
                if var attrs = forces.attractors {
                    for i in attrs.indices { attrs[i] = .init(at: [fx, fy], strength: attrs[i].strength, radius: attrs[i].radius) }
                    forces.attractors = attrs
                }
            }
            return FlowFieldModule.Field(forces, stage: stage, seed: EffectNoise.derive(stage.seed, UInt64(0xF00D + layerIndex)))
        }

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
            if let field = baseField {
                if let curve = strengthCurve {
                    let scale = curve.value(at: p.delay)
                    if abs(scale) > 1e-4 {
                        var baked = field.bake(p, step: 1.0 / 30)
                        if abs(scale - 1.0) > 1e-3, case var .track(track) = baked.motion {
                            // Blend displacement relative to ballistic origin by time-varying strength
                            let ox = Float(p.origin.x), oy = Float(p.origin.y), sc = Float(scale)
                            track.xs = track.xs.map { ox + ($0 - ox) * sc }
                            track.ys = track.ys.map { oy + ($0 - oy) * sc }
                            baked.motion = .track(track)
                        }
                        p = baked
                    }
                } else {
                    p = field.bake(p, step: 1.0 / 30)
                }
            }
        }

        var parents: [EffectScript.Particle] = []
        switch layerName {
        case "back":
            let slice = stage.script.back[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.back.count {
                transformParticle(&stage.script.back[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.back[startParticleIndex...]) }
        case "light":
            let slice = stage.script.light[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.light.count {
                transformParticle(&stage.script.light[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.light[startParticleIndex...]) }
        default:
            let slice = stage.script.front[startParticleIndex...]
            let minD = slice.map(\.delay).min() ?? 0, maxD = slice.map(\.delay).max() ?? 0
            for i in startParticleIndex..<stage.script.front.count {
                transformParticle(&stage.script.front[i], localIndex: i - startParticleIndex, minD: minD, maxD: maxD)
            }
            if !extras.subEmitters.isEmpty { parents = Array(stage.script.front[startParticleIndex...]) }
        }

        // 2. Compile-time deterministic sub-emitters baked into flat `EffectScript` arrays.
        for (subIdx, sub) in extras.subEmitters.enumerated() {
            compileSubEmitter(sub, parents: parents, layerIndex: layerIndex, subIndex: subIdx,
                              defaultLayer: layerName, into: &stage)
        }
    }

    private func compileSubEmitter(
        _ sub: SubEmitterSpec,
        parents: [EffectScript.Particle],
        layerIndex: Int,
        subIndex: Int,
        defaultLayer: String,
        into stage: inout EffectStage
    ) {
        guard let kind = EffectRecipe.kinds[sub.shape] else { return }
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
            switch targetLayer {
            case "back": stage.back(child)
            case "light": stage.light(child)
            default: stage.front(child)
            }
        }

        for (pIdx, parent) in parents.enumerated() {
            let subSeed = EffectNoise.derive(stage.seed, UInt64(0x5B00_0000 ^ (layerIndex << 16) ^ (subIndex << 12) ^ pIdx))
            var rng = SplitMix(seed: subSeed)
            switch sub.trigger {
            case .onDeath:
                let deathTime = parent.delay + parent.life
                let deathPos = parent.position(at: parent.life)
                for _ in 0..<sub.count {
                    emitChild(at: deathPos, time: deathTime, parentColor: parent.color, rng: &rng)
                }
            case .onBounce:
                guard case let .bounce(floorY, _) = parent.motion, parent.gravity > 0.001 else { continue }
                let y0 = min(parent.origin.y, floorY)
                let disc = max(0, parent.velocity.dy * parent.velocity.dy - 2 * parent.gravity * (y0 - floorY))
                let t0 = (-parent.velocity.dy + sqrt(disc)) / parent.gravity
                guard t0 > 0, t0 < parent.life else { continue }
                let impactPos = CGPoint(x: parent.origin.x + parent.velocity.dx * t0, y: floorY)
                for _ in 0..<sub.count {
                    emitChild(at: impactPos, time: parent.delay + t0, parentColor: parent.color, rng: &rng)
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
    }
}
