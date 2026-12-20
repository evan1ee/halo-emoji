import Foundation

/// Schema 5 Halo Emoji recipe compiler (ADR-0030, Phases 2–5).
/// Compiles `characters`, `actions` (60 Hz `InteractionSolver`), `expressions`, `fx`, and event-synced
/// `audio`/`haptics` directly into `EffectScript` without passing through legacy v1–v3 lowering.
package struct EffectRecipeV5: Sendable {
    package struct Transition: Codable, Sendable, Equatable {
        package var style: CharacterTransitionStyle?
        package var duration: Double?
    }

    package struct Keyframe: Sendable, Equatable {
        package var t: RecipeTimeRef
        package var at: [Double]?
        package var scale: Double?
        package var scaleX: Double?
        package var scaleY: Double?
        package var rotation: Double?
        package var opacity: Double?
        package var flipX: Bool?
        package var emoji: String?
        package var ease: CharacterEase?
        /// Registry revision 19 (`emoji.look`, `emoji.wobble`, `emoji.glyph-blend`): shear, tint, aura, blur, warps, a
        /// jelly impulse, and how an `emoji` change arrives (`cut`, the default, or `blend`).
        package var skewX: Double?
        package var skewY: Double?
        package var tint: [Double]?
        package var tintAmount: Double?
        package var glow: Double?
        package var glowColor: [Double]?
        package var blur: Double?
        package var wave: Double?
        package var melt: Double?
        package var wobble: Double?
        package var swap: String?
        /// The event that fires at this key (`timeline.events`).
        package var emits: String?

        var setsLook: Bool {
            [skewX, skewY, tintAmount, glow, blur, wave, melt].contains { $0 != nil } || tint != nil || glowColor != nil
        }
    }

    /// `characters[].ghost`: afterimages trailing the character (`emoji.ghost`).
    package struct GhostSpec: Codable, Sendable, Equatable {
        package var count: Int?
        package var spacing: Double?
        package var opacity: Double?
        package var tint: [Double]?
    }

    /// `characters[].shadow`: a soft contact shadow (`emoji.shadow`).
    package struct ShadowSpec: Codable, Sendable, Equatable {
        package var ground: Double?
        package var opacity: Double?
    }

    package struct CharacterSpec: Sendable, Equatable {
        package var id: String
        package var role: String?
        package var emoji: String
        package var at: [Double]
        package var scale: Double?
        package var rotation: Double?
        package var opacity: Double?
        package var zIndex: Int?
        package var facing: CharacterFacing?
        package var anchor: [Double]?
        package var start: RecipeTimeRef?
        package var duration: Double?
        package var enter: Transition?
        package var exit: Transition?
        package var keyframes: [Keyframe]?
        /// `linear` (default) or `smooth`: a Catmull-Rom curve through the keyed positions (`emoji.smooth-path`).
        package var path: String?
        package var ghost: GhostSpec?
        package var shadow: ShadowSpec?
        /// The `visual.masks` shape it is cut to, and how far away it is (0 far, 0.5 the stage plane, 1 near).
        package var mask: String?
        package var depth: Double?
    }

    package struct ExpressionSpec: Sendable, Equatable {
        package var id: String?
        package var character: String
        package var expression: String
        package var start: RecipeTimeRef
        package var duration: Double
        package var intensity: Double?
        package var blendIn: Double?
        package var blendOut: Double?
        package var glyphSwap: String?
        package var overlayEmoji: String?

        package init(
            id: String? = nil,
            character: String,
            expression: String,
            start: Double,
            duration: Double,
            intensity: Double? = nil,
            blendIn: Double? = nil,
            blendOut: Double? = nil,
            glyphSwap: String? = nil,
            overlayEmoji: String? = nil
        ) {
            self.init(id: id, character: character, expression: expression, start: .seconds(start), duration: duration,
                      intensity: intensity, blendIn: blendIn, blendOut: blendOut, glyphSwap: glyphSwap, overlayEmoji: overlayEmoji)
        }

        package init(
            id: String? = nil,
            character: String,
            expression: String,
            start: RecipeTimeRef,
            duration: Double,
            intensity: Double? = nil,
            blendIn: Double? = nil,
            blendOut: Double? = nil,
            glyphSwap: String? = nil,
            overlayEmoji: String? = nil
        ) {
            self.id = id
            self.character = character
            self.expression = expression
            self.start = start
            self.duration = duration
            self.intensity = intensity
            self.blendIn = blendIn
            self.blendOut = blendOut
            self.glyphSwap = glyphSwap
            self.overlayEmoji = overlayEmoji
        }
    }

    package struct FXSpec: Sendable, Equatable {
        package var id: String?
        package var fx: String
        package var at: FXAnchor
        package var target: FXAnchor?
        package var start: RecipeTimeRef
        package var duration: Double
        package var intensity: Double?
        package var scale: Double?
        package var direction: Double?
        package var colors: [EffectColor]
        package var layer: FXLayerOverride?
        package var params: [String: FXParamValue]
        /// The event that fires `emitsAt` (0...1) of the way through the cue (`timeline.events`).
        package var emits: String?
        package var emitsAt: Double?

        package init(
            id: String? = nil,
            fx: String,
            at: FXAnchor,
            target: FXAnchor? = nil,
            start: Double,
            duration: Double,
            intensity: Double? = nil,
            scale: Double? = nil,
            direction: Double? = nil,
            colors: [EffectColor] = [],
            layer: FXLayerOverride? = nil,
            params: [String: FXParamValue] = [:]
        ) {
            self.init(id: id, fx: fx, at: at, target: target, start: .seconds(start), duration: duration,
                      intensity: intensity, scale: scale, direction: direction, colors: colors, layer: layer, params: params)
        }

        package init(
            id: String? = nil,
            fx: String,
            at: FXAnchor,
            target: FXAnchor? = nil,
            start: RecipeTimeRef,
            duration: Double,
            intensity: Double? = nil,
            scale: Double? = nil,
            direction: Double? = nil,
            colors: [EffectColor] = [],
            layer: FXLayerOverride? = nil,
            params: [String: FXParamValue] = [:]
        ) {
            self.id = id
            self.fx = fx
            self.at = at
            self.target = target
            self.start = start
            self.duration = duration
            self.intensity = intensity
            self.scale = scale
            self.direction = direction
            self.colors = colors
            self.layer = layer
            self.params = params
        }
    }

    package struct AudioCueSpec: Sendable, Equatable {
        /// One Schema 5 `variants` entry: a voice and its relative weight (default 1).
        package struct Variant: Sendable, Equatable {
            package var kind: EffectScript.Cue.Kind
            package var weight: Double
            package init(kind: EffectScript.Cue.Kind, weight: Double = 1) { (self.kind, self.weight) = (kind, weight) }
        }

        package var t: RecipeTimeRef
        package var kind: EffectScript.Cue.Kind
        package var intensity: Double
        package var x: Double?
        /// The pitch multiplier; with `pitchHigh`, the low end of a `[low, high]` range drawn per seed.
        package var pitch: Double
        package var pitchHigh: Double?
        /// Schema 5 `variants`: when present, one is picked per seed by weight instead of `kind`.
        package var variants: [Variant]
        /// Schema 5 `gainJitter` (± fraction of the gain) and `timingJitter` (± seconds), drawn per seed.
        package var gainJitter: Double
        package var timingJitter: Double
        /// Track events draw their variation from the stage's audio stream, a fixed four draws each, whatever they use;
        /// flat `audio.cues` have no variation fields and draw nothing.
        package var varies: Bool
        /// Schema 5 `envelope` (attack/release, seconds) and `loop` (`until`, `crossfade`): the cue's `Shape`.
        package var envelope: (attack: Double, release: Double)?
        package var loopUntil: RecipeTimeRef?
        package var crossfade: Double
        /// Schema 5 `curves` and `at`: how it changes while it sounds, and where it is. `impact`: on a track others make room for.
        package var changes: SoundChangeSpec?
        package var at: FXAnchor?
        package var impact = false

        package init(t: RecipeTimeRef, kind: EffectScript.Cue.Kind, intensity: Double = 0.8, x: Double? = nil, pitch: Double = 1.0,
                     pitchHigh: Double? = nil, variants: [Variant] = [], gainJitter: Double = 0, timingJitter: Double = 0,
                     varies: Bool = false, envelope: (attack: Double, release: Double)? = nil, loopUntil: RecipeTimeRef? = nil,
                     crossfade: Double = 0.02) {
            self.t = t
            self.kind = kind
            self.intensity = intensity
            self.x = x
            self.pitch = pitch
            self.pitchHigh = pitchHigh
            self.variants = variants
            self.gainJitter = gainJitter
            self.timingJitter = timingJitter
            self.varies = varies
            self.envelope = envelope
            self.loopUntil = loopUntil
            self.crossfade = crossfade
        }

        package static func == (a: Self, b: Self) -> Bool {
            a.t == b.t && a.kind == b.kind && a.intensity == b.intensity && a.x == b.x && a.pitch == b.pitch
                && a.pitchHigh == b.pitchHigh && a.variants == b.variants && a.gainJitter == b.gainJitter
                && a.timingJitter == b.timingJitter && a.varies == b.varies
                && a.envelope?.attack == b.envelope?.attack && a.envelope?.release == b.envelope?.release
                && a.loopUntil == b.loopUntil && a.crossfade == b.crossfade && a.at == b.at && a.impact == b.impact
                && String(describing: a.changes) == String(describing: b.changes)
        }

        /// What one seed plays: the voice, start, gain and pitch after the event's variation, drawn from `rng` (the stage's
        /// audio stream) in a fixed order of four draws (variant, pitch, gain, timing), so editing one event never shifts the
        /// next. Jitter is held to the Schema 3/4 bounds (`EffectRecipe.maxTimingJitter`, `maxGainJitter`) even when a recipe
        /// asks for more, so a cue never strays more than 30 ms from its beat.
        package func realize(at time: Double, _ rng: inout SplitMix) -> (kind: EffectScript.Cue.Kind, time: Double, intensity: Double, pitch: Double) {
            guard varies else { return (kind, time, intensity, pitch) }
            let pick = EffectStreams.unit(&rng), pitchDraw = EffectStreams.unit(&rng)
            let gainDraw = EffectStreams.unit(&rng) * 2 - 1, timeDraw = EffectStreams.unit(&rng) * 2 - 1
            var voice = kind
            if let last = variants.last {
                let total = variants.reduce(0) { $0 + max($1.weight, 0) }
                var target = pick * total
                voice = last.kind
                for variant in variants {
                    target -= max(variant.weight, 0)
                    if target < 0 { voice = variant.kind; break }
                }
            }
            let gain = intensity * (1 + gainDraw * min(max(gainJitter, 0), EffectRecipe.maxGainJitter))
            let start = max(0, time + timeDraw * min(max(timingJitter, 0), EffectRecipe.maxTimingJitter))
            let tone = pitchHigh.map { pitch + ($0 - pitch) * pitchDraw } ?? pitch
            return (voice, start, gain, tone)
        }
    }

    package struct TextSpec: Sendable, Equatable {
        package var profile: String?
        package var shape: EffectTextFormation.Shape?
        package var spawn: EffectTextFormation.Spawn?
        package var hold: EffectTextFormation.Hold?
        package var disperse: EffectTextFormation.Disperse?
        package var colors: [EffectColor]?
        package var additive: Bool?
        package var minBackdrop: Double?
        package var backdropColor: EffectColor?
        package var position: String?
        package var anchorY: Double?
        package var delay: Double?

        package init(
            profile: String? = nil,
            shape: EffectTextFormation.Shape? = nil,
            spawn: EffectTextFormation.Spawn? = nil,
            hold: EffectTextFormation.Hold? = nil,
            disperse: EffectTextFormation.Disperse? = nil,
            colors: [EffectColor]? = nil,
            additive: Bool? = nil,
            minBackdrop: Double? = nil,
            backdropColor: EffectColor? = nil,
            position: String? = nil,
            anchorY: Double? = nil,
            delay: Double? = nil
        ) {
            self.profile = profile
            self.shape = shape
            self.spawn = spawn
            self.hold = hold
            self.disperse = disperse
            self.colors = colors
            self.additive = additive
            self.minBackdrop = minBackdrop
            self.backdropColor = backdropColor
            self.position = position
            self.anchorY = anchorY
            self.delay = delay
        }

        package func resolved(defaultEffectID: String) -> EffectTextFormation.Profile {
            let base = EffectTextFormation.profile(for: profile ?? defaultEffectID, in: .empty)
            let resolvedColors = (colors?.isEmpty == false) ? colors! : base.colors
            let presetAnchor: Double? = switch position {
            case "top": 0.26
            case "center": 0.43
            case "bottom": 0.70
            default: nil
            }
            return EffectTextFormation.Profile(
                shape: shape ?? base.shape,
                spawn: spawn ?? base.spawn,
                hold: hold ?? base.hold,
                disperse: disperse ?? base.disperse,
                additive: additive ?? base.additive,
                colors: resolvedColors,
                minBackdrop: minBackdrop ?? base.minBackdrop,
                backdropColor: backdropColor ?? base.backdropColor,
                anchorY: anchorY ?? presetAnchor ?? base.anchorY,
                startDelay: max(0, min(2.5, delay ?? base.startDelay))
            )
        }
    }

    package struct WashSpec: Sendable, Equatable {
        package var t: RecipeTimeRef
        package var color: EffectColor
        package var strength: Double
        package var life: Double

        package init(t: RecipeTimeRef, color: EffectColor, strength: Double, life: Double) {
            self.t = t
            self.color = color
            self.strength = strength
            self.life = life
        }

        package init(t: Double, color: EffectColor, strength: Double, life: Double) {
            self.init(t: .seconds(t), color: color, strength: strength, life: life)
        }
    }

    package struct ShakeSpec: Sendable, Equatable {
        package var t: RecipeTimeRef
        package var amplitude: Double
        package var life: Double

        package init(t: RecipeTimeRef, amplitude: Double, life: Double) {
            self.t = t
            self.amplitude = amplitude
            self.life = life
        }

        package init(t: Double, amplitude: Double, life: Double) {
            self.init(t: .seconds(t), amplitude: amplitude, life: life)
        }
    }

    package struct WashesSpec: Sendable, Equatable {
        package var vignettes: [WashSpec] = []
        package var flashes: [WashSpec] = []
        package var shakes: [ShakeSpec] = []
    }

    package var id: String
    package var stageSpace: String?
    package var stageBackdrop: EffectRecipe.Backdrop?
    package var stageCamera: CameraSpec?
    package var timeline: EffectTimelineSpec?
    package var characters: [CharacterSpec]
    package var expressions: [ExpressionSpec]
    package var actions: [ActionSpec]
    package var fx: [FXSpec]
    package var visualLayers: [EffectRecipe.Layer]
    package var visualLayerDepths: [EffectRecipe.Span?]?
    package var visualLayerEventStarts: [RecipeTimeRef?]
    package var visualLayerExtras: [LayerExtrasSpec]
    package var visualFields: [FlowFieldModule.Block]
    /// What `visual.fields[].layer` and `visual.environment[].layer` ask for beyond the plain layer, by block.
    package var visualFieldHosts: [NestedLayerSpec] = []
    package var visualEnvironmentHosts: [NestedLayerSpec] = []
    package var visualForceFields: [SceneForceFieldSpec]
    package var visualShapes: [ShapeGrowthModule.Block]
    package var visualEnvironment: [EnvironmentModule.Block]
    package var visualPasses: [EffectPassSpec]
    /// Characters and events that shapes and passes are attached to, by block.
    package var visualShapeAnchors: [SceneAnchorSpec] = []
    package var visualPassAnchors: [SceneAnchorSpec] = []
    package var visualLights: [PointLightSpec]
    /// Colliders, masks, liquids and who uses them (registry 24).
    package var scene = SceneSpec()
    package var visualWashes: WashesSpec?
    package var visualText: TextSpec?
    /// `visual.glyphs`: the glyph table that `glyph` particles index with `modifiers.trail`; a layer's own `glyphs` are
    /// appended to it.
    package var visualGlyphs: [String] = []
    package var audioCues: [AudioCueSpec]
    /// `haptics.beats` and every `haptics.tracks[]` event, in the shared touch vocabulary (`EffectStage.performTouch`).
    package var hapticEvents: [EffectRecipe.HapticEvent]
    package var variation: EffectRecipe.VariationSpec?
    package var interaction: [EffectRecipe.InteractionSpec]
    /// `interaction[].layer`'s `curves`, `stretch` and `glyphs`, by rule.
    package var interactionExtras: [LayerExtrasSpec] = []
    /// `audio.gain` and `haptics.gain`: the recipe's own mix.
    package var mix = ExperienceDefaults()
    /// `quality.poster`: the Reduce Motion still's time.
    package var poster: RecipeTimeRef?
    /// What parsing could not turn into part of the show (S21 and unreadable blocks); reported by `problems`.
    package var parseProblems: [String] = []
    /// The events only running the show can time, in the order they can be found (`EventGraph`).
    package var observedEvents: [Observation] = []

    package init(
        id: String,
        stageSpace: String? = nil,
        stageBackdrop: EffectRecipe.Backdrop? = nil,
        stageCamera: CameraSpec? = nil,
        timeline: EffectTimelineSpec? = nil,
        characters: [CharacterSpec],
        expressions: [ExpressionSpec] = [],
        actions: [ActionSpec] = [],
        fx: [FXSpec] = [],
        visualLayers: [EffectRecipe.Layer] = [],
        visualLayerDepths: [EffectRecipe.Span?]? = nil,
        visualLayerEventStarts: [RecipeTimeRef?] = [],
        visualLayerExtras: [LayerExtrasSpec] = [],
        visualFields: [FlowFieldModule.Block] = [],
        visualForceFields: [SceneForceFieldSpec] = [],
        visualShapes: [ShapeGrowthModule.Block] = [],
        visualEnvironment: [EnvironmentModule.Block] = [],
        visualPasses: [EffectPassSpec] = [],
        visualLights: [PointLightSpec] = [],
        visualWashes: WashesSpec? = nil,
        visualText: TextSpec? = nil,
        audioCues: [AudioCueSpec] = [],
        hapticEvents: [EffectRecipe.HapticEvent] = [],
        variation: EffectRecipe.VariationSpec? = nil,
        interaction: [EffectRecipe.InteractionSpec] = [],
        poster: RecipeTimeRef? = nil
    ) {
        self.id = id
        self.stageSpace = stageSpace
        self.stageBackdrop = stageBackdrop
        self.stageCamera = stageCamera
        self.timeline = timeline
        self.characters = characters
        self.expressions = expressions
        self.actions = actions
        self.fx = fx
        self.visualLayers = visualLayers
        self.visualLayerDepths = visualLayerDepths
        self.visualLayerEventStarts = visualLayerEventStarts
        self.visualLayerExtras = visualLayerExtras
        self.visualFields = visualFields
        self.visualForceFields = visualForceFields
        self.visualShapes = visualShapes
        self.visualEnvironment = visualEnvironment
        self.visualPasses = visualPasses
        self.visualLights = visualLights
        self.visualWashes = visualWashes
        self.visualText = visualText
        self.audioCues = audioCues
        self.hapticEvents = hapticEvents
        self.variation = variation
        self.interaction = interaction
        self.poster = poster
    }

    /// Validates S18 (emoji identity), S19 (library capability & character refs), and S20 (known events).
    package var problems: [String] {
        var out = parseProblems
        var seen = Set<String>()
        for (i, ch) in characters.enumerated() {
            if !seen.insert(ch.id).inserted {
                out.append("/characters/\(i)/id: duplicate character id `\(ch.id)` (S18)")
            }
            if !EmojiLibrary.isSingleNativeEmoji(ch.emoji) {
                out.append("/characters/\(i)/emoji: `\(ch.emoji)` is not a single native emoji grapheme cluster (S18)")
            }
            if ch.at.count != 2 {
                out.append("/characters/\(i)/at: must have [x, y]")
            }
            for (ki, kf) in (ch.keyframes ?? []).enumerated() {
                if let swap = kf.emoji, !EmojiLibrary.isSingleNativeEmoji(swap) {
                    out.append("/characters/\(i)/keyframes/\(ki)/emoji: `\(swap)` is not a single native emoji (S18)")
                }
            }
        }
        var knownEvents = Set(timedEvents.map(\.id)).union(observedEvents.flatMap(\.events))
        for act in actions {
            if let aid = act.id {
                knownEvents.insert("\(aid).start")
                knownEvents.insert("\(aid).peak")
                knownEvents.insert("\(aid).end")
            }
            if let emit = act.emits { knownEvents.insert(emit) }
        }
        let line = timeline?.timeline ?? EffectTimeline()
        if let timeline {
            let actIDs = Set((timeline.acts ?? []).map(\.id))
            for beat in timeline.beats ?? [] where actIDs.contains(beat.id) {
                out.append("/timeline/beats/\(beat.id): beat and act share the label `\(beat.id)` (S4)")
            }
            if !line.remap.isEmpty, (!audioCues.isEmpty || !hapticEvents.isEmpty) {
                out.append("/timeline/remap: audio and haptics cannot be combined with a time remap (S10)")
            }
        }
        if let space = stageSpace, EffectRecipe.spaces[space] == nil {
            out.append("/stage/space: unknown acoustic space `\(space)`")
        }
        /// Curves another block can `ref`: a pass registers its `radius`, a ring its `size`.
        let named = Set(visualPasses.compactMap(\.name) + visualShapes.filter { $0.shape == .ring }.compactMap(\.name))
        func checkTimeRef(_ ref: RecipeTimeRef, at path: String) {
            switch ref {
            case .seconds: break
            case let .event(eid, _):
                if !knownEvents.contains(eid) { out.append("\(path): unknown event `\(eid)` (S20)") }
            case let .beat(bid, _):
                if line.beats[bid] == nil && line.act(bid) == nil { out.append("\(path): unknown beat `\(bid)` (S3)") }
            case let .act(aid, _):
                if line.act(aid) == nil { out.append("\(path): unknown act `\(aid)` (S3)") }
            }
        }
        func checkParam(_ param: EffectParam?, at path: String) {
            switch param {
            case nil, .number: break
            case let .ref(name, _): if !named.contains(name) { out.append("\(path): refs unknown curve `\(name)` (S3)") }
            case let .curve(rows): for (i, row) in rows.enumerated() { checkTimeRef(RecipeTimeRef(row.0), at: "\(path)/curve/\(i)") }
            }
        }
        for (i, ch) in characters.enumerated() {
            if let start = ch.start { checkTimeRef(start, at: "/characters/\(i)/start") }
            for (ki, kf) in (ch.keyframes ?? []).enumerated() { checkTimeRef(kf.t, at: "/characters/\(i)/keyframes/\(ki)/t") }
        }
        if let stageCamera {
            for (key, param) in stageCamera.params { checkParam(param, at: "/stage/camera/\(key)") }
        }
        for (i, act) in actions.enumerated() {
            if InteractionActionKind(rawValue: act.kind) == nil {
                out.append("/actions/\(i)/kind: unknown interaction action `\(act.kind)` (S19)")
            }
            if let missing = InteractionSolver.missingCast(act) {
                out.append("/actions/\(i): `\(act.kind)` needs \(missing), or it moves nobody (S19)")
            }
            for cid in [act.actor, act.target, act.from].compactMap({ $0 }) + act.actors where !seen.contains(cid) {
                out.append("/actions/\(i): unknown character `\(cid)` (S19)")
            }
            checkTimeRef(act.start, at: "/actions/\(i)/start")
        }
        for (i, ex) in expressions.enumerated() {
            if !seen.contains(ex.character) {
                out.append("/expressions/\(i)/character: unknown character `\(ex.character)` (S19)")
            }
            if ExpressionKind(rawValue: ex.expression) == nil {
                out.append("/expressions/\(i)/expression: unknown expression `\(ex.expression)` (S19)")
            }
            checkTimeRef(ex.start, at: "/expressions/\(i)/start")
            if let swap = ex.glyphSwap, !EmojiLibrary.isSingleNativeEmoji(swap) {
                out.append("/expressions/\(i)/glyphSwap: `\(swap)` is not a single native emoji (S18)")
            }
            if let ov = ex.overlayEmoji, !EmojiLibrary.isSingleNativeEmoji(ov) {
                out.append("/expressions/\(i)/overlayEmoji: `\(ov)` is not a single native emoji (S18)")
            }
        }
        for (i, item) in fx.enumerated() {
            if FXKind(rawValue: item.fx) == nil {
                out.append("/fx/\(i)/fx: unknown FX preset `\(item.fx)` (S19)")
            }
            if case let .character(cid, _, _) = item.at, !seen.contains(cid) {
                out.append("/fx/\(i)/at: unknown character `\(cid)` (S19)")
            }
            if case let .event(eid, _, _) = item.at, !knownEvents.contains(eid) {
                out.append("/fx/\(i)/at: unknown event `\(eid)` (S20)")
            }
            if case let .character(cid, _, _) = item.target, !seen.contains(cid) {
                out.append("/fx/\(i)/target: unknown character `\(cid)` (S19)")
            }
            if case let .event(eid, _, _) = item.target, !knownEvents.contains(eid) {
                out.append("/fx/\(i)/target: unknown event `\(eid)` (S20)")
            }
            checkTimeRef(item.start, at: "/fx/\(i)/start")
        }
        if let washes = visualWashes {
            for (i, w) in washes.vignettes.enumerated() { checkTimeRef(w.t, at: "/visual/washes/vignettes/\(i)/t") }
            for (i, w) in washes.flashes.enumerated() { checkTimeRef(w.t, at: "/visual/washes/flashes/\(i)/t") }
            for (i, s) in washes.shakes.enumerated() { checkTimeRef(s.t, at: "/visual/washes/shakes/\(i)/t") }
        }
        for (i, ref) in visualLayerEventStarts.enumerated() {
            if let ref { checkTimeRef(ref, at: "/visual/layers/\(i)/timing/start") }
        }
        func checkAnchor(_ anchor: FXAnchor, at path: String) {
            switch anchor {
            case .point: break
            case let .character(cid, _, _): if !seen.contains(cid) { out.append("\(path): unknown character `\(cid)` (S19)") }
            case let .event(eid, _, _): if !knownEvents.contains(eid) { out.append("\(path): unknown event `\(eid)` (S20)") }
            }
        }
        for (i, light) in visualLights.enumerated() {
            checkAnchor(light.at, at: "/visual/lights/\(i)/at")
            checkTimeRef(light.start, at: "/visual/lights/\(i)/start")
            if let end = light.end { checkTimeRef(end, at: "/visual/lights/\(i)/end") }
            checkParam(light.intensity, at: "/visual/lights/\(i)/intensity")
            checkParam(light.radius, at: "/visual/lights/\(i)/radius")
        }
        var forceFields = Set<String>()
        for (i, field) in visualForceFields.enumerated() {
            if !forceFields.insert(field.id).inserted { out.append("/visual/forceFields/\(i)/id: duplicate force field `\(field.id)` (S3)") }
            if let anchor = field.anchor { checkAnchor(anchor, at: "/visual/forceFields/\(i)/anchor") }
            checkParam(field.strength, at: "/visual/forceFields/\(i)/strength")
        }
        for (i, pass) in visualPasses.enumerated() {
            checkParam(pass.radius, at: "/visual/passes/\(i)/radius")
            checkParam(pass.strength, at: "/visual/passes/\(i)/strength")
            if pass.emits != nil, !Self.reaches(pass) { out.append("/visual/passes/\(i)/emits: only a pass with a `radius` can reach a character (S5)") }
            guard i < visualPassAnchors.count, let at = visualPassAnchors[i].at else { continue }
            checkAnchor(at, at: "/visual/passes/\(i)/at")
            if let problem = Self.anchorProblem(of: pass) { out.append("/visual/passes/\(i)/at: \(problem) (S5)") }
        }
        for (i, shape) in visualShapes.enumerated() {
            checkParam(shape.size, at: "/visual/shapes/\(i)/size")
            checkParam(shape.strength, at: "/visual/shapes/\(i)/strength")
            checkParam(shape.open, at: "/visual/shapes/\(i)/open")
            out += shape.bladeProblems.map { "/visual/shapes/\(i)/\($0) (S5)" }
            guard i < visualShapeAnchors.count else { continue }
            let reads = Self.anchorKeys(of: shape.shape)
            for (key, anchor) in visualShapeAnchors[i].all {
                checkAnchor(anchor, at: "/visual/shapes/\(i)/\(key)")
                if !reads.contains(key) { out.append("/visual/shapes/\(i)/\(key): `\(shape.shape.rawValue)` does not use `\(key)` (S5)") }
            }
        }
        for (key, blocks) in [("fields", visualFields.map(\.attractors)), ("forceFields", visualForceFields.map(\.forces.attractors)),
                              ("shapes", visualShapes.map { $0.then?.attractors }), ("environment", visualEnvironment.map { $0.then?.attractors })] {
            for (i, attractors) in blocks.enumerated() {
                for (ai, attractor) in (attractors ?? []).enumerated() where attractor.emits != nil && (attractor.capture ?? 0) <= 0 {
                    out.append("/visual/\(key)/\(i)\(["shapes", "environment"].contains(key) ? "/then" : "")/attractors/\(ai)/emits: `emits` needs `capture` (S5)")
                }
            }
        }
        /// Whether the field that carries these particles can consume them.
        func captures(_ extras: LayerExtrasSpec, at path: String) -> Bool {
            let parts = path.split(separator: "/"), index = parts.count > 2 ? Int(parts[2]) ?? 0 : 0
            let forces: [FlowFieldModule.Attractor]? = switch parts.dropFirst().first {
            case "fields": index < visualFields.count ? visualFields[index].attractors : nil
            case "environment": index < visualEnvironment.count ? visualEnvironment[index].then?.attractors : nil
            default: extras.forceField.flatMap { id in visualForceFields.first { $0.id == id }?.forces.attractors }
            }
            return (forces ?? []).contains { ($0.capture ?? 0) > 0 }
        }
        func checkLanding(_ layer: EffectRecipe.Layer?, _ free: Bool, at path: String) {
            if layer?.bounce?.emits != nil, !free { out.append("\(path)/motion/emits: a landing is only noticed on a stage layer that no force field carries (S5)") }
        }
        for (i, rule) in interaction.enumerated() { checkLanding(rule.layer, false, at: "/interaction/\(i)/layer") }
        func checkExtras(_ extras: LayerExtrasSpec, of layer: EffectRecipe.Layer, at path: String) {
            checkLanding(layer, path.hasPrefix("/visual/layers/") && extras.forceField == nil, at: path)
            if let id = extras.forceField, !forceFields.contains(id) { out.append("\(path)/forceField: unknown force field `\(id)` (S3)") }
            if path.hasPrefix("/visual/layers/") == false, !extras.anchors.isEmpty {
                out.append("\(path)/emitter: only `visual.layers` can be attached to a character or an event (S5)")
                return
            }
            if let at = extras.anchors.emitter { checkAnchor(at, at: "\(path)/emitter/at") }
            if let to = extras.anchors.target { checkAnchor(to, at: "\(path)/motion/to") }
            for (field, message) in extras.anchors.problems(of: layer, forceField: extras.forceField) { out.append("\(path)/\(field): \(message) (S5)") }
            checkSubEmitters(extras.subEmitters, of: layer, extras: extras, at: path)
            if extras.subEmitters.contains(where: { $0.depth > 1 }) {
                if (extras.subEmitters.map(\.depth).max() ?? 0) > Self.maximumGenerations {
                    out.append("\(path)/subEmitters: at most \(Self.maximumGenerations) generations follow a layer (S22)")
                }
                let size = Self.familySize(count: layer.count, delay: layer.delay, life: layer.life, subEmitters: extras.subEmitters)
                let most = EffectBudget.standard.peakParticles
                if size.live > most { out.append("\(path)/subEmitters: about \(size.live) particles of this layer and its generations live at once, above the limit of \(most) (S22)") }
                if size.total > Self.maximumFamily { out.append("\(path)/subEmitters: this layer and its generations are \(size.total) particles, above the limit of \(Self.maximumFamily) (S22)") }
            }
        }
        func checkSubEmitters(_ subs: [SubEmitterSpec], of layer: EffectRecipe.Layer, extras: LayerExtrasSpec, at path: String, parent: SubEmitterSpec? = nil) {
            for (si, sub) in subs.enumerated() {
                let sp = "\(path)/subEmitters/\(si)"
                if EffectRecipe.kinds[sub.shape] == nil { out.append("\(sp)/shape: unknown shape `\(sub.shape)` (S1)") }
                else if EffectRecipe.drawable[sub.layer ?? parent?.layer ?? layer.layer]?.contains(sub.shape) != true {
                    out.append("\(sp)/layer: `\(sub.shape)` is not drawn on this layer (S2)")
                }
                if let material = sub.material, EffectRecipe.materials[material] == nil {
                    out.append("\(sp)/material: unknown material `\(material)` (S1)")
                }
                if sub.trigger == .onBounce, parent != nil || (layer.bounce == nil && extras.collides.isEmpty) || (extras.forceField != nil && extras.collides.isEmpty), (parent?.collides ?? []).isEmpty {
                    out.append("\(sp)/trigger: `onBounce` needs a layer that bounces and is not carried by a force field, or one with `collides` (S5)")
                }
                let carried = parent.map { parent in (visualForceFields.first { $0.id == parent.forceField }?.forces.attractors ?? []).contains { ($0.capture ?? 0) > 0 } }
                if sub.trigger == .onCapture, !(carried ?? captures(extras, at: path)) {
                    out.append("\(sp)/trigger: `onCapture` needs a field with an attractor that has `capture` (S5)")
                }
                if sub.trigger == .pathHead, parent != nil || layer.kind != "stroke" {
                    out.append("\(sp)/trigger: `pathHead` needs a `stroke` layer (S5)")
                }
                if let id = sub.forceField, !forceFields.contains(id) { out.append("\(sp)/forceField: unknown force field `\(id)` (S3)") }
                if !sub.glyphs.isEmpty, sub.shape != "glyph" { out.append("\(sp)/glyphs: `glyphs` is only for `glyph` children (S5)") }
                if let curves = sub.curves, !curves.emissionRate.isEmpty { out.append("\(sp)/curves/emissionRate: the trigger decides when children are born (S5)") }
                // The layer a child defaults to is its own parent's.
                var inherited = sub
                inherited.layer = sub.layer ?? parent?.layer ?? layer.layer
                checkSubEmitters(sub.subEmitters, of: layer, extras: extras, at: sp, parent: inherited)
            }
        }
        for (i, extras) in visualLayerExtras.enumerated() { checkExtras(extras, of: visualLayers[i], at: "/visual/layers/\(i)") }
        for (i, host) in visualFieldHosts.enumerated() where i < visualFields.count {
            if let start = host.start { checkTimeRef(start, at: "/visual/fields/\(i)/layer/timing/start") }
            checkExtras(host.extras, of: visualFields[i].layer, at: "/visual/fields/\(i)/layer")
        }
        for (i, host) in visualEnvironmentHosts.enumerated() where i < visualEnvironment.count {
            if let start = host.start { checkTimeRef(start, at: "/visual/environment/\(i)/layer/timing/start") }
            if let layer = visualEnvironment[i].layer { checkExtras(host.extras, of: layer, at: "/visual/environment/\(i)/layer") }
        }
        for (i, extras) in interactionExtras.enumerated() {
            let path = "/interaction/\(i)/layer"
            if !extras.anchors.isEmpty { out.append("\(path)/emitter: only `visual.layers` can be attached to a character or an event (S5)") }
            if extras.forceField != nil { out.append("\(path)/forceField: interaction layers are not carried by force fields (S5)") }
            if !extras.subEmitters.isEmpty { out.append("\(path)/subEmitters: sub-emitters are for stage layers, not interaction layers (S5)") }
        }
        for (i, cue) in audioCues.enumerated() {
            checkTimeRef(cue.t, at: "/audio/\(i)/t")
            if let until = cue.loopUntil { checkTimeRef(until, at: "/audio/\(i)/loop/until") }
        }
        for (i, beat) in hapticEvents.enumerated() { checkTimeRef(RecipeTimeRef(beat.t), at: "/haptics/\(i)/t") }
        if let poster { checkTimeRef(poster, at: "/quality/poster") }
        checkScene(.init(anchor: { checkAnchor($0, at: $1) }, time: { checkTimeRef($0, at: $1) }, param: { checkParam($0, at: $1) }, report: { out.append($0) }))
        return out
    }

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
