#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
}
