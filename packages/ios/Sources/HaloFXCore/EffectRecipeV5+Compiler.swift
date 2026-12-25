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
        setUp(&stage)

        // The characters: where they start, what they do to each other, and the faces they make. When events fire does not
        // depend on the characters, so a key's own time may name one.
        let timed = timedEvents
        let cast = InteractionSolver.eventTimes(actions, timed: timed, observed: observed, timeline: stage.script.timeline)
        let tracks = characters.map { baseTrack(of: $0, events: cast, timeline: stage.script.timeline) }
        let solved = choreograph(tracks, timed: timed, observed: observed, on: stage)
        stage.script.timeline.events = solved.events.mapValues(\.time)
        let timeline = stage.script.timeline
        addCharacters(solved.tracks, events: solved.events, timeline: timeline, into: &stage)
        let met = meetings(in: solved.events, characters: stage.script.characters, on: CGSize(width: stage.width, height: stage.height))
        let events = placed(timed, in: met, characters: stage.script.characters)

        // What the rest of the show refers to: emoji, curves, masks and colliders.
        stage.script.glyphs = visualGlyphs
        registerNamedCurves(on: &stage)
        let context = SceneContext(stage: stage, events: events, timeline: timeline, coords: events.mapValues { (t: $0.time, x: $0.x, y: $0.y) })
        compileMasks(into: &stage, context)
        let world = collisionWorld(context)
        stage.keepsDepth = stageCamera?.tellsDepth == true

        // The visuals. The order is part of the result: it decides what is drawn over what and which draws each block gets.
        // Capability modules run after plain layers, matching Schema 4 (`EffectStage.perform(_:)`).
        compilePhysicalActionFX(into: &stage, events: events, timeline: timeline)
        compileHandoverFX(into: &stage, events: events, timeline: timeline)
        compileFXCues(into: &stage, context)
        compileWashes(into: &stage, context)
        compileLayers(into: &stage, context, world: world, sightings: &sightings)
        compileFields(into: &stage, context, sightings: &sightings)
        compileShapes(into: &stage, context, sightings: &sightings)
        compileEnvironment(into: &stage, context, sightings: &sightings)
        compilePasses(into: &stage, context, sightings: &sightings)
        if !scene.liquids.isEmpty {
            compileLiquids(into: &stage, context, world: world)
            let touches = announcedTouches(scene.liquids.flatMap(\.collides))
            if !touches.isEmpty { sightings?.watch(stage.script.liquids.flatMap(\.blobs), touches: touches, on: stage) }
        }
        if !scene.chains.isEmpty { compileChains(into: &stage, context, still: solved.still) }
        // After the events and the named curves exist, so a camera curve can follow either.
        compileCamera(into: &stage, timeline: context.timeline)
        if !visualLights.isEmpty {
            compilePointLights(into: &stage, events: context.events, eventCoords: context.coords, timeline: context.timeline)
        }
        if !interaction.isEmpty {
            stage.script.interactions = interaction.compactMap { EffectInteraction($0.spec, extras: $0.extras, glyphs: visualGlyphs) }
        }
        if let visualText {
            stage.script.customTextProfile = visualText.resolved(defaultEffectID: id)
        }

        // Sound, touch and the still.
        compileSound(into: &stage, context)
        // The Reduce Motion still (`quality.poster`): the recipe's own identity moment.
        if let poster, let time = context.time(poster) { stage.script.posterTime = time }
        stage.performTouch(hapticEvents, plain: (intensity: 0.8, sharpness: 0.6))

        return events
    }

    // MARK: Stage and characters

    /// The room, the backdrop, the clock and the recipe's own mix.
    private func setUp(_ stage: inout EffectStage) {
        if let stageSpace, let space = EffectRecipe.spaces[stageSpace] {
            stage.script.acousticSpace = space
        }
        stage.script.loop = stageLoop
        if let backdrop = stageBackdrop {
            stage.script.backdrop = backdrop.opacity
            stage.script.backdropColor = backdrop.color.color
            stage.script.backdropHoldEnd = backdrop.holdEnd
        }
        if let timeline {
            stage.script.timeline = timeline.timeline
        }
        stage.script.defaults = mix
    }

    /// A character's track as its own keys give it, before anyone acts on it.
    private func baseTrack(of ch: CharacterSpec, events: [String: InteractionEvent], timeline: EffectTimeline) -> CharacterTrack {
        let start = ch.start?.resolve(events: events, timeline: timeline) ?? 0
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
        let sortedKeys = (ch.keyframes ?? []).compactMap { kf in kf.t.resolve(events: events, timeline: timeline).map { (t: $0, kf: kf) } }
            .sorted(by: { $0.t < $1.t })
        let usesLook = sortedKeys.contains(where: \.kf.setsLook)
        var curLook = CharacterLook.plain
        var looks: [CharacterLookKey] = usesLook ? [CharacterLookKey(time: start, look: .plain, ease: .linear)] : []
        var curFlex = CharacterFlex()
        var flexes: [CharacterFlexKey] = sortedKeys.contains(where: \.kf.setsFlex) ? [CharacterFlexKey(time: start, flex: curFlex, ease: .linear)] : []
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
            if let v = kf.bend { curFlex.bend = min(max(v, -1), 1) }
            if let v = kf.bulge { curFlex.bulge = min(max(v, -1), 1) }
            if let v = kf.squash { curFlex.squash = min(max(v, -1), 1) }
            if let v = kf.squashAngle { curFlex.squashAngle = v }
            if kf.setsFlex { flexes.append(CharacterFlexKey(time: max(start, t), flex: curFlex, ease: kf.ease ?? .easeInOut)) }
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
            // A key that sets only the look, the flex or a jelly impulse leaves the transform's segments as they are.
            let movesTransform = kf.at != nil || kf.scale != nil || kf.scaleX != nil || kf.scaleY != nil || kf.rotation != nil
                || kf.opacity != nil || kf.flipX != nil || kf.emoji != nil
            if !movesTransform, kf.setsLook || kf.setsFlex || kf.wobble != nil { continue }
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
        track.flexes = flexes
        track.wobbles = wobbles
        track.glyphBlends = blends
        track.smoothPath = ch.path == "smooth"
        if let g = ch.ghost {
            track.ghost = CharacterGhost(count: g.count ?? 3, spacing: g.spacing ?? 0.05, opacity: g.opacity ?? 0.4, tint: color(g.tint))
        }
        track.maskIndex = maskIndex(ch.mask)
        if stageCamera?.tellsDepth == true { track.planeDepth = ch.depth ?? 0.5 }
        if let sh = ch.shadow { track.shadow = CharacterShadow(ground: sh.ground, opacity: sh.opacity ?? 0.35) }
        return track
    }

    /// Runs the deterministic 60 Hz interaction solver: the tracks with everyone's actions baked in, the events those fire, and
    /// the tracks `compileChains` hangs its chains from (`still`).
    private func choreograph(
        _ base: [CharacterTrack], timed: [InteractionSolver.TimedEvent], observed: [String: InteractionEvent], on stage: EffectStage
    ) -> (tracks: [CharacterTrack], events: [String: InteractionEvent], still: [CharacterTrack]) {
        let timeline = stage.script.timeline
        var tracks = base
        var solved = InteractionSolver.solve(tracks: tracks, actions: actions, timed: timed, observed: observed, timeline: timeline)
        var still: [CharacterTrack] = []
        if !scene.chains.isEmpty {
            // Who hangs on a chain is where it takes them, and the others act on them there.
            (tracks, still) = hang(tracks, on: stage, events: solved.events) {
                InteractionSolver.solve(tracks: $0, actions: actions, timed: timed, observed: observed, timeline: timeline).tracks
            }
            if scene.chains.contains(where: { $0.carries != nil }) {
                solved = InteractionSolver.solve(tracks: tracks, actions: actions, timed: timed, observed: observed, timeline: timeline)
            }
        }
        return (solved.tracks, solved.events, still)
    }

    /// Puts the solved characters on stage with their expressions, back to front.
    private func addCharacters(
        _ tracks: [CharacterTrack], events: [String: InteractionEvent], timeline: EffectTimeline, into stage: inout EffectStage
    ) {
        var finalTracks: [CharacterTrack] = []
        for var track in tracks {
            let charExpressions: [ExpressionLayer] = expressions.enumerated().compactMap { index, ex in
                guard ex.character == track.id,
                      let kind = ExpressionKind(rawValue: ex.expression),
                      let startT = ex.start.resolve(events: events, timeline: timeline) else { return nil }
                var stream = stage.stream(.expression, index)
                return ExpressionLayer(
                    id: ex.id, kind: kind, start: startT, duration: ex.duration,
                    intensity: ex.intensity ?? 1.0, blendIn: ex.blendIn ?? 0.12, blendOut: ex.blendOut ?? 0.18,
                    glyphSwap: ex.glyphSwap, overlayEmoji: ex.overlayEmoji, seed: stream.next(), acting: ex.acting.flatMap { $0 > 0 ? $0 : nil }
                )
            }
            track.expressions = charExpressions
            finalTracks.append(track)
        }
        let size = CGSize(width: stage.width, height: stage.height)
        CharacterTrack.touch(&finalTracks, softness: softness, on: size)
        // Last, since it follows everything else that moves the character.
        for i in finalTracks.indices {
            if let loose = characters.first(where: { $0.id == finalTracks[i].id })?.jiggle { finalTracks[i].loosen(min(max(loose, 0), 1), on: size) }
        }
        finalTracks.sort { $0.zIndex < $1.zIndex }
        stage.script.characters.append(contentsOf: finalTracks)
    }

    /// The characters that touch each other, and how soft each is.
    private var softness: [String: Double] {
        var out: [String: Double] = [:]
        for ch in characters { if let soft = ch.contact { out[ch.id] = min(max(soft, 0), 1) } }
        return out
    }

    /// `solved` with an action between two characters that touch placed where their outlines meet, not half way between their middles.
    private func meetings(
        in solved: [String: InteractionEvent], characters: [CharacterTrack], on size: CGSize
    ) -> [String: InteractionEvent] {
        let soft = softness
        guard soft.count > 1 else { return solved }
        return solved.mapValues { event in
            let pair = event.actors.compactMap { id in soft[id] == nil ? nil : characters.first { $0.id == id }?.pose(at: event.time) }
            guard event.actors.count == 2, pair.count == 2, pair[0].id != pair[1].id else { return event }
            let at = CharacterPress.meeting(.init(pair[0], on: size), .init(pair[1], on: size))
            var out = event
            (out.x, out.y) = (at.x / Double(size.width), at.y / Double(size.height))
            return out
        }
    }

    /// `solved` with the places where keys and FX cues fire, now that the characters have moved. One may be placed at another,
    /// so in turns.
    private func placed(
        _ timed: [InteractionSolver.TimedEvent], in solved: [String: InteractionEvent], characters: [CharacterTrack]
    ) -> [String: InteractionEvent] {
        var events = solved
        for _ in timed {
            let places = events.mapValues { (t: $0.time, x: $0.x, y: $0.y) }
            for event in timed {
                guard let time = events[event.id]?.time else { continue }
                let p = event.at.resolve(at: time, characters: characters, events: places, width: 1, height: 1)
                events[event.id]?.x = p.x
                events[event.id]?.y = p.y
            }
        }
        return events
    }

    // MARK: Visuals

    /// `fx[]`.
    private func compileFXCues(into stage: inout EffectStage, _ context: SceneContext) {
        for (index, item) in fx.enumerated() {
            guard let kind = FXKind(rawValue: item.fx),
                  let startT = context.time(item.start) else { continue }
            var stream = stage.stream(.fx, index)
            let cue = FXCue(
                id: item.id, kind: kind, at: item.at, target: item.target,
                start: startT, duration: item.duration, intensity: item.intensity ?? 1.0,
                scale: item.scale ?? 1.0, direction: item.direction, colors: item.colors,
                layer: item.layer, params: item.params, seed: stream.next()
            )
            let marks = Sightings.marks(stage)
            FXLibrary.compile(cue, into: &stage, characters: stage.script.characters, events: context.coords)
            Self.tag(since: marks, mask: maskIndex(item.mask), depth: context.depth(of: item.at), &stage)
        }
    }

    /// `visual.washes`: vignettes, flashes and shakes.
    private func compileWashes(into stage: inout EffectStage, _ context: SceneContext) {
        guard let washes = visualWashes else { return }
        for wash in washes.vignettes {
            guard let t = context.time(wash.t) else { continue }
            stage.vignette(at: t, color: wash.color, strength: wash.strength, life: wash.life)
        }
        for wash in washes.flashes {
            guard let t = context.time(wash.t) else { continue }
            stage.flash(at: t, color: wash.color, strength: wash.strength, life: wash.life)
        }
        for shake in washes.shakes {
            guard let t = context.time(shake.t) else { continue }
            stage.shake(at: t, amplitude: shake.amplitude, life: shake.life)
        }
    }

    /// `visual.layers[]`.
    private func compileLayers(into stage: inout EffectStage, _ context: SceneContext, world: CollisionWorld, sightings: inout Sightings?) {
        for (index, item) in visualLayers.enumerated() {
            var layer = item.layer
            let extras = item.extras
            if let offset = context.time(item.start) {
                layer = EffectRecipe.Layer(shifting: layer, by: offset)
            }
            let marks = Sightings.marks(stage)
            let startIdx: Int
            switch layer.layer {
            case "back": startIdx = stage.script.back.count
            case "light": startIdx = stage.script.light.count
            default: startIdx = stage.script.front.count
            }
            stage.perform(layer: layer, depth: item.depth)
            Self.strikeBolts(layer, from: startIdx, into: &stage)
            // A layer's own emoji (`glyphs`): append them to the table and give each new particle a seeded pick.
            if !extras.glyphs.isEmpty, layer.kind == "glyph" {
                Self.assignGlyphs(extras.glyphs, layerName: layer.layer, from: startIdx, into: &stage)
            }
            if extras.changesParticles {
                applyLayerExtras(extras, layerIndex: index, layerName: layer.layer,
                                 startParticleIndex: startIdx, into: &stage,
                                 events: context.events, eventCoords: context.coords, timeline: context.timeline, world: world)
            }
            Self.tag(since: marks, mask: maskIndex(extras.mask), depth: extras.anchors.emitter.flatMap(context.depth), &stage)
            sightings?.watch(landing: layer.bounce?.emits, captures: announcedCaptures(extras), touches: announcedTouches(extras.allCollides), since: marks, on: stage)
        }
    }

    /// The events that a block's own attractors fire when they consume a particle.
    private func announced(_ attractors: [FlowFieldModule.Attractor]?) -> [String] { (attractors ?? []).compactMap(\.emits) }

    /// `visual.fields[]`.
    private func compileFields(into stage: inout EffectStage, _ context: SceneContext, sightings: inout Sightings?) {
        for (index, host) in visualFields.enumerated() {
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(host.block.attractors), since: marks, on: stage) }
            var block = host.block
            if let start = context.time(host.start) { block.layer = .init(shifting: block.layer, by: start) }
            compose(block.layer, extras: host.extras, layerIndex: 0x100 + index, into: &stage) { $0.compose(FlowFieldModule.self, block) }
            Self.tag(since: marks, mask: maskIndex(host.extras.mask), depth: nil, &stage)
        }
    }

    /// `visual.shapes[]`.
    private func compileShapes(into stage: inout EffectStage, _ context: SceneContext, sightings: inout Sightings?) {
        for item in visualShapes {
            let raw = item.block, anchors = item.anchors
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(raw.then?.attractors), since: marks, on: stage) }
            let drawn = [stage.script.back.count, stage.script.light.count, stage.script.front.count]
            stage.compose(ShapeGrowthModule.self, Self.place(raw, anchors, on: stage, events: context.coords))
            if [.bloom, .unfold].contains(raw.shape), let at = anchors.at { Self.carry(bladesSince: drawn, on: at, &stage, events: context.coords) }
            Self.tag(since: drawn, mask: maskIndex(item.mask), depth: anchors.at.flatMap(context.depth), &stage)
            // A ring is drawn as a pass, so it stays on its character.
            if raw.shape == .ring, let at = anchors.at, var ring = stage.script.passes.popLast() {
                Self.attach(&ring, to: at, on: stage, events: context.coords)
                stage.script.passes.append(ring)
            }
        }
    }

    /// `visual.environment[]`.
    private func compileEnvironment(into stage: inout EffectStage, _ context: SceneContext, sightings: inout Sightings?) {
        for (index, host) in visualEnvironment.enumerated() {
            let marks = Sightings.marks(stage)
            defer { sightings?.watch(captures: announced(host.block.then?.attractors), since: marks, on: stage) }
            var block = host.block
            if let layer = block.layer, let start = context.time(host.start) { block.layer = .init(shifting: layer, by: start) }
            compose(block.layer, extras: host.extras, layerIndex: 0x140 + index, into: &stage) { $0.compose(EnvironmentModule.self, block) }
            Self.tag(since: marks, mask: maskIndex(host.extras.mask), depth: nil, &stage)
        }
    }

    /// `visual.passes[]`.
    private func compilePasses(into stage: inout EffectStage, _ context: SceneContext, sightings: inout Sightings?) {
        for (index, item) in visualPasses.enumerated() {
            stage.pass(item.spec, index: index)
            if let at = item.anchors.at, var pass = stage.script.passes.popLast() {
                Self.attach(&pass, to: at, on: stage, events: context.coords)
                stage.script.passes.append(pass)
            }
            if let emits = item.spec.emits, let pass = stage.script.passes.last { sightings?.watch(pass, emits: emits, on: stage) }
        }
    }

    // MARK: Sound

    /// `audio`: every cue at its event's time and place, and the ducking under the impacts.
    private func compileSound(into stage: inout EffectStage, _ context: SceneContext) {
        // Sound variation (pitch ranges, variants, jitter) draws from its own stream, so it never moves a particle.
        var sound = stage.stream(.audio)
        var impacts: [Double] = [], quieter: [Int] = []
        for cue in audioCues {
            // Draw before anything can skip the event, so the draws of the events after it never shift.
            let resolved = context.time(cue.t)
            let played = cue.realize(at: resolved ?? 0, &sound)
            guard resolved != nil else { continue }
            let xPos: Double
            if let explicit = cue.x {
                xPos = explicit * stage.width
            } else if let at = cue.at {
                xPos = context.point(at, resolved ?? 0).x
            } else if case let .event(eid, _) = cue.t, let ev = context.events[eid] {
                xPos = ev.x * stage.width
            } else {
                xPos = stage.width * 0.5
            }
            stage.cue(played.kind, at: played.time, intensity: played.intensity, x: xPos, pitch: played.pitch)
            if cue.envelope != nil || cue.loopUntil != nil {
                stage.script.cues[stage.script.cues.count - 1].shape = .init(
                    attack: cue.envelope?.attack ?? 0, release: cue.envelope?.release ?? 0,
                    loopUntil: context.time(cue.loopUntil), crossfade: cue.crossfade)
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
    }
}
