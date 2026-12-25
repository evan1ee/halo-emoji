#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// The iOS runtime's capability export (ADR-0005): every recipe-addressable name this runtime knows, with its iOS status,
/// the sources that implement it and its constraints, read from the runtime's own tables wherever they exist (the recipe
/// vocabulary, the drawable layers, the soft-fill and Low Power sets, the cue, pass, emblem and tier enums, the limits).
/// `spec/capabilities/registry.json` is generated from this plus the curated Web column
/// (`spec/capabilities/platforms/web.json`, until the Web runtime exports its own at M3) and the limits only the
/// specification sets (`spec/capabilities/spec-limits.json`). `HaloFXCoreTests` fails when the committed registry differs.
///
/// Values are plain JSON (strings, numbers, booleans, arrays, dictionaries), so the export needs no platform.
package enum EffectCapabilities {
    /// One capability as the registry lists it, iOS side.
    package struct Entry {
        package let id: String
        package let kind: String
        package let summary: String
        package let ios: String
        package let evidence: [String]
        /// Constraints and notes (`layers`, `softFill`, `legacyTrail`, `stage`, `schemaVersion`, `notes`).
        package let extra: [(String, Any)]
    }

    static let core = "packages/ios/Sources/HaloFXCore/"
    static let visual = "packages/ios/Sources/HaloFXVisual/"
    static let draw = "packages/ios/Sources/HaloFXDraw/"
    static let audio = "packages/ios/Sources/HaloFXAudio/"
    static let haptics = "packages/ios/Sources/HaloFXHaptics/"

    /// Motions a recipe can ask for (layer `motion.type`: all 9 closed-form engine motions are recipe-addressable).
    package static let recipeMotions = ["ballistic", "wave", "orbit", "spring", "homing", "bounce", "figureEight", "bezier", "gust"]
    /// Every motion, in registry order, with its summary.
    package static let motions: [(String, String)] = [
        ("ballistic", "Gravity plus exponential air drag, closed form."),
        ("wave", "Sideways sine along the path; optional `glide` falling plate."),
        ("orbit", "Orbit a point with radial drift; inward spirals tighten analytically."),
        ("spring", "Damped spring toward a target."),
        ("homing", "Eased arc to a target."),
        ("bounce", "Bounces on a floor with restitution."),
        ("figureEight", "Figure-eight loop."),
        ("bezier", "Cubic Bezier path."),
        ("gust", "Shared one-sided wind gust front."),
    ]
    /// Per-particle modifiers a recipe layer sets.
    package static let modifiers = ["trail", "spin", "flip", "sway", "swayRate", "phase", "bob", "twinkle", "beats", "orient", "facing", "depth"]
    /// Screen-wide washes a recipe sets.
    package static let washes: [(String, String)] = [
        ("backdrop", "Dark veil behind the show."), ("vignette", "Screen-edge glow."), ("flash", "Full-screen wash of light."),
        ("shake", "Damped screen shake."),
    ]
    /// Recipe-addressable modules (schema 4 module blocks), with their sources.
    package static let modules: [(String, String)] = [
        ("field", "Modules/FlowFieldModule.swift"),
        ("shapes.branch", "Modules/ShapeGrowthModule.swift"), ("shapes.fragments", "Modules/ShapeGrowthModule.swift"),
        ("shapes.morph", "Modules/ShapeGrowthModule.swift"), ("shapes.helix", "Modules/ShapeGrowthModule.swift"),
        ("shapes.ring", "Modules/ShapeGrowthModule.swift"),
        ("shapes.bloom", "Modules/ShapeGrowthModule+Blades.swift"), ("shapes.unfold", "Modules/ShapeGrowthModule+Blades.swift"),
        ("environment.accumulate", "Modules/EnvironmentModule.swift"), ("environment.frost", "Modules/EnvironmentModule.swift"),
        ("environment.sky", "Modules/EnvironmentModule.swift"),
    ]
    package static let timeline = ["acts", "beats", "tempo", "events", "remap", "curves"]
    /// Halo Emoji Phase 2–3 capabilities (ADR-0030).
    package static let emojiCapabilities: [(String, String)] = [
        ("character", "Native emoji character with normalized em-box positioning, layering, facing, scale and rotation."),
        ("keyframes", "Deterministic keyframed character animation including independent squash/stretch (`scaleX`, `scaleY`), rotation and opacity."),
        ("glyph-swap", "Transitioning a character's native emoji glyph at a timeline keyframe."),
        ("overlay", "Anchored secondary native emoji cues (e.g. anger vein, sweat drop, sparkles) layered around a character."),
        ("look", "Keyed character look: shear (`skewX`/`skewY`), luminance-keeping `tint`, silhouette `glow` aura, `blur`, and the `wave` and `melt` warps."),
        ("wobble", "Keyed jelly impulse: area-keeping squash and stretch that rings out after the key."),
        ("flex", "Keyed bending of the glyph itself: `bend` arches it from its foot, `bulge` puffs or pinches its middle, `squash` flattens it along any direction."),
        ("jiggle", "Follow-through: a character's body lags behind its feet as it moves, swings past and settles."),
        ("parts", "Places on a character's own artwork (`part`: eyes, mouth, top, feet, sides) that FX, layers, lights, passes and chains can stand at, and that move, turn and bend with it."),
        ("acting", "Whole-body acting of an expression (`acting`): each of the 26 bends, puffs and squashes in its own rhythm, and its cue comes from the eyes, brow, crown or side of the face."),
        ("contact", "Solid characters (`contact`): two that have it press on each other where their outlines meet and flatten there, instead of passing through."),
        ("glyph-blend", "A keyed glyph change that dissolves from the previous emoji (`swap: blend`) instead of cutting."),
        ("smooth-path", "A Catmull-Rom curve through a character's keyed positions (`path: smooth`)."),
        ("ghost", "Afterimages trailing a moving character, optionally tinted."),
        ("shadow", "A soft contact shadow that shrinks and fades as the character rises off the ground."),
        ("extended-ease", "Keyframe eases `elastic`, `bounce`, `anticipate`, `outExpo` and `inOutBack`."),
        ("particle-glyphs", "A `glyph` layer's own native emoji set (`glyphs`), each particle picking one, seeded."),
    ]
    /// Reusable Expression Library capabilities across 10 emotion categories (ADR-0030, Phase 3).
    package static let expressionCapabilities: [(String, String)] = [
        ("happy.joy", "Uplifting rhythmic bounce with gentle squash and stretch."),
        ("happy.excited", "Fast energetic hops with bright scale overshoot."),
        ("happy.laughing", "Rhythmic belly-laugh bounce and rocking tilt."),
        ("angry.angry", "Tense horizontal shake with forward lean."),
        ("angry.furious", "High-frequency rage tremble with aggressive squash and anger-vein cue."),
        ("angry.frustrated", "Tight jitter with exasperated side-to-side tilt."),
        ("sad.sad", "Slow downward droop and subtle deflation."),
        ("sad.crying", "Sobbing vertical tremor with tear-drop cue."),
        ("sad.disappointed", "Gradual slump and downward head tilt."),
        ("surprise.surprised", "Sharp upward pop with stretch overshoot."),
        ("surprise.shocked", "Sudden recoil jolt with rapid micro-shiver."),
        ("surprise.amazed", "Hovering swell with gentle awe sway."),
        ("fear.scared", "Rapid anxious tremble with defensive shrink."),
        ("fear.nervous", "Restless micro-jitter with sweat-drop cue."),
        ("love.loving", "Warm heartbeat pulse with affectionate tilt and heart cue."),
        ("love.shy", "Gentle side-tilt wiggle with bashful dip."),
        ("love.affectionate", "Soft floating sway with warm pulse."),
        ("confusion.confused", "Inquisitive head tilt with question cue."),
        ("confusion.dizzy", "Wobbly orbital sway with dizzy-star cue."),
        ("confidence.proud", "Upright chest-puff swell with steady poise."),
        ("confidence.cool", "Relaxed rhythmic nod with subtle swagger."),
        ("confidence.determined", "Grounded squash-brace lean forward."),
        ("pain.hurt", "Sharp impact flinch with damped recovery wobble."),
        ("pain.stunned", "Off-balance daze sway with star cue."),
        ("mischief.playful", "Cheeky alternating hop and wink-tilt."),
        ("mischief.teasing", "Playful taunt lean and springy bounce."),
    ]
    /// Reusable procedural FX Library capabilities (ADR-0030, Phase 4).
    package static let fxCapabilities: [(String, String)] = [
        ("impact.explosion", "Radial combustion burst with bright core flash, outward flames and cooling embers."),
        ("impact.shockwave", "Expanding shockwave ring with radial distortion pulse."),
        ("impact.sparks", "Directional or radial cooling sparks with luminous trails."),
        ("impact.flash", "Brief full-screen impact light wash with optional damped camera shake."),
        ("impact.debris", "Tumbling ballistic fragments ejected from an impact origin."),
        ("fire.flames", "Layered procedural combustion flames rising from an anchor."),
        ("fire.smoke", "Rolling billow smoke plume with buoyant drift."),
        ("celebration.confetti", "Multi-variant tumbling paper and foil confetti burst or rain."),
        ("energy.lightning", "Branching tapered lightning bolts and electric arcs between origin and target."),
        ("light.glow", "Soft additive halo glow anchored to a point or moving character."),
        ("motion.trail", "Luminous motion streak trail following a moving character or trajectory."),
        ("magic.sparkles", "Twinkling star and dust aura shimmering around an anchor."),
    ]
    /// Reusable Interaction Library capabilities (ADR-0030, Phase 5).
    package static let interactionCapabilities: [(String, String)] = [
        ("move.approach", "Moves an actor smoothly toward a target character or stage point."),
        ("move.retreat", "Moves an actor smoothly away from another character."),
        ("move.orbit", "Orbits an actor around a target character or point."),
        ("move.jump", "Vertical parabolic jump arc with squash anticipation and landing."),
        ("move.dodge", "Quick evasive sidestep or duck away from an incoming threat."),
        ("move.fly", "Elevated curving flight trajectory across the stage."),
        ("relation.face-each-other", "Continuously orients two characters to face one another."),
        ("relation.attract", "Draws two or more characters closer together."),
        ("relation.repel", "Pushes two or more characters apart."),
        ("relation.group", "Gathers multiple characters toward their shared centroid."),
        ("action.attack", "Windup, lunge and strike arc toward a target, emitting a contact event at peak."),
        ("action.dodge", "Reactive evasive sidestep timed to avoid an incoming attack."),
        ("action.block", "Defensive brace posture absorbing an incoming strike."),
        ("action.hit", "Impact flinch reaction at the moment of contact."),
        ("action.recoil", "Knockback impulse away from an impact source with damped recovery."),
        ("action.celebrate", "Victory hop and celebratory tilt sequence."),
        ("action.hug", "Mutual approach and warm squeeze embrace between two characters."),
        ("action.kiss", "Lean-in affection gesture toward a target character."),
        ("action.give", "Presents or slides an item/character forward toward a recipient."),
        ("action.receive", "Welcoming catch/react motion receiving a presented gift."),
        ("fx.shatter", "Fragments a native emoji character into a deterministic square grid of UV-clipped pieces carried by ballistic velocity and gravity."),
        ("fx.dissolve", "Progressive fade of a character while glowing ember particles lift off it from bottom to top."),
        ("fx.ignite", "Progressive elemental ignition on a character with volumetric fire, sparks, and dynamic warm point light."),
        ("fx.freeze", "Progressive crystalline freeze-over on a character with frost crystals, cold mist, and cyan point light."),
        ("fx.assemble", "Pieces fly together into the `actor`, which is hidden until they meet; with `from`, they leave from that character's place and turn into the actor on the way."),
        ("force.impulse", "Radial blast or implosion impulse pushing or pulling characters from an epicenter with persistent end state."),
        ("move.launch", "Accelerating ballistic/thrust launch with squash-stretch and velocity-aligned rotation."),
        ("action.absorb", "Draws the `target` in on a tightening turn and swallows it: it is gone from the hand-over (`emitsAt`) on, and the actor stays a little bigger."),
        ("action.merge", "Two or more `actors` rush together and become the `target`, which is hidden until the hand-over."),
        ("action.split", "The `actor` shakes apart into its `actors`, hidden until the hand-over, which fly out to their own places."),
        ("action.shield", "The actor steps between the `target` and the threat (`from`), takes the blow at the hand-over and steps back."),
        ("action.carry", "The actor fetches the `target`, lifts it at the hand-over, walks it to `to` and sets it down."),
        ("action.throw", "The actor winds up with the `target`, lets go at the hand-over, and it spins in an arc to land at `to` as the action ends."),
    ]
    /// Orders for vocabularies the runtime keeps in dictionaries (the export test checks they cover the runtime exactly).
    package static let gestureOrder = ["tap", "longPress", "drag"]
    package static let variationOrder = ["standard", "fire", "smoke", "cosmic", "weather", "celebration", "symbolic", "neutral"]
    package static let impactStyleOrder = ["light", "medium", "heavy", "rigid", "soft"]
    package static let experienceHapticOrder: [(String, String)] = [
        ("impact", "Preset impact (`style`)."), ("rumble", "Low continuous rumble."), ("ramp", "Rising ramp."),
        ("pattern", "Tapering tap rhythm (`every`, `count`)."),
    ]

    /// Summaries of the capabilities whose wording is not derived from a name.
    static let summaries: [String: String] = [
        "shape.emblem.notes": "Geometry is data generated by tools/emblems/emblems.py (original designs). The variant rides on the legacy `trail` selector; schema 3 recipes name it with `emblem`. iOS plays it from schema 3 recipes and, since M2, from schema 4 (`shape: \"emblem.crown\"`).",
        "shape.emblem.trophy": "Emblem trophy (legacy `trail: 0`).",
        "shape.emblem.crown": "Emblem crown (legacy `trail: 1`).",
        "shape.emblem.rose": "Emblem rose (legacy `trail: 2`).",
        "shape.emblem.lips": "Emblem lips (legacy `trail: 3`).",
        "shape.emblem.bomb": "Emblem bomb (legacy `trail: 4`).",
        "shape.emblem.diamond": "Emblem diamond (legacy `trail: 5`).",
        "shape.emblem.envelope": "Emblem envelope (legacy `trail: 6`).",
        "shape.emblem.heartHands": "Emblem heartHands (legacy `trail: 7`).",
        "shape.emblem.laughingFace": "Emblem laughingFace (legacy `trail: 8`).",
        "shape.emblem.cryingFace": "Emblem cryingFace (legacy `trail: 9`).",
        "shape.emblem.angryFace": "Emblem angryFace (legacy `trail: 10`).",
        "shape.emblem.prayingHands": "Emblem prayingHands (legacy `trail: 11`).",
        "shape.emblem.heartLeft": "Emblem heartLeft (legacy `trail: 12`).",
        "shape.emblem.heartRight": "Emblem heartRight (legacy `trail: 13`).",
        "shape.emblem.shield": "Emblem shield (legacy `trail: 14`).",
        "shape.emblem.rocket": "Emblem rocket (legacy `trail: 15`).",
        "shape.spark": "Point of added light with an optional trail (seconds of path).",
        "shape.comet": "Bright head with a long trail (rocket, meteor).",
        "shape.flash": "Short burst of added light.",
        "shape.confetti": "Tumbling paper; `trail` selects a sub-shape (see variants).",
        "shape.glyph": "An emoji/glyph from `visual.glyphs`.",
        "shape.balloon": "Rising balloon on a string.",
        "shape.flake": "Snowflake.",
        "shape.star": "Four-point twinkle star.",
        "shape.smoke": "Soft drifting smoke puff (soft fill).",
        "shape.glow": "Soft coloured glow (soft fill).",
        "shape.heart": "Drawn heart with glow.",
        "shape.bubble": "Soap bubble that pops.",
        "shape.butterfly": "Flapping wings; `trail` selects butterfly/bat/plume/seed.",
        "shape.drop": "Rain streak.",
        "shape.ring": "Expanding shock ring.",
        "shape.burst": "Comic burst.",
        "shape.shard": "Crystalline shard.",
        "shape.flame": "Organic flame.",
        "shape.note": "Musical note.",
        "shape.stroke": "Glowing calligraphic trim-path along `stroke.points`.",
        "shape.orb": "Volumetric sphere; `trail` selects a sub-shape.",
        "shape.bokeh": "Lens bokeh disc (soft fill).",
        "shape.pixel": "Retro pixel; `trail` selects cube/chevron.",
        "shape.hex": "Hexagonal force-field tile.",
        "shape.bolt": "Lightning bolt.",
        "shape.ray": "Sun rays (soft fill).",
        "shape.ribbon": "Aurora curtain (soft fill).",
        "shape.beam": "Directional light beam from a point emitter; `beam.reach`, `beam.lit`.",
        "shape.arc": "Luminous arc.",
        "shape.emblem": "A drawn symbol (trophy, crown, rose…): portable vector geometry shaded from the particle colour, with pop-in (or `entrance: none` to continue one already on screen), beat pulses, sway, a coin-like tumble (`flip`) and an optional `foil` glint. Always addressed with a variant.",
        "material.combustion": "Layered flame.",
        "material.ember": "Black-body cooling spark.",
        "material.billow": "Rolling smoke.",
        "material.paper": "Flip-angle shading.",
        "material.foil": "Flip shading with specular glint.",
        "material.dust": "Lit only inside the recipe's light cones (`beam.lit`).",
        "material.defocus": "Near-lens blurred snowflake.",
        "material.volumetricFire": "Stateless GPU domain-warped volumetric fire/fireball shader with black-body HDR ramp.",
        "material.plasmaRing": "Stateless GPU swirling accretion/plasma ring shader with Doppler color shift and HDR core.",
        "material.causticWater": "Stateless GPU caustic/refractive water shader with specular sheen.",
        "material.iceCrystal": "Stateless GPU crystalline ice/frost refraction shader with specular facets.",
        "material.lightShaft": "Stateless GPU volumetric light shaft/god-ray shader with animated fBm occlusion.",
        "visual.lights": "Declarative 2D dynamic point lights (max 8) that light particles and emoji.",
        "visual.forceFields": "Shared scene-level force fields with time-varying strength curves and anchor-following vortices/attractors.",
        "visual.colliders": "Circles, capsules and slopes that particles bounce off, slide along or end on (`collides`), fixed or moving with a character; the first touch can be an event.",
        "visual.masks": "Circles, rings, edges and paths that layers, shapes, cues, characters and liquids are cut to (`mask`), keeping the inside or the outside, over time.",
        "visual.liquid": "Bodies of liquid: a rippling surface and drops that join, part, fall in and strike waves, refracting what is behind.",
        "visual.chains": "Jointed bodies: strings, ropes, ribbons, metal chains and tails that hang, swing, trail, wag, lie on colliders and blow in the wind, held at one end or two, and may carry a character.",
        "visual.light-shadows": "Characters throw a shadow away from a light that `casts`, longer and fainter as the light moves off.",
        "stage.loop": "A part of the show that plays more than once (`stage.loop`), up to 10 s longer. Particles, sounds and touches carry over the seam.",
        "stage.focus": "Depth of field (`stage.camera.focus`, `aperture`): layers and characters blur by how far their depth is from the one in focus, which can move.",
        "stage.camera-depth": "The camera tells near from far (`stage.camera.depth`): nearer layers and characters zoom and pan more.",
        "audio.motion": "A sound that changes while it lasts: loudness, place, pitch and brightness over time (`curves`), or a place that follows a character (`at`).",
        "audio.ducking": "Other sounds make room for those on a track whose role is `impact` (`audio.duck`).",
        "haptics.curves": "A lasting touch whose strength and sharpness follow curves.",
        "visual.generations": "Sub-emitters whose children have `curves`, `glyphs`, a `forceField` and sub-emitters of their own, up to three generations, within a particle budget checked before playing.",
        "visual.capture": "Attractors that consume: a particle's life ends when it comes within `capture`, and `onCapture` children are born there.",
        "visual.sceneAnchors": "Passes and rings centred on a character as it moves, and branches, helices and fragments grown from a character or an event (`at`, `from`, `to`).",
        "visual.layerAnchors": "Layers born at a character or an event, carried along by a character (`emitter.follow`), or drawn to one as it moves (`motion.to`).",
        "visual.subEmitters": "Compile-time deterministic sub-emitters (`onDeath`, `onBounce`, `onInterval`, `pathHead`) baked with derived seeds.",
        "stage.camera": "Deterministic 2D camera rig (`zoom`, `panX`, `panY`, `roll`, `chromaticAberration`) applied to the whole picture.",
        "recipe.scenes": "Templates that carry characters, expressions, actions, grown shapes, passes and camera moves; each copy has its own names (`hero`, `hero_2`) and is placed, scaled and dimmed as one.",
        "recipe.repeat": "Instances played several times: `count` copies `every` so many seconds or beats, with gaps that shrink or grow (`gapScale`) and a `stagger` across the stage.",
        "recipe.templates": "Compile-time expanded recipe-local reusable `templates` and `instances` keeping multi-stage sequences compact (<32 KB).",
        "motion.ballistic": "Gravity plus exponential air drag, closed form.",
        "motion.wave": "Sideways sine along the path; optional `glide` falling plate.",
        "motion.orbit": "Orbit a point with radial drift; inward spirals tighten analytically.",
        "motion.spring": "Damped spring toward a target.",
        "motion.homing": "Eased arc to a target.",
        "motion.bounce": "Bounces on a floor with restitution.",
        "motion.figureEight": "Figure-eight loop.",
        "motion.bezier": "Cubic Bezier path.",
        "motion.gust": "Shared one-sided wind gust front.",
        "wash.backdrop": "Dark veil behind the show.",
        "wash.vignette": "Screen-edge glow.",
        "wash.flash": "Full-screen wash of light.",
        "wash.shake": "Damped screen shake.",
        "module.field": "Field & Flow: curl noise, vortices, attractors and wind, baked at compile time into particle tracks.",
        "module.shapes.branch": "Forking kinked paths (lightning, cracks, vines).",
        "module.shapes.fragments": "Disc broken into cells, released along a sweep.",
        "module.shapes.morph": "Stroke easing between two point lists.",
        "module.shapes.helix": "Two twisting strands with rungs.",
        "module.shapes.ring": "SDF ring with plasma edge; radius as a curve.",
        "module.shapes.bloom": "Filled, shaded blades (petals, leaves, crystals) opening around a centre, in a spiral or in rings, seen from above or from the side.",
        "module.shapes.unfold": "Filled, shaded blades (feathers, panels, leaves) swinging open from a hinge; mirrored, a pair of wings that can beat.",
        "module.environment.accumulate": "Particles settle and pile on a ground line.",
        "module.environment.frost": "Frost creeping in from screen edges.",
        "module.environment.sky": "Time-of-day gradient with a strength curve.",
        "pass.swirl": "Light & Surface pass (distort stage), Metal stitchable shader.",
        "pass.lens": "Light & Surface pass (distort stage), Metal stitchable shader.",
        "pass.shockwave": "Light & Surface pass (distort stage), Metal stitchable shader.",
        "pass.ripple": "Light & Surface pass (distort stage), Metal stitchable shader.",
        "pass.shimmer": "Light & Surface pass (distort stage), Metal stitchable shader.",
        "pass.fog": "Light & Surface pass (generateBehind stage), Metal stitchable shader.",
        "pass.sky": "Light & Surface pass (generateBehind stage), Metal stitchable shader.",
        "pass.ring": "Light & Surface pass (generateFront stage), Metal stitchable shader.",
        "pass.tint": "Light & Surface pass (color stage), Metal stitchable shader.",
        "pass.dissolve": "Light & Surface pass (color stage), Metal stitchable shader.",
        "pass.grade": "Light & Surface pass (color stage), Metal stitchable shader: colour grade keeping luminance, toward the tint's hue.",
        "timeline.acts": "Named acts; time references `{act, u}`.",
        "timeline.beats": "Named beats; time references `{at, offset}`.",
        "timeline.tempo": "A tempo to count in: time references `{beat, offset}` and repeats every so many beats.",
        "timeline.events": "Events from more than actions: a character's key, a moment of an FX cue, the first landing or capture of a layer, and a pass reaching each character.",
        "timeline.remap": "Piecewise-linear time remap (slow motion, freeze, reverse). Excludes audio/haptic tracks.",
        "timeline.curves": "Keyframed parameter curves with eases; named refs.",
        "audio.tracks": "Schema 3 audio tracks: variants, pitch/gain/timing jitter, envelopes, loops on the timeline.",
        "haptic.tap": "Crisp transient.",
        "haptic.thud": "Weighty low transient.",
        "haptic.swell": "Rising continuous crescendo.",
        "haptic.flutter": "Delicate burst of taps.",
        "haptic.pulse": "Continuous pulse.",
        "haptic.impact": "Preset impact (`style`).",
        "haptic.rumble": "Low continuous rumble.",
        "haptic.ramp": "Rising ramp.",
        "haptic.pattern": "Tapering tap rhythm (`every`, `count`).",
        "text.formation": "Optional message formed from the effect's own particles (CoreText/Canvas rasterised).",
        "tier.mobile": "Tier 1: one pass, budget x0.6.",
        "tier.high": "Tier 2: two passes, host hook, budget x1.0.",
        "tier.experimental": "Tier 3: three passes, budget x1.4.",
        "render.metal.softfill": "Removed Metal rasteriser for soft fills only, superseded by `render.metal.compositor` (ADR-0039).",
        "render.metal.compositor": "Unified HDR (`rgba16Float`) offscreen Metal compositor with emoji textures, blend modes, ping-pong distortion/color passes, an HDR bloom chain, and filmic tone mapping.",
        "render.webgpu": "WebGPU backend.",
        "simulation.gpu-live": "Live GPU simulation (fluids, physics) - not in any runtime.",
        "render.3d": "3D scenes - not in any runtime.",
    ]

    static func summary(_ id: String) -> String { summaries[id] ?? "" }

    /// Every capability, in registry order.
    package static var entries: [Entry] {
        var out: [Entry] = []
        func add(_ id: String, _ kind: String, _ summary: String, _ ios: String, _ evidence: [String], _ extra: [(String, Any)] = []) {
            out.append(Entry(id: id, kind: kind, summary: summary, ios: ios, evidence: evidence, extra: extra))
        }
        let layers = ["back", "light", "front"]
        let kindName: (EffectScript.Particle.Kind) -> String = { "\($0)" }

        for kind in EffectScript.Particle.Kind.allCases where kind != .emblem && kind != .blade && kind != .chain {
            let name = kindName(kind)
            add("shape.\(name)", "shape", summary("shape.\(name)"), EffectRecipe.kinds[name] == nil ? "engine" : "recipe",
                [core + "EffectScript+Particle.swift"], shapeExtra(kind, layers: layers))
        }
        for (kind, variants) in EffectShapeVariants.byKind {
            for (trail, variant) in variants.enumerated() {
                add("shape.\(kind).\(variant)", "shape-variant", "\(kind.prefix(1).uppercased() + kind.dropFirst()) sub-shape \(variant) (legacy `trail: \(trail)`).",
                    "recipe", [core + "EffectShapeVariants.swift",
                               visual + (["confetti", "flake"].contains(kind) ? "EffectRenderer+Paper.swift" : "EffectRenderer+Figures.swift")],
                    [("legacyTrail", trail),
                     ("notes", "Schema 4 names it (`shape: \"\(kind).\(variant)\"`); schema 1–3 recipes select it with the numeric `trail`.")])
            }
        }
        add("shape.emblem", "shape", summary("shape.emblem"), EffectRecipe.kinds["emblem"] == nil ? "engine" : "recipe",
            [core + "EffectEmblem.swift", core + "EffectEmblem+Geometry.swift", visual + "EffectRenderer+Figures.swift"],
            shapeExtra(.emblem, layers: layers) + [("deprecated", true), ("notes", summary("shape.emblem.notes"))])
        for (trail, emblem) in EffectEmblem.allCases.enumerated() {
            add("shape.emblem.\(emblem.rawValue)", "shape-variant", summary("shape.emblem.\(emblem.rawValue)"), "recipe",
                [core + "EffectEmblem.swift", core + "EffectEmblem+Geometry.swift"], [("legacyTrail", trail)])
        }
        for material in EffectScript.Particle.Material.allCases {
            let name = "\(material)"
            add("material.\(name)", "material", summary("material.\(name)"), EffectRecipe.materials[name] == nil ? "engine" : "recipe",
                [visual + "EffectAdvanced.swift"])
        }
        for (name, text) in motions {
            add("motion.\(name)", "motion", text, recipeMotions.contains(name) ? "recipe" : "engine", [core + "EffectScript+Particle.swift"])
        }
        for name in modifiers {
            add("modifier.\(name)", "modifier", "Per-particle `\(name)` modifier.", "recipe", [core + "EffectRecipe.swift"])
        }
        for (name, text) in washes { add("wash.\(name)", "wash", text, "recipe", [core + "EffectRecipe.swift"]) }
        for (name, source) in modules {
            add("module.\(name)", "module", summary("module.\(name)"), "recipe", [core + source], [("schemaVersion", 1)])
        }
        for pass in EffectPass.Kind.allCases {
            let stage = "\(pass.stage)"
            if pass.stage == .light {
                add("pass.\(pass.rawValue)", "pass", "Light & Surface pass (light stage): the light layer spreads into a soft halo, drawn by the renderer as a blurred additive copy (no shader).",
                    "recipe", [core + "Modules/LightSurfaceModule.swift", visual + "EffectRenderer.swift"], [("stage", stage)])
                continue
            }
            add("pass.\(pass.rawValue)", "pass", summary("pass.\(pass.rawValue)"), "recipe",
                [core + "Modules/LightSurfaceModule.swift", visual + "Shaders/EffectPasses.metal"], [("stage", stage)])
        }
        for name in timeline {
            add("timeline.\(name)", "timeline", summary("timeline.\(name)"), "recipe", [core + "Modules/EffectChoreography.swift"])
        }
        for cue in EffectScript.Cue.Kind.allCases {
            let name = "\(cue)"
            add("audio.sound.\(name)", "sound", "Synthesised voice `\(name)` (no bundled audio).",
                EffectRecipe.cueKinds[name] == nil ? "engine" : "recipe", [audio + "EffectSynth.swift"])
        }
        for space in EffectScript.AcousticSpace.allCases {
            let name = "\(space)"
            add("audio.space.\(name)", "acoustic-space", "Room reverb `\(name)`.", EffectRecipe.spaces[name] == nil ? "engine" : "recipe",
                [audio + "EffectSynth+Room.swift"])
        }
        add("audio.tracks", "audio", summary("audio.tracks"), "recipe", [core + "EffectRecipe+Experience.swift"])
        for id in ["audio.motion", "audio.ducking"] {
            add(id, "audio", summary(id), "recipe", [core + "EffectRecipeV5+Scene.swift", audio + "EffectSynth+Motion.swift"])
        }
        add("haptics.curves", "haptic", summary("haptics.curves"), "recipe", [core + "EffectScript+Scene.swift", haptics + "EffectHapticsEngine.swift"])
        for haptic in EffectScript.Haptic.Kind.allCases {
            let name = "\(haptic)"
            add("haptic.\(name)", "haptic", summary("haptic.\(name)"), EffectRecipe.hapticKinds[name] == nil ? "engine" : "recipe",
                [haptics + "EffectHapticsEngine.swift"])
        }
        for (name, text) in experienceHapticOrder {
            add("haptic.\(name)", "haptic", text, "recipe", [core + "EffectRecipe+Experience.swift"])
        }
        for name in impactStyleOrder {
            add("haptic.style.\(name)", "haptic-style", "Impact preset `\(name)`.", "recipe", [core + "EffectRecipe+Experience.swift"])
        }
        for name in gestureOrder {
            add("interaction.\(name)", "interaction", "Gesture `\(name)` spawns a seeded response (particles, sound, tap) at the touch.",
                "recipe", [core + "EffectInteraction.swift"])
        }
        for name in variationOrder {
            add("variation.profile.\(name)", "variation-profile", "Variation family `\(name)`.", "recipe", [core + "EffectVariation.swift"])
        }
        add("variation.performance", "variation", "Per-send performance (variation version 2, ADR-0031): seeded, bounded drift "
            + "heading, spin direction and rate, flutter tempo, fine-particle count, and each character's rock, size and mirror; "
            + "`variation.performance` narrows or widens it within the ceilings.", "recipe", [core + "EffectVariation.swift"])
        add("text.formation", "text", summary("text.formation"), "recipe", [core + "EffectTextFormation.swift"])
        for tier in EffectTier.allCases {
            let name = "\(tier)"
            add("tier.\(name)", "quality-tier", summary("tier.\(name)"), "recipe", [core + "Modules/EffectQuality.swift"])
        }
        for (name, text) in emojiCapabilities {
            add("emoji.\(name)", "emoji", text, "recipe", [core + "EmojiLibrary.swift", visual + "EffectRenderer+Emoji.swift"])
        }
        for (name, text) in expressionCapabilities {
            add("expression.\(name)", "expression", text, "recipe", [core + "ExpressionLibrary.swift", visual + "EffectRenderer+Emoji.swift"])
        }
        for (name, text) in fxCapabilities {
            add("fx.\(name)", "fx", text, "recipe", [core + "FXLibrary.swift", visual + "EffectRenderer.swift"])
        }
        for (name, text) in interactionCapabilities {
            add("interaction.\(name)", "interaction-action", text, "recipe", [core + "InteractionLibrary.swift"])
        }
        add("render.metal.softfill", "renderer", summary("render.metal.softfill"), "unsupported", [], [("deprecated", true)])
        add("render.metal.compositor", "renderer", summary("render.metal.compositor"), "engine", [visual + "EffectMetalCompositor.swift"])
        add("visual.lights", "cinematic", summary("visual.lights"), "recipe", [core + "EffectRecipeV5.swift", visual + "EffectMetalCompositor.swift"])
        add("visual.forceFields", "cinematic", summary("visual.forceFields"), "recipe", [core + "EffectRecipeV5.swift", core + "Modules/FlowFieldModule.swift"])
        add("visual.subEmitters", "cinematic", summary("visual.subEmitters"), "recipe", [core + "EffectRecipeV5.swift"])
        add("visual.layerAnchors", "cinematic", summary("visual.layerAnchors"), "recipe", [core + "EffectRecipeV5+Anchors.swift"])
        add("visual.generations", "cinematic", summary("visual.generations"), "recipe", [core + "EffectRecipeV5+Cinematic.swift"])
        add("visual.capture", "cinematic", summary("visual.capture"), "recipe", [core + "Modules/FlowFieldModule.swift"])
        add("visual.sceneAnchors", "cinematic", summary("visual.sceneAnchors"), "recipe", [core + "EffectRecipeV5+Anchors.swift", visual + "EffectMetalCompositor.swift"])
        add("stage.camera", "cinematic", summary("stage.camera"), "recipe", [core + "EffectScript.swift", visual + "EffectMetalCompositor.swift"])
        add("stage.camera-depth", "cinematic", summary("stage.camera-depth"), "recipe", [core + "EffectScript+Scene.swift", visual + "EffectMetalCompositor.swift"])
        add("stage.loop", "cinematic", summary("stage.loop"), "recipe", [core + "EffectScript+Loop.swift"])
        add("stage.focus", "cinematic", summary("stage.focus"), "recipe", [core + "EffectScript+Focus.swift", draw + "FocusRules.swift"])
        add("visual.colliders", "cinematic", summary("visual.colliders"), "recipe", [core + "Modules/CollisionModule.swift"])
        add("visual.masks", "cinematic", summary("visual.masks"), "recipe", [core + "EffectRecipeV5+Scene.swift", visual + "EffectMasks.swift"])
        add("visual.chains", "cinematic", summary("visual.chains"), "recipe", [core + "Modules/ChainModule.swift", core + "EffectRecipeV5+Chains.swift", draw + "EffectChains.swift"])
        add("visual.liquid", "cinematic", summary("visual.liquid"), "recipe", [core + "EffectRecipeV5+Scene.swift", visual + "EffectLiquids.swift"])
        add("visual.light-shadows", "cinematic", summary("visual.light-shadows"), "recipe", [core + "EffectRecipeV5+Cinematic.swift", visual + "EffectRenderer+EmojiLook.swift"])
        add("recipe.scenes", "cinematic", summary("recipe.scenes"), "recipe", [core + "EffectRecipeV5+Templates.swift"])
        add("recipe.repeat", "cinematic", summary("recipe.repeat"), "recipe", [core + "EffectRecipeV5+Templates.swift"])
        add("recipe.templates", "cinematic", summary("recipe.templates"), "recipe", [core + "EffectRecipeV5+Templates.swift"])
        add("render.webgpu", "renderer", summary("render.webgpu"), "unsupported", [])
        add("simulation.gpu-live", "simulation", summary("simulation.gpu-live"), "planned", [])
        add("render.3d", "renderer", summary("render.3d"), "planned", [])
        return out
    }

    static func shapeExtra(_ kind: EffectScript.Particle.Kind, layers: [String]) -> [(String, Any)] {
        let name = "\(kind)"
        return [
            ("layers", layers.filter { EffectRecipe.drawable[$0]?.contains(name) == true }),
            ("softFill", EffectCost.softKinds.contains(kind)),
            ("thinnedInLowPower", EffectScript.thinnedInLowPower.contains(kind)),
        ]
    }

    /// The global limits this runtime enforces.
    package static var limits: [String: Any] {
        let budget = EffectBudget.standard
        var tierScale: [String: Any] = [:]
        for tier in EffectTier.allCases {
            tierScale["\(tier)"] = ["particles": tier.budgetScale.particles, "softFill": tier.budgetScale.softFill]
        }
        var intensity: [String: Any] = [:]
        for level in EffectIntensity.allCases {
            intensity["\(level)"] = ["particles": level.particles, "loudness": level.loudness]
        }
        let c = EffectVariationProfile.ceilings, pc = EffectVariationProfile.Performance.ceilings
        return [
            "maxDurationSeconds": EffectLimits.maximumDuration,
            "designWidthPoints": EffectLimits.designWidth,
            "drawsPerParticle": EffectStage.drawsPerParticle,
            "budget": [
                "peakParticles": budget.peakParticles, "peakSoftFillScreens": budget.peakSoftFill, "trackSamples": budget.trackSamples,
                "tierScale": tierScale,
            ] as [String: Any],
            "intensity": intensity,
            "audio": [
                "maxPitchJitter": EffectRecipe.maxPitchJitter, "maxTimingJitter": EffectRecipe.maxTimingJitter,
                "maxGainJitter": EffectRecipe.maxGainJitter, "pitchRange": [EffectRecipe.pitchRange.lowerBound, EffectRecipe.pitchRange.upperBound],
            ] as [String: Any],
            "loop": ["minSeconds": EffectScript.Loop.shortest, "maxAddedSeconds": EffectScript.Loop.longest],
            "haptics": ["comfortBudget": EffectRecipe.hapticComfortBudget, "minSpacingSeconds": EffectHapticTiming.fastSpacing],
            "variationCeilings": [
                "energy": c.energy, "eventJitter": c.eventJitter, "hue": c.hue, "warmth": c.warmth, "wind": c.wind, "flicker": c.flicker,
                "flickerRate": c.flickerRate,
                "performance": [
                    "turn": pc.turn, "spinJitter": pc.spinJitter, "tempo": pc.tempo, "thin": pc.thin, "rock": pc.rock, "scale": pc.scale,
                ] as [String: Any],
            ] as [String: Any],
            "interaction": [
                "maxResponsesPerGesture": EffectInteraction.maxResponsesPerGesture, "defaultResponses": EffectInteraction.defaultResponses,
            ],
        ]
    }
}
