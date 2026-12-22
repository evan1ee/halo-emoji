#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Data-driven effects (docs/effects/expansion/HALO_EFFECTS_EXPANSION_PLAN.md §5.1): an effect described as layers of
/// particles, cues and haptics in `Resources/EffectRecipes.json`, played by `EffectStage.perform(_:)`. One interpreter
/// serves every recipe, so the web port only has to port this file to play them all.
///
/// The contract with that port:
/// - Positions are fractions of the screen (`x` of width, `y` of height); sizes, speeds and distances are design points
///   (multiplied by `scale`); times are seconds.
/// - Layers run in file order. Every particle draws exactly `drawsPerParticle` random numbers, in the order of
///   `EffectStage.sample(_:)`, whether or not a field is used, so adding a field never shifts later particles.
/// - Cues and haptics come after all layers, in file order (cues draw one number each for their variation).
package struct EffectRecipe: Decodable, Sendable {
    package let id: String
    /// Acoustic space: `intimate`, `studio`, `outdoor` or `cathedral`.
    package let space: String
    /// The existing effect whose text-formation profile this one borrows.
    package let text: String
    package var glyphs: [String]?
    package var backdrop: Backdrop?
    package var vignettes: [Wash]?
    package var flashes: [Wash]?
    package var shakes: [Shake]?
    package let layers: [Layer]
    /// Each layer's depth (capability C6: 0 far … 1 near), or nil; nil when no layer uses depth. Set by the reader from the
    /// lowered layers, and kept beside `layers` rather than in `Layer` because plans store interaction layers whole and
    /// every plan must hash as before.
    package var layerDepths: [Span?]?
    package let cues: [Cue]
    package var motifs: [Motif]?
    package let haptics: [Haptic]
    /// Recipe format version: absent means 1. Version 2 adds the cinematic keys below; the book refuses newer versions.
    package var schema: Int?
    /// Choreography: named acts and beats, and an optional time remap.
    package var timeline: EffectTimelineSpec?
    /// Field & Flow blocks (`FlowFieldModule`): particles carried by a flow field, baked at build time.
    package var fields: [FlowFieldModule.Block]?
    /// Shape & Growth blocks (`ShapeGrowthModule`).
    package var shapes: [ShapeGrowthModule.Block]?
    /// Environment blocks (`EnvironmentModule`).
    package var environment: [EnvironmentModule.Block]?
    /// Light & Surface passes.
    package var passes: [EffectPassSpec]?
    // Schema 3, the experience layer (`EffectRecipe+Experience.swift`).
    package var name: String?
    package var version: Int?
    package var category: String?
    package var summary: String?
    package var loop: String?
    package var audio: AudioSpec?
    package var haptic: HapticSpec?
    package var interaction: [InteractionSpec]?
    package var variation: VariationSpec?
    package var quality: QualitySpec?
    package var requires: Requires?

    /// The newest recipe format this interpreter plays (3 adds the experience layer).
    package static let supportedSchema = 3

    package struct Backdrop: Decodable, Sendable {
        package let opacity: Double
        package let color: RGB
        package var holdEnd: Double?
    }

    /// A vignette or a flash.
    package struct Wash: Decodable, Sendable {
        package let t: Double
        package let color: RGB
        package let strength: Double
        package let life: Double
    }

    package struct Shake: Decodable, Sendable {
        package let t: Double
        package let amplitude: Double
        package let life: Double
    }

    package struct Cue: Decodable, Sendable {
        package let t: Double
        package let kind: String
        package let intensity: Double
        /// Pan position as a fraction of the width.
        package let x: Double
        package var pitch: Double?
    }

    package struct Motif: Decodable, Sendable {
        package let kind: String
        package var x: Double?
        /// `[time, pitch, intensity]` per note.
        package let notes: [[Double]]
    }

    package struct Haptic: Decodable, Sendable {
        package let t: Double
        package let kind: String
        package let intensity: Double
        package var sharpness: Double?
        package var duration: Double?
    }

    /// A colour as `[r, g, b]` or `[r, g, b, a]`, components 0...1.
    package struct RGB: Decodable, Sendable {
        package let r: Double, g: Double, b: Double, a: Double
        package init(from decoder: any Decoder) throws {
            let values = try decoder.singleValueContainer().decode([Double].self)
            guard values.count == 3 || values.count == 4 else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "colour needs 3 or 4 components"))  // l10n:exempt: recipe diagnostic for tests
            }
            (r, g, b, a) = (values[0], values[1], values[2], values.count == 4 ? values[3] : 1)
        }
        package var color: EffectColor { EffectColor(red: r, green: g, blue: b).opacity(a) }
    }

    /// A number or a `[low, high]` range to draw from uniformly.
    package struct Span: Decodable, Sendable {
        package let low: Double, high: Double
        package init(_ low: Double, _ high: Double) { (self.low, self.high) = (low, high) }
        package init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Double.self) { (low, high) = (value, value); return }
            let values = try container.decode([Double].self)
            guard values.count == 2 else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a range is [low, high]"))  // l10n:exempt: recipe diagnostic for tests
            }
            (low, high) = (values[0], values[1])
        }
        package static let zero = Span(0, 0)
        package func at(_ unit: Double) -> Double { low + (high - low) * unit }
    }

    package struct Layer: Decodable, Sendable {
        /// Without `at`: spawn anywhere in `x`×`y` (screen fractions), moving at (`vx`, `vy`). With `at`: spawn at that point
        /// (`x`, `y` become offsets in design points), moving `speed` at `angle`. `spawn` only documents intent (`field`/`burst`).
        package var spawn: String?
        /// A particle kind (`spark`, `confetti`, `glyph`, `beam`, `stroke`, …).
        package let kind: String
        /// `back`, `light` or `front`.
        package let layer: String
        package var count: Double
        /// When true, `count` is exact; otherwise it scales with intensity.
        package var fixed: Bool?
        package let colors: [RGB]
        package var at: [Double]?
        package var x: Span?
        package var y: Span?
        package var vx: Span?
        package var vy: Span?
        package var speed: Span?
        package var angle: Span?
        package var delay: Span
        package let life: Span
        package let size: Span

        package init(shifting base: EffectRecipe.Layer, by offset: Double) {
            self = base
            self.delay = EffectRecipe.Span(base.delay.low + offset, base.delay.high + offset)
        }
        package var trail: Span?
        package var spin: Span?
        package var flip: Span?
        package var sway: Span?
        package var swayRate: Span?
        package var gravity: Double?
        package var drag: Double?
        package var twinkle: Bool?
        package var beats: [Double]?
        package var bob: Double?
        package var orient: Bool?
        /// Glyphs: mirror each one to face its horizontal travel (emoji face left).
        package var facing: Bool?
        package var material: String?
        /// `[amplitude low, amplitude high, frequency low, frequency high]`: a sideways wave along the path.
        package var wave: [Double]?
        /// Turn waving particles into falling plates (`leaf` or `petal`); every `every`-th one tumbles instead.
        package var glide: Glide?
        /// Orbit `at`: start at `radius`, drift outward at `speed`, turn at `spinRate` radians per second.
        package var radius: Span?
        package var spinRate: Span?
        /// Starting angle in radians (an orbit's start, a glyph's tilt); random when absent.
        package var phase: Span?
        package var orbit: Bool?
        package var spring: Spring?
        package var homing: Homing?
        package var bounce: Bounce?
        package var figureEight: FigureEight?
        package var bezier: Bezier?
        package var gust: Gust?
        /// Beams: their direction comes from `angle`, their reach in screen heights from `reach`, their spread from
        /// `trail`; `lit` also adds a light cone so `dust` particles show where the beam passes.
        package var reach: Double?
        package var lit: Bool?
        /// Strokes: the path in screen fractions, drawn `solid` (at once) or traced with `segment` of tail.
        package var points: [[Double]]?
        package var segment: Double?
        package var solid: Bool?
        /// Emblems: which drawn symbol (an `EffectEmblem` raw name such as `crown`), and `entrance`: `pop` (default) or
        /// `none`, for an emblem that continues one already on screen.
        package var emblem: String?
        package var entrance: String?

        package struct Glide: Decodable, Sendable {
            package let plate: String
            package var every: Int?
        }

        package struct Spring: Decodable, Sendable {
            package let to: [Double]
            package let stiffness: Double
            package let damping: Double
        }

        package struct Homing: Decodable, Sendable {
            package let to: [Double]
            package var arcHeight: Double?
        }

        package struct Bounce: Decodable, Sendable {
            package let floor: Double
            package let restitution: Double
            /// The event that fires at the first landing (`timeline.events`).
            package var emits: String?
        }

        package struct FigureEight: Decodable, Sendable {
            package var center: [Double]?
            package let radiusX: Double
            package let radiusY: Double
            package let rate: Double
        }

        package struct Bezier: Decodable, Sendable {
            package let control1: [Double]
            package let control2: [Double]
            package let to: [Double]
        }

        package struct Gust: Decodable, Sendable {
            package let strength: Double
            package let rate: Double
            package var lag: Double?
        }
    }

    package static let kinds: [String: EffectScript.Particle.Kind] = [
        "spark": .spark, "comet": .comet, "flash": .flash, "confetti": .confetti, "glyph": .glyph, "balloon": .balloon,
        "flake": .flake, "star": .star, "smoke": .smoke, "glow": .glow, "heart": .heart, "bubble": .bubble,
        "butterfly": .butterfly, "drop": .drop, "ring": .ring, "burst": .burst, "shard": .shard, "flame": .flame,
        "note": .note, "stroke": .stroke, "orb": .orb, "bokeh": .bokeh, "pixel": .pixel, "hex": .hex, "bolt": .bolt,
        "ray": .ray, "ribbon": .ribbon, "beam": .beam, "arc": .arc, "emblem": .emblem,
    ]

    package static let materials: [String: EffectScript.Particle.Material] = [
        "combustion": .combustion, "ember": .ember, "billow": .billow, "paper": .paper, "foil": .foil, "dust": .dust,
        "defocus": .defocus, "volumetricFire": .volumetricFire, "plasmaRing": .plasmaRing,
        "causticWater": .causticWater, "iceCrystal": .iceCrystal, "lightShaft": .lightShaft,
    ]

    package static let spaces: [String: EffectScript.AcousticSpace] = [
        "intimate": .intimate, "studio": .studio, "outdoor": .outdoor, "cathedral": .cathedral,
    ]

    package static let cueKinds = Dictionary(uniqueKeysWithValues: EffectScript.Cue.Kind.allCases.map { ("\($0)", $0) })

    package static let hapticKinds: [String: EffectScript.Haptic.Kind] = [
        "tap": .tap, "thud": .thud, "swell": .swell, "flutter": .flutter, "pulse": .pulse,
    ]

    /// The kinds each renderer layer draws (a kind on another layer would be silently skipped).
    package static let drawable: [String: Set<String>] = [
        "back": ["ray", "ribbon", "beam", "arc", "bokeh", "orb", "stroke", "glow", "smoke"],
        "light": ["stroke", "ray", "beam", "arc", "ribbon", "bokeh", "flame", "shard", "note", "star", "heart", "ring", "orb", "pixel",
                  "hex", "bolt", "flash", "spark", "comet", "emblem"],
        "front": ["stroke", "bokeh", "smoke", "glow", "glyph", "balloon", "flake", "star", "heart", "bubble", "butterfly", "shard", "flame",
                  "note", "orb", "pixel", "hex", "ring", "drop", "burst", "confetti", "emblem"],
    ]

    /// Every name in the recipe resolves (kinds, layers, materials, cues, haptics, space) and every shape is complete.
    /// The book refuses a recipe that fails, so a typo is a test failure, not a silently empty layer.
    package var problems: [String] {
        var found: [String] = []
        if Self.spaces[space] == nil { found.append("space \(space)") }
        for (index, layer) in layers.enumerated() {
            let name = "layer \(index)"
            if Self.kinds[layer.kind] == nil { found.append("\(name) kind \(layer.kind)") }
            if let drawable = Self.drawable[layer.layer] {
                if Self.kinds[layer.kind] != nil, !drawable.contains(layer.kind) { found.append("\(name) \(layer.kind) not drawn on \(layer.layer)") }  // l10n:exempt: recipe diagnostic for tests
            } else {
                found.append("\(name) layer \(layer.layer)")
            }
            if let material = layer.material, Self.materials[material] == nil { found.append("\(name) material \(material)") }
            if layer.colors.isEmpty { found.append("\(name) has no colours") }  // l10n:exempt: recipe diagnostic for tests
            if let spawn = layer.spawn, !["field", "burst"].contains(spawn) { found.append("\(name) spawn \(spawn)") }
            if (layer.spawn == "burst" || layer.orbit == true || layer.kind == "beam"), layer.at?.count != 2 {
                found.append("\(name) needs `at`")  // l10n:exempt: recipe diagnostic for tests
            }
            if let wave = layer.wave, wave.count != 4 { found.append("\(name) wave needs 4 numbers") }  // l10n:exempt: recipe diagnostic for tests
            if let glide = layer.glide, !["leaf", "petal"].contains(glide.plate) { found.append("\(name) glide \(glide.plate)") }
            if layer.glide != nil, layer.wave == nil { found.append("\(name) glide needs wave") }  // l10n:exempt: recipe diagnostic for tests
            if let homing = layer.homing {
                if homing.to.count != 2 { found.append("\(name) homing needs 2-element `to`") }  // l10n:exempt: recipe diagnostic for tests
                if let arc = homing.arcHeight, abs(arc) > 1000 { found.append("\(name) homing arcHeight out of range") }  // l10n:exempt: recipe diagnostic for tests
            }
            if let bounce = layer.bounce {
                if bounce.floor < 0 || bounce.floor > 1.5 { found.append("\(name) bounce floor out of range") }  // l10n:exempt: recipe diagnostic for tests
                if bounce.restitution < 0 || bounce.restitution > 0.92 { found.append("\(name) bounce restitution out of range") }  // l10n:exempt: recipe diagnostic for tests
            }
            if let fig = layer.figureEight {
                if let center = fig.center, center.count != 2 { found.append("\(name) figureEight center needs 2 numbers") }  // l10n:exempt: recipe diagnostic for tests
                if fig.radiusX <= 0 || fig.radiusX > 1000 || fig.radiusY <= 0 || fig.radiusY > 1000 {
                    found.append("\(name) figureEight radii out of range")  // l10n:exempt: recipe diagnostic for tests
                }
                if abs(fig.rate) > 50 { found.append("\(name) figureEight rate out of range") }  // l10n:exempt: recipe diagnostic for tests
            }
            if let bezier = layer.bezier {
                if bezier.control1.count != 2 || bezier.control2.count != 2 || bezier.to.count != 2 {
                    found.append("\(name) bezier needs 2-element control1, control2 and to")  // l10n:exempt: recipe diagnostic for tests
                }
            }
            if let gust = layer.gust {
                if abs(gust.strength) > 2000 { found.append("\(name) gust strength out of range") }  // l10n:exempt: recipe diagnostic for tests
                if gust.rate <= 0 || gust.rate > 50 { found.append("\(name) gust rate out of range") }  // l10n:exempt: recipe diagnostic for tests
                if let lag = gust.lag, lag < 0 || lag > 1 { found.append("\(name) gust lag out of range") }  // l10n:exempt: recipe diagnostic for tests
            }
            if layer.kind == "stroke", (layer.points?.count ?? 0) < 2 { found.append("\(name) stroke needs points") }  // l10n:exempt: recipe diagnostic for tests
            if layer.kind == "emblem", EffectEmblem(rawValue: layer.emblem ?? "") == nil {
                found.append("\(name) emblem \(layer.emblem ?? "missing")")  // l10n:exempt: recipe diagnostic for tests
            }
            if let entrance = layer.entrance, layer.kind != "emblem" || !["pop", "none"].contains(entrance) {
                found.append("\(name) entrance \(entrance)")  // l10n:exempt: recipe diagnostic for tests
            }
            if layer.emblem != nil, layer.kind != "emblem" { found.append("\(name) emblem on \(layer.kind)") }  // l10n:exempt: recipe diagnostic for tests
            if layer.kind == "glyph", (glyphs ?? []).isEmpty { found.append("\(name) glyph without glyphs") }  // l10n:exempt: recipe diagnostic for tests
        }
        for (index, block) in (fields ?? []).enumerated() {
            let name = "field \(index)"
            if Self.kinds[block.layer.kind] == nil { found.append("\(name) kind \(block.layer.kind)") }
            if let drawable = Self.drawable[block.layer.layer], !drawable.contains(block.layer.kind) {
                found.append("\(name) \(block.layer.kind) not drawn on \(block.layer.layer)")  // l10n:exempt: recipe diagnostic for tests
            }
            if ["stroke", "beam", "emblem"].contains(block.layer.kind) { found.append("\(name) cannot carry \(block.layer.kind)") }  // l10n:exempt: recipe diagnostic for tests
            if block.layer.colors.isEmpty { found.append("\(name) has no colours") }  // l10n:exempt: recipe diagnostic for tests
            for v in block.vortices ?? [] where v.at.count != 2 { found.append("\(name) vortex needs `at`") }  // l10n:exempt: recipe diagnostic for tests
            for a in block.attractors ?? [] where a.at.count != 2 { found.append("\(name) attractor needs `at`") }  // l10n:exempt: recipe diagnostic for tests
            if let wind = block.wind, wind.count != 2 { found.append("\(name) wind needs 2 numbers") }  // l10n:exempt: recipe diagnostic for tests
        }
        let cinematic = timeline != nil || shapes != nil || environment != nil || passes != nil
        if let schema, schema > Self.supportedSchema { found.append("schema \(schema) is newer than \(Self.supportedSchema)") }  // l10n:exempt: recipe diagnostic for tests
        if cinematic, (schema ?? 1) < 2 { found.append("cinematic keys need schema 2") }  // l10n:exempt: recipe diagnostic for tests
        let line = timeline?.timeline ?? EffectTimeline()
        var named = Set((shapes ?? []).compactMap(\.name))
        named.formUnion((passes ?? []).compactMap(\.name))
        func check(_ ref: EffectTimeRef?, _ what: String) {
            for label in ref.map(line.unknownLabels) ?? [] { found.append("\(what) names unknown \(label)") }  // l10n:exempt: recipe diagnostic for tests
        }
        for (index, shape) in (shapes ?? []).enumerated() {
            check(shape.delay, "shape \(index)")
            check(shape.release, "shape \(index)")
            for label in shape.size?.problems(line, named: named) ?? [] { found.append("shape \(index) names unknown \(label)") }  // l10n:exempt: recipe diagnostic for tests
            if shape.shape == .morph, (shape.points?.count ?? 0) < 2 || (shape.target?.count ?? 0) < 2 {
                found.append("shape \(index) morph needs points and target")  // l10n:exempt: recipe diagnostic for tests
            }
        }
        for (index, pass) in (passes ?? []).enumerated() {
            check(pass.start, "pass \(index)")
            check(pass.end, "pass \(index)")
            for param in [pass.radius, pass.strength].compactMap({ $0 }) {
                for label in param.problems(line, named: named) { found.append("pass \(index) names unknown \(label)") }  // l10n:exempt: recipe diagnostic for tests
            }
        }
        found += experienceProblems(line)
        for (index, block) in (environment ?? []).enumerated() where block.kind == .accumulate && block.layer == nil {
            found.append("environment \(index) accumulate needs a layer")  // l10n:exempt: recipe diagnostic for tests
        }
        for cue in cues where Self.cueKinds[cue.kind] == nil { found.append("cue \(cue.kind)") }
        for motif in motifs ?? [] where Self.cueKinds[motif.kind] == nil { found.append("motif \(motif.kind)") }
        for haptic in haptics where Self.hapticKinds[haptic.kind] == nil { found.append("haptic \(haptic.kind)") }
        return found
    }
}

extension EffectStage {
    /// Random numbers each recipe particle draws, used or not (see `sample(_:)`).
    package static let drawsPerParticle = 20

    /// One recipe particle's random values, always drawn in this order: x, y, vx, vy, speed, angle, delay, life, size,
    /// trail, spin, flip, sway, swayRate, phase, wave amplitude, wave frequency, radius, spinRate, colour.
    package struct Sample {
        package var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0, speed = 0.0, angle = 0.0, delay = 0.0, life = 0.0, size = 0.0
        package var trail = 0.0, spin = 0.0, flip = 0.0, sway = 0.0, swayRate = 0.0, phase = 0.0, waveAmplitude = 0.0
        package var waveFrequency = 0.0, radius = 0.0, spinRate = 0.0, color = 0
    }

    package mutating func sample(_ layer: EffectRecipe.Layer) -> Sample {
        let zero = EffectRecipe.Span.zero
        var s = Sample()
        s.x = (layer.x ?? zero).at(unit())
        s.y = (layer.y ?? zero).at(unit())
        s.vx = (layer.vx ?? zero).at(unit())
        s.vy = (layer.vy ?? zero).at(unit())
        s.speed = (layer.speed ?? zero).at(unit())
        s.angle = (layer.angle ?? zero).at(unit())
        s.delay = layer.delay.at(unit())
        s.life = layer.life.at(unit())
        s.size = layer.size.at(unit())
        s.trail = (layer.trail ?? zero).at(unit())
        s.spin = (layer.spin ?? zero).at(unit())
        s.flip = (layer.flip ?? zero).at(unit())
        s.sway = (layer.sway ?? zero).at(unit())
        s.swayRate = (layer.swayRate ?? zero).at(unit())
        s.phase = layer.phase.map { $0.at(unit()) } ?? 6.28 * unit()
        let wave = layer.wave ?? [0, 0, 0, 0]
        s.waveAmplitude = EffectRecipe.Span(wave[0], wave[1]).at(unit())
        s.waveFrequency = EffectRecipe.Span(wave[2], wave[3]).at(unit())
        s.radius = (layer.radius ?? zero).at(unit())
        s.spinRate = (layer.spinRate ?? zero).at(unit())
        s.color = Int(random.next() % UInt64(layer.colors.count))
        return s
    }

    /// Play a recipe: backdrop and washes, then each layer's particles, then sound and haptics.
    package mutating func perform(_ recipe: EffectRecipe) {
        script.acousticSpace = EffectRecipe.spaces[recipe.space] ?? .outdoor
        script.glyphs = recipe.glyphs ?? []
        if let backdrop = recipe.backdrop {
            script.backdrop = backdrop.opacity
            script.backdropColor = backdrop.color.color
            script.backdropHoldEnd = backdrop.holdEnd
        }
        for wash in recipe.vignettes ?? [] { vignette(at: wash.t, color: wash.color.color, strength: wash.strength, life: wash.life) }
        for wash in recipe.flashes ?? [] { flash(at: wash.t, color: wash.color.color, strength: wash.strength, life: wash.life) }
        if let timeline = recipe.timeline { script.timeline = timeline.timeline }
        for (index, layer) in recipe.layers.enumerated() {
            let depths = recipe.layerDepths ?? []
            perform(layer: layer, depth: index < depths.count ? depths[index] : nil)
        }
        // Capability modules run after the plain layers, in a fixed order, so adding one never shifts an earlier draw.
        for block in recipe.fields ?? [] { compose(FlowFieldModule.self, block) }
        for block in recipe.shapes ?? [] { compose(ShapeGrowthModule.self, block) }
        for block in recipe.environment ?? [] { compose(EnvironmentModule.self, block) }
        for (index, spec) in (recipe.passes ?? []).enumerated() { pass(spec, index: index) }
        for shake in recipe.shakes ?? [] { self.shake(at: shake.t, amplitude: shake.amplitude, life: shake.life) }
        for cue in recipe.cues {
            guard let kind = EffectRecipe.cueKinds[cue.kind] else { continue }
            self.cue(kind, at: cue.t, intensity: cue.intensity, x: width * cue.x, pitch: cue.pitch ?? 1)
        }
        for motif in recipe.motifs ?? [] {
            guard let kind = EffectRecipe.cueKinds[motif.kind] else { continue }
            let notes = motif.notes.filter { $0.count == 3 }.map { ($0[0], $0[1], $0[2]) }
            self.motif(notes, kind: kind, x: motif.x.map { width * $0 })
        }
        for haptic in recipe.haptics {
            guard let kind = EffectRecipe.hapticKinds[haptic.kind] else { continue }
            self.haptic(kind, at: haptic.t, intensity: haptic.intensity, sharpness: haptic.sharpness ?? 0.5,
                        duration: haptic.duration ?? 0.08)
        }
        performExperience(recipe)
    }

    package mutating func perform(layer: EffectRecipe.Layer, depth: EffectRecipe.Span? = nil) {
        guard let kind = EffectRecipe.kinds[layer.kind] else { return }
        let total = layer.fixed == true ? Int(layer.count) : count(layer.count)
        let at = layer.at.map { CGPoint(x: width * $0[0], y: height * $0[1]) } ?? CGPoint(x: width / 2, y: height / 2)
        // Depth draws come from their own stream (one per depth layer, in order), so they never shift the spatial draws.
        var depthRandom = depth.map { _ in stream(.depth, depthLayers) }
        if depth != nil { depthLayers += 1 }
        var deep: [(depth: Double, index: Int, particle: EffectScript.Particle)] = []
        for index in 0..<total {
            let s = sample(layer)
            var origin: CGPoint
            var velocity: EffectVector
            if layer.at != nil {
                origin = CGPoint(x: at.x + s.x * scale, y: at.y + s.y * scale)
                velocity = EffectVector(dx: cos(s.angle) * s.speed * scale, dy: sin(s.angle) * s.speed * scale)
            } else {
                origin = CGPoint(x: width * s.x, y: height * s.y)
                velocity = EffectVector(dx: s.vx * scale, dy: s.vy * scale)
            }
            var particle = EffectScript.Particle(
                kind: kind, color: layer.colors[s.color].color, origin: origin, velocity: velocity,
                gravity: (layer.gravity ?? 0) * scale, drag: layer.drag ?? 0, delay: s.delay, life: s.life,
                size: s.size * scale, trail: s.trail, twinkle: layer.twinkle ?? false, spin: s.spin, flip: s.flip,
                sway: s.sway * scale, swayRate: s.swayRate, phase: s.phase, beats: layer.beats ?? [],
                bob: (layer.bob ?? 0) * scale, orientToPath: layer.orient ?? false)
            if kind == .glyph, layer.facing == true, velocity.dx != 0 { particle.flip = velocity.dx > 0 ? -1 : 1 }
            if layer.wave != nil {
                particle.motion = .wave(amplitude: s.waveAmplitude * scale, frequency: s.waveFrequency)
                if let glide = layer.glide {
                    let tumbles = (glide.every ?? 0) > 0 && index % (glide.every ?? 1) == 0
                    particle = particle.fallingPlate(flutter: !tumbles, plate: glide.plate == "petal" ? .petal : .leaf)
                }
            }
            if layer.orbit == true {
                particle.origin = at
                particle.velocity = .zero
                particle.motion = .orbital(center: at, startRadius: max(1, s.radius * scale), radialVelocity: s.speed * scale,
                                           angularVelocity: s.spinRate)
            }
            if let spring = layer.spring, spring.to.count == 2 {
                particle.motion = .spring(target: CGPoint(x: width * spring.to[0], y: height * spring.to[1]),
                                          stiffness: spring.stiffness, damping: spring.damping)
            }
            if let homing = layer.homing, homing.to.count == 2 {
                particle.motion = .homing(target: CGPoint(x: width * homing.to[0], y: height * homing.to[1]),
                                          arcHeight: (homing.arcHeight ?? 0) * scale)
            }
            if let bounce = layer.bounce {
                particle.motion = .bounce(floorY: height * bounce.floor, restitution: bounce.restitution)
            }
            if let fig = layer.figureEight {
                let center = fig.center.flatMap { $0.count == 2 ? CGPoint(x: width * $0[0], y: height * $0[1]) : nil } ?? at
                particle.origin = center
                particle.velocity = .zero
                particle.motion = .figureEight(center: center, radiusX: fig.radiusX * scale, radiusY: fig.radiusY * scale, rate: fig.rate)
            }
            if let bezier = layer.bezier, bezier.control1.count == 2, bezier.control2.count == 2, bezier.to.count == 2 {
                particle.motion = .bezier(
                    control1: CGPoint(x: width * bezier.control1[0], y: height * bezier.control1[1]),
                    control2: CGPoint(x: width * bezier.control2[0], y: height * bezier.control2[1]),
                    target: CGPoint(x: width * bezier.to[0], y: height * bezier.to[1])
                )
            }
            if let gust = layer.gust {
                particle.motion = .gust(strength: gust.strength * scale, rate: gust.rate, lag: (gust.lag ?? 0.006) / max(scale, 0.001))
            }
            if kind == .beam {
                particle.velocity = .zero
                particle.phase = s.angle
                particle.size = height * (layer.reach ?? 1)
                if layer.lit == true {
                    script.lights.append(.init(origin: particle.origin, angle: s.angle, spin: s.spin, spread: s.trail,
                                               reach: particle.size, start: s.delay, life: s.life))
                }
            }
            if kind == .stroke, let points = layer.points {
                let path = points.filter { $0.count == 2 }.map { CGPoint(x: width * $0[0], y: height * $0[1]) }
                particle.points = layer.solid == true ? solid(path) : path
                particle.origin = .zero
                particle.velocity = .zero
                particle.trail = layer.segment ?? 0
            }
            if kind == .emblem, let emblem = layer.emblem.flatMap(EffectEmblem.init(rawValue:)) {
                particle.trail = emblem.trail(settled: layer.entrance == "none")
            }
            particle.material = layer.material.flatMap { EffectRecipe.materials[$0] }
            if let span = depth, var random = depthRandom {
                let d = span.at(Double(random.next() >> 11) / Double(UInt64(1) << 53))
                depthRandom = random
                if keepsDepth { particle.planeDepth = d }
                deep.append((d, index, Self.atDepth(particle, d)))
            } else {
                add(particle, to: layer.layer)
            }
        }
        // Far to near, so near particles are drawn in front.
        for item in deep.sorted(by: { ($0.depth, $0.index) < ($1.depth, $1.index) }) { add(item.particle, to: layer.layer) }
    }

    private mutating func add(_ particle: EffectScript.Particle, to layer: String) {
        switch layer {
        case "back": back(particle)
        case "light": light(particle)
        default: front(particle)
        }
    }

    /// A particle seen at depth `d` (0 far … 1 near): size 0.45–1.55×, motion 0.55–1.45×, opacity 0.45–1×.
    package static func atDepth(_ particle: EffectScript.Particle, _ d: Double) -> EffectScript.Particle {
        var p = particle
        let size = 0.45 + 1.1 * d, motion = 0.55 + 0.9 * d
        p.size *= size
        p.velocity = EffectVector(dx: p.velocity.dx * motion, dy: p.velocity.dy * motion)
        p.gravity *= motion
        p.sway *= motion
        p.bob *= motion
        p.color.opacity *= 0.45 + 0.55 * d
        return p
    }
}
