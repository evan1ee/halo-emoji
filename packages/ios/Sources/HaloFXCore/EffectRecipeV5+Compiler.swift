#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

extension EffectRecipeV5 {
    /// Compiles stage, timeline, characters, 60 Hz interactions, expressions, FX, v4 visual modules, audio and haptics into `stage.script`.
    @discardableResult
    package func compile(into stage: inout EffectStage) -> [String: InteractionEvent] {
        var known: [String: InteractionEvent] = [:]
        for group in observedEvents {
            var waiting = group.events
            while !waiting.isEmpty {
                var trial = stage
                var sightings: Sightings? = Sightings()
                play(into: &trial, observed: known, sightings: &sightings)
                let next = group.inTurn ? [sightings?.first(of: waiting) ?? waiting[0]] : waiting
                for id in next { known[id] = sightings?.events[id] ?? InteractionEvent(id: id, time: 0, x: 0.5, y: 0.5) }
                waiting.removeAll(where: next.contains)
            }
        }
        var none: Sightings?
        return play(into: &stage, observed: known, sightings: &none)
    }

    /// Plays the show onto `stage`. `observed` holds the events that earlier trial runs saw; `sightings`, when given, records
    /// the ones this run sees.
    @discardableResult
    private func play(
        into stage: inout EffectStage, observed: [String: InteractionEvent], sightings: inout Sightings?
    ) -> [String: InteractionEvent] {
        // 0. Stage & timeline setup.
        if let stageSpace, let space = EffectRecipe.spaces[stageSpace] {
            stage.script.acousticSpace = space
        }
        if let backdrop = stageBackdrop {
            stage.script.backdrop = backdrop.opacity
            stage.script.backdropColor = backdrop.color.color
            stage.script.backdropHoldEnd = backdrop.holdEnd
        }
        if let timeline {
            stage.script.timeline = timeline.timeline
        }
        stage.script.defaults = mix

        // 1. Build base character tracks. When events fire does not depend on the characters, so their own times may name one.
        let timed = timedEvents
        let cast = InteractionSolver.eventTimes(actions, timed: timed, observed: observed, timeline: stage.script.timeline)
        let acted = stage.script.timeline
        var baseTracks: [CharacterTrack] = []
        for ch in characters {
            let start = ch.start?.resolve(events: cast, timeline: acted) ?? 0
            let baseScale = ch.scale ?? 1.0
            let baseX = ch.at.count >= 2 ? ch.at[0] : 0.5
            let baseY = ch.at.count >= 2 ? ch.at[1] : 0.5
            let baseRot = ch.rotation ?? 0
            let baseOpacity = ch.opacity ?? 1
            let baseFlip = ch.facing == .left
            let anchorX = (ch.anchor?.count ?? 0) >= 2 ? ch.anchor![0] : 0.5
            let anchorY = (ch.anchor?.count ?? 0) >= 2 ? ch.anchor![1] : 0.5

            var frames: [CharacterKeyframe] = [
                CharacterKeyframe(
                    time: start, x: baseX, y: baseY, scaleX: baseScale, scaleY: baseScale,
                    rotation: baseRot, opacity: baseOpacity, flipX: baseFlip, emoji: ch.emoji, ease: .linear
                )
            ]

            var curX = baseX, curY = baseY, curSX = baseScale, curSY = baseScale
            var curRot = baseRot, curOpacity = baseOpacity, curFlip = baseFlip, curEmoji = ch.emoji
            let sortedKeys = (ch.keyframes ?? []).compactMap { kf in kf.t.resolve(events: cast, timeline: acted).map { (t: $0, kf: kf) } }
                .sorted(by: { $0.t < $1.t })
            let usesLook = sortedKeys.contains(where: \.kf.setsLook)
            var curLook = CharacterLook.plain
            var looks: [CharacterLookKey] = usesLook ? [CharacterLookKey(time: start, look: .plain, ease: .linear)] : []
            var wobbles: [CharacterWobble] = []
            var blends: [CharacterGlyphBlend] = []
            func color(_ v: [Double]?) -> EffectColor? {
                guard let v, v.count >= 3 else { return nil }
                return EffectColor(red: v[0], green: v[1], blue: v[2], opacity: v.count > 3 ? v[3] : 1)
            }
            func clampUnit(_ v: Double) -> Double { min(max(v, 0), 1) }

            for (t, kf) in sortedKeys {
                let previousTime = frames.last?.time ?? start
                let previousEmoji = curEmoji
                if let v = kf.skewX { curLook.skewX = min(max(v, -1.5), 1.5) }
                if let v = kf.skewY { curLook.skewY = min(max(v, -1.5), 1.5) }
                if let c = color(kf.tint) { curLook.tint = c }
                if let v = kf.tintAmount { curLook.tintAmount = clampUnit(v) }
                if let v = kf.glow { curLook.glow = clampUnit(v) }
                if let c = color(kf.glowColor) { curLook.glowColor = c }
                if let v = kf.blur { curLook.blur = clampUnit(v) }
                if let v = kf.wave { curLook.wave = clampUnit(v) }
                if let v = kf.melt { curLook.melt = clampUnit(v) }
                if usesLook { looks.append(CharacterLookKey(time: max(start, t), look: curLook, ease: kf.ease ?? .easeInOut)) }
                if let w = kf.wobble, w > 0 { wobbles.append(CharacterWobble(time: max(start, t), amount: clampUnit(w))) }
                if let e = kf.emoji, e != previousEmoji, kf.swap == "blend", t > previousTime {
                    blends.append(CharacterGlyphBlend(start: previousTime, end: t, from: previousEmoji, to: e))
                }
                if let at = kf.at, at.count >= 2 { curX = at[0]; curY = at[1] }
                if let s = kf.scale { curSX = s; curSY = s }
                if let sx = kf.scaleX { curSX = sx }
                if let sy = kf.scaleY { curSY = sy }
                if let r = kf.rotation { curRot = r }
                if let o = kf.opacity { curOpacity = o }
                if let f = kf.flipX { curFlip = f }
                if let e = kf.emoji { curEmoji = e }
                // A key that sets only the look or a jelly impulse leaves the transform's segments as they are.
                let movesTransform = kf.at != nil || kf.scale != nil || kf.scaleX != nil || kf.scaleY != nil || kf.rotation != nil
                    || kf.opacity != nil || kf.flipX != nil || kf.emoji != nil
                if !movesTransform, kf.setsLook || kf.wobble != nil { continue }
                frames.append(CharacterKeyframe(
                    time: max(start, t), x: curX, y: curY, scaleX: curSX, scaleY: curSY,
                    rotation: curRot, opacity: curOpacity, flipX: curFlip, emoji: curEmoji, ease: kf.ease ?? .easeInOut
                ))
            }

            let lastKey = frames.map(\.time).max() ?? start
            let end = min(
                EffectLimits.maximumDuration,
                ch.duration.map { start + $0 } ?? max(lastKey + 0.5, start + 2.5)
            )

            var track = CharacterTrack(
                id: ch.id, role: ch.role, zIndex: ch.zIndex ?? 0,
                anchorX: anchorX, anchorY: anchorY, start: start, end: end,
                enterStyle: ch.enter?.style ?? .pop, enterDuration: ch.enter?.duration ?? 0.25,
                exitStyle: ch.exit?.style ?? .fade, exitDuration: ch.exit?.duration ?? 0.3,
                keyframes: frames
            )
            track.looks = looks
            track.wobbles = wobbles
            track.glyphBlends = blends
            track.smoothPath = ch.path == "smooth"
            if let g = ch.ghost {
                track.ghost = CharacterGhost(count: g.count ?? 3, spacing: g.spacing ?? 0.05, opacity: g.opacity ?? 0.4, tint: color(g.tint))
            }
            track.maskIndex = maskIndex(ch.mask)
            if stageCamera?.depth != nil { track.planeDepth = ch.depth ?? 0.5 }
            if let sh = ch.shadow { track.shadow = CharacterShadow(ground: sh.ground, opacity: sh.opacity ?? 0.35) }
            baseTracks.append(track)
        }

        // 2. Run deterministic 60 Hz interaction solver to bake multi-character choreography & EventTable.
        var solved = InteractionSolver.solve(tracks: baseTracks, actions: actions, timed: timed, observed: observed, timeline: stage.script.timeline)
        var still: [CharacterTrack] = []
        if !scene.chains.isEmpty {
            // Who hangs on a chain is where it takes them, and the others act on them there.
            let timeline = stage.script.timeline
            (baseTracks, still) = hang(baseTracks, on: stage, events: solved.events) {
                InteractionSolver.solve(tracks: $0, actions: actions, timed: timed, observed: observed, timeline: timeline).tracks
            }
            if scene.chains.contains(where: { $0.carries != nil }) {
                solved = InteractionSolver.solve(tracks: baseTracks, actions: actions, timed: timed, observed: observed, timeline: timeline)
            }
        }
        var events = solved.events
        stage.script.timeline.events = events.mapValues(\.time)
        let timeline = stage.script.timeline

        // 3. Attach event-resolved expressions to each solved character track.
        var finalTracks: [CharacterTrack] = []
        for var track in solved.tracks {
            let charExpressions: [ExpressionLayer] = expressions.enumerated().compactMap { index, ex in
                guard ex.character == track.id,
                      let kind = ExpressionKind(rawValue: ex.expression),
                      let startT = ex.start.resolve(events: events, timeline: timeline) else { return nil }
                var stream = stage.stream(.expression, index)
                return ExpressionLayer(
                    id: ex.id, kind: kind, start: startT, duration: ex.duration,
                    intensity: ex.intensity ?? 1.0, blendIn: ex.blendIn ?? 0.12, blendOut: ex.blendOut ?? 0.18,
                    glyphSwap: ex.glyphSwap, overlayEmoji: ex.overlayEmoji, seed: stream.next()
                )
            }
            track.expressions = charExpressions
            finalTracks.append(track)
        }
        finalTracks.sort { $0.zIndex < $1.zIndex }
        stage.script.characters.append(contentsOf: finalTracks)
        // Where keys and FX cues fire, now that the characters have moved. One may be placed at another, so in turns.
        for _ in timed {
            let places = events.mapValues { (t: $0.time, x: $0.x, y: $0.y) }
            for event in timed {
                guard let time = events[event.id]?.time else { continue }
                let p = event.at.resolve(at: time, characters: stage.script.characters, events: places, width: 1, height: 1)
                events[event.id]?.x = p.x
                events[event.id]?.y = p.y
            }
        }
        let eventCoords = events.mapValues { (t: $0.time, x: $0.x, y: $0.y) }

        stage.script.glyphs = visualGlyphs
        registerNamedCurves(on: &stage)
        let context = SceneContext(stage: stage, events: events, timeline: timeline, coords: eventCoords)
        compileMasks(into: &stage, context)
        let world = collisionWorld(context)
        stage.keepsDepth = stageCamera?.depth != nil

        // 3b. Synthesize physical/elemental action FX (shatter, dissolve, ignite, freeze).
        compilePhysicalActionFX(into: &stage, events: events, timeline: timeline)
        compileHandoverFX(into: &stage, events: events, timeline: timeline)

        // 4. Compile event-resolved FX cues.
        for (index, item) in fx.enumerated() {
            guard let kind = FXKind(rawValue: item.fx),
                  let startT = item.start.resolve(events: events, timeline: timeline) else { continue }
            var stream = stage.stream(.fx, index)
            let cue = FXCue(
                id: item.id, kind: kind, at: item.at, target: item.target,
                start: startT, duration: item.duration, intensity: item.intensity ?? 1.0,
                scale: item.scale ?? 1.0, direction: item.direction, colors: item.colors,
                layer: item.layer, params: item.params, seed: stream.next()
            )
            let marks = Sightings.marks(stage)
            FXLibrary.compile(cue, into: &stage, characters: stage.script.characters, events: eventCoords)
            Self.tag(since: marks, mask: index < scene.fxMasks.count ? maskIndex(scene.fxMasks[index]) : nil, depth: context.depth(of: item.at), &stage)
        }

        // 4b. Compile Schema 4/5 procedural particle layers (`visual.layers`), washes (`visual.washes`),
        //     capability modules (`fields`, `shapes`, `environment`, `passes`), `interaction`, and custom text profile (`visual.text`).
        if let washes = visualWashes {
            for wash in washes.vignettes {
                guard let t = wash.t.resolve(events: events, timeline: timeline) else { continue }
                stage.vignette(at: t, color: wash.color, strength: wash.strength, life: wash.life)
            }
            for wash in washes.flashes {
                guard let t = wash.t.resolve(events: events, timeline: timeline) else { continue }
                stage.flash(at: t, color: wash.color, strength: wash.strength, life: wash.life)
            }
            for shake in washes.shakes {
                guard let t = shake.t.resolve(events: events, timeline: timeline) else { continue }
                stage.shake(at: t, amplitude: shake.amplitude, life: shake.life)
            }
        }
        let depths = visualLayerDepths ?? []
        for (index, rawLayer) in visualLayers.enumerated() {
            var layer = rawLayer
            if index < visualLayerEventStarts.count,
               let startRef = visualLayerEventStarts[index],
               let offset = startRef.resolve(events: events, timeline: timeline) {
                layer = EffectRecipe.Layer(shifting: layer, by: offset)
            }
            let marks = Sightings.marks(stage)
            let startIdx: Int
            switch layer.layer {
            case "back": startIdx = stage.script.back.count
            case "light": startIdx = stage.script.light.count
            default: startIdx = stage.script.front.count
            }
            let depth = index < depths.count ? depths[index] : nil
            stage.perform(layer: layer, depth: depth)
            Self.strikeBolts(layer, from: startIdx, into: &stage)
            // A layer's own emoji (`glyphs`): append them to the table and give each new particle a seeded pick.
            if index < visualLayerExtras.count, !visualLayerExtras[index].glyphs.isEmpty, layer.kind == "glyph" {
                Self.assignGlyphs(visualLayerExtras[index].glyphs, layerName: layer.layer, from: startIdx, into: &stage)
            }
            if index < visualLayerExtras.count {
                let extras = visualLayerExtras[index]
                if extras.changesParticles {
                    applyLayerExtras(extras, layerIndex: index, layerName: layer.layer,
                                     startParticleIndex: startIdx, into: &stage,
                                     events: events, eventCoords: eventCoords, timeline: timeline, world: world)
                }
                Self.tag(since: marks, mask: maskIndex(extras.mask), depth: extras.anchors.emitter.flatMap(context.depth), &stage)
            }
            sightings?.watch(landing: layer.bounce?.emits, captures: index < visualLayerExtras.count ? announcedCaptures(visualLayerExtras[index]) : [],
                             touches: index < visualLayerExtras.count ? announcedTouches(visualLayerExtras[index].allCollides) : [], since: marks, on: stage)
        }
        func announced(_ attractors: [FlowFieldModule.Attractor]?) -> [String] { (attractors ?? []).compactMap(\.emits) }
        // Capability modules run after plain layers, in fixed order, matching Schema 4 (`EffectStage.perform(_:)`).
        for (index, raw) in visualFields.enumerated() {
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(raw.attractors), since: marks, on: stage) }
            var block = raw
            let host = index < visualFieldHosts.count ? visualFieldHosts[index] : NestedLayerSpec()
            if let start = host.start?.resolve(events: events, timeline: timeline) { block.layer = .init(shifting: block.layer, by: start) }
            compose(block.layer, extras: host.extras, layerIndex: 0x100 + index, into: &stage) { $0.compose(FlowFieldModule.self, block) }
            Self.tag(since: marks, mask: maskIndex(host.extras.mask), depth: nil, &stage)
        }
        for (index, raw) in visualShapes.enumerated() {
            let anchors = index < visualShapeAnchors.count ? visualShapeAnchors[index] : SceneAnchorSpec()
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(raw.then?.attractors), since: marks, on: stage) }
            let drawn = [stage.script.back.count, stage.script.light.count, stage.script.front.count]
            stage.compose(ShapeGrowthModule.self, Self.place(raw, anchors, on: stage, events: eventCoords))
            if [.bloom, .unfold].contains(raw.shape), let at = anchors.at { Self.carry(bladesSince: drawn, on: at, &stage, events: eventCoords) }
            Self.tag(since: drawn, mask: index < scene.shapeMasks.count ? maskIndex(scene.shapeMasks[index]) : nil, depth: anchors.at.flatMap(context.depth), &stage)
            // A ring is drawn as a pass, so it stays on its character.
            if raw.shape == .ring, let at = anchors.at, var ring = stage.script.passes.popLast() {
                Self.attach(&ring, to: at, on: stage, events: eventCoords)
                stage.script.passes.append(ring)
            }
        }
        for (index, raw) in visualEnvironment.enumerated() {
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(raw.then?.attractors), since: marks, on: stage) }
            var block = raw
            let host = index < visualEnvironmentHosts.count ? visualEnvironmentHosts[index] : NestedLayerSpec()
            if let layer = block.layer, let start = host.start?.resolve(events: events, timeline: timeline) { block.layer = .init(shifting: layer, by: start) }
            compose(block.layer, extras: host.extras, layerIndex: 0x140 + index, into: &stage) { $0.compose(EnvironmentModule.self, block) }
            Self.tag(since: marks, mask: maskIndex(host.extras.mask), depth: nil, &stage)
        }
        for (index, spec) in visualPasses.enumerated() {
            stage.pass(spec, index: index)
            if index < visualPassAnchors.count, let at = visualPassAnchors[index].at, var pass = stage.script.passes.popLast() {
                Self.attach(&pass, to: at, on: stage, events: eventCoords)
                stage.script.passes.append(pass)
            }
            if let emits = spec.emits, let pass = stage.script.passes.last { sightings?.watch(pass, emits: emits, on: stage) }
        }
        if !scene.liquids.isEmpty {
            compileLiquids(into: &stage, context, world: world)
            let touches = announcedTouches(scene.liquids.flatMap(\.collides))
            if !touches.isEmpty { sightings?.watch(stage.script.liquids.flatMap(\.blobs), touches: touches, on: stage) }
        }
        if !scene.chains.isEmpty { compileChains(into: &stage, context, still: still) }
        // After the events and the named curves exist, so a camera curve can follow either.
        compileCamera(into: &stage, timeline: timeline)
        if !visualLights.isEmpty {
            compilePointLights(into: &stage, events: events, eventCoords: eventCoords, timeline: timeline)
        }
        if !interaction.isEmpty {
            stage.script.interactions = interaction.enumerated().compactMap { index, spec in
                EffectInteraction(spec, extras: index < interactionExtras.count ? interactionExtras[index] : LayerExtrasSpec(),
                                  glyphs: visualGlyphs)
            }
        }
        if let visualText {
            stage.script.customTextProfile = visualText.resolved(defaultEffectID: id)
        }

        // 5. Emit event-resolved audio & haptic cues.
        // Sound variation (pitch ranges, variants, jitter) draws from its own stream, so it never moves a particle.
        var sound = stage.stream(.audio)
        var impacts: [Double] = [], quieter: [Int] = []
        for cue in audioCues {
            // Draw before anything can skip the event, so the draws of the events after it never shift.
            let resolved = cue.t.resolve(events: events, timeline: timeline)
            let played = cue.realize(at: resolved ?? 0, &sound)
            guard resolved != nil else { continue }
            let xPos: Double
            if let explicit = cue.x {
                xPos = explicit * stage.width
            } else if let at = cue.at {
                xPos = context.point(at, resolved ?? 0).x
            } else if case let .event(eid, _) = cue.t, let ev = events[eid] {
                xPos = ev.x * stage.width
            } else {
                xPos = stage.width * 0.5
            }
            stage.cue(played.kind, at: played.time, intensity: played.intensity, x: xPos, pitch: played.pitch)
            if cue.envelope != nil || cue.loopUntil != nil {
                stage.script.cues[stage.script.cues.count - 1].shape = .init(
                    attack: cue.envelope?.attack ?? 0, release: cue.envelope?.release ?? 0,
                    loopUntil: cue.loopUntil.flatMap { $0.resolve(events: events, timeline: timeline) }, crossfade: cue.crossfade)
            }
            if let changes = soundChanges(cue, context) { stage.script.cues[stage.script.cues.count - 1].changes = changes }
            if cue.impact { impacts.append(played.time) } else { quieter.append(stage.script.cues.count - 1) }
        }
        if let duck = scene.duck, !impacts.isEmpty {
            for i in quieter {
                var changes = stage.script.cues[i].changes ?? .init()
                changes.duck = .init(amount: duck.amount, attack: max(0.001, duck.attack), release: duck.release, times: impacts.sorted())
                stage.script.cues[i].changes = changes
            }
        }
        // The Reduce Motion still (`quality.poster`): the recipe's own identity moment.
        if let poster, let time = poster.resolve(events: events, timeline: timeline) { stage.script.posterTime = time }
        stage.performTouch(hapticEvents, plain: (intensity: 0.8, sharpness: 0.6))

        return events
    }
}
