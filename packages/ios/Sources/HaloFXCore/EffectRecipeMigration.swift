import Foundation

/// Schema 4 and the legacy forms ([RECIPE_COMPATIBILITY](docs/recipes/RECIPE_COMPATIBILITY.md)).
///
/// - `migrate` turns a schema 1–3 recipe into schema 4, following the normative mapping table key by key. It refuses
///   (throws) rather than drop anything the legacy interpreter would have used.
/// - `lower` turns a schema 4 recipe into the compiler's input (`EffectRecipe`, which reads the legacy layout). Lowering
///   is the mapping read backwards, plus what schema 4 adds (`timing.start`, `#RRGGBB` colours, named shape variants,
///   the `touch` emitter).
///
/// Both work on `JSONSerialization` values, so a recipe never passes through a lossy intermediate model. The M2 gate
/// (`RecipeMigrationTests`) compiles every shipped recipe directly and through `lower(validate(migrate(…)))` and requires
/// identical plans.
package enum EffectRecipeMigration {
    package struct Failure: Error, Sendable, Equatable, CustomStringConvertible {
        package let path: String
        package let message: String
        package var description: String { "\(path): \(message)" }
    }

    typealias Object = [String: Any]

    // MARK: Legacy → schema 4

    static let legacyTopKeys: Set<String> = [
        "id", "space", "text", "glyphs", "backdrop", "vignettes", "flashes", "shakes", "layers", "cues", "motifs", "haptics",
        "schema", "timeline", "fields", "shapes", "environment", "passes", "name", "version", "category", "summary", "loop",
        "audio", "haptic", "interaction", "variation", "quality", "requires",
    ]

    static let legacyLayerKeys: Set<String> = [
        "spawn", "kind", "layer", "count", "fixed", "colors", "at", "x", "y", "vx", "vy", "speed", "angle", "delay", "life",
        "size", "trail", "spin", "flip", "sway", "swayRate", "gravity", "drag", "twinkle", "beats", "bob", "orient", "facing",
        "material", "wave", "glide", "radius", "spinRate", "phase", "orbit", "spring", "reach", "lit", "points", "segment",
        "solid", "emblem", "entrance",
    ]

    static let modifierKeys = ["trail", "spin", "flip", "sway", "swayRate", "phase", "bob", "twinkle", "beats", "orient", "facing", "depth"]

    /// Where a layer is spawned: on the stage (`point` or `area`), or at the finger (`touch`, interaction layers).
    enum Context { case stage, touch }

    /// A schema 1–3 recipe as schema 4. A recipe that already is schema 4 is returned unchanged.
    package static func migrate(_ legacy: [String: Any]) throws(Failure) -> [String: Any] {
        if legacy["format"] as? String == "halo-fx.recipe" { return legacy }
        let schema = (legacy["schema"] as? NSNumber)?.intValue ?? 1
        guard (1...3).contains(schema) else { throw Failure(path: "/schema", message: "schema \(schema) is not a legacy schema") }
        for key in legacy.keys where !legacyTopKeys.contains(key) {
            throw Failure(path: "/\(key)", message: "unknown legacy key; migrating would drop it")
        }
        guard let id = legacy["id"] as? String else { throw Failure(path: "/id", message: "a legacy recipe needs an id") }

        var meta: Object = ["name": legacy["name"] as? String ?? id, "origin": "migrated"]
        meta["category"] = legacy["category"]
        meta["summary"] = legacy["summary"]
        meta["revision"] = legacy["version"]

        var out: Object = ["format": "halo-fx.recipe", "schema": 4, "id": id, "meta": meta]
        out["requires"] = legacy["requires"]

        var stage: Object = [:]
        stage["space"] = legacy["space"]
        stage["loop"] = legacy["loop"]
        stage["backdrop"] = legacy["backdrop"]
        if !stage.isEmpty { out["stage"] = stage }
        out["timeline"] = legacy["timeline"]

        var visual: Object = [:]
        if let text = legacy["text"] as? String { visual["text"] = ["profile": text] }
        visual["glyphs"] = legacy["glyphs"]
        if let layers = legacy["layers"] as? [Object], !layers.isEmpty {
            visual["layers"] = try layers.enumerated().map { (i, layer) throws(Failure) in try migrate(layer: layer, at: "/layers/\(i)", .stage) }
        }
        if let fields = legacy["fields"] as? [Object] {
            visual["fields"] = try fields.enumerated().map { (i, block) throws(Failure) in try migrate(nested: block, at: "/fields/\(i)") }
        }
        visual["shapes"] = legacy["shapes"]
        if let environment = legacy["environment"] as? [Object] {
            visual["environment"] = try environment.enumerated().map { (i, block) throws(Failure) in
                try migrate(nested: block, at: "/environment/\(i)")
            }
        }
        if let passes = legacy["passes"] as? [Object] {
            visual["passes"] = passes.map { pass in
                var pass = pass
                pass["kind"] = pass.removeValue(forKey: "pass")
                return pass
            }
        }
        var washes: Object = [:]
        washes["vignettes"] = nonEmpty(legacy["vignettes"])
        washes["flashes"] = nonEmpty(legacy["flashes"])
        washes["shakes"] = nonEmpty(legacy["shakes"])
        if !washes.isEmpty { visual["washes"] = washes }
        out["visual"] = visual

        var audio: Object = [:]
        if let legacyAudio = legacy["audio"] as? Object {
            audio["gain"] = legacyAudio["gain"]
            audio["tracks"] = legacyAudio["tracks"]
        }
        if let cues = legacy["cues"] as? [Object], !cues.isEmpty {
            audio["cues"] = cues.map { cue in renamed(cue, "kind", to: "sound") }
        }
        if let motifs = legacy["motifs"] as? [Object], !motifs.isEmpty {
            audio["motifs"] = motifs.map { motif in renamed(motif, "kind", to: "sound") }
        }
        if !audio.isEmpty { out["audio"] = audio }

        var haptics: Object = [:]
        if let legacyHaptic = legacy["haptic"] as? Object {
            haptics["gain"] = legacyHaptic["gain"]
            haptics["tracks"] = legacyHaptic["tracks"]
        }
        haptics["beats"] = nonEmpty(legacy["haptics"])
        if !haptics.isEmpty { out["haptics"] = haptics }

        if let interaction = legacy["interaction"] as? [Object] {
            out["interaction"] = try interaction.enumerated().map { (i, rule) throws(Failure) in
                var rule = rule
                if let layer = rule["layer"] as? Object { rule["layer"] = try migrate(layer: layer, at: "/interaction/\(i)/layer", .touch) }
                return rule
            }
        }
        out["variation"] = legacy["variation"]
        out["quality"] = legacy["quality"]
        return out
    }

    /// A module block whose `layer` is a legacy layer.
    static func migrate(nested block: Object, at path: String) throws(Failure) -> Object {
        var block = block
        if let layer = block["layer"] as? Object { block["layer"] = try migrate(layer: layer, at: path + "/layer", .stage) }
        return block
    }

    static func migrate(layer legacy: Object, at path: String, _ context: Context) throws(Failure) -> Object {
        for key in legacy.keys where !legacyLayerKeys.contains(key) {
            throw Failure(path: "\(path)/\(key)", message: "unknown legacy layer key; migrating would drop it")
        }
        guard let kind = legacy["kind"] as? String else { throw Failure(path: path + "/kind", message: "a layer needs a kind") }
        var layer: Object = [:]
        if kind == "emblem", let emblem = legacy["emblem"] as? String { layer["shape"] = "emblem.\(emblem)" } else { layer["shape"] = kind }
        layer["layer"] = legacy["layer"]
        layer["count"] = legacy["count"]
        layer["fixedCount"] = legacy["fixed"]
        layer["colors"] = legacy["colors"]
        layer["material"] = legacy["material"]
        layer["entrance"] = legacy["entrance"]

        switch context {
        case .touch:
            // The interaction sets `at` to the finger; `x` and `y` are offsets from it.
            var emitter: Object = ["type": "touch"]
            emitter["offsetX"] = legacy["x"]
            emitter["offsetY"] = legacy["y"]
            layer["emitter"] = emitter
        case .stage:
            if let at = legacy["at"] {
                var emitter: Object = ["type": "point", "at": at]
                emitter["offsetX"] = legacy["x"]
                emitter["offsetY"] = legacy["y"]
                layer["emitter"] = emitter
            } else {
                layer["emitter"] = ["type": "area", "x": legacy["x"] ?? 0, "y": legacy["y"] ?? 0] as Object
            }
        }
        // Every velocity span is kept: each is drawn whatever the emitter, and `speed` and `angle` also drive orbits and beams.
        var velocity: Object = [:]
        velocity["x"] = legacy["vx"]
        velocity["y"] = legacy["vy"]
        velocity["speed"] = legacy["speed"]
        velocity["angle"] = legacy["angle"]
        if !velocity.isEmpty { layer["velocity"] = velocity }

        layer["timing"] = ["delay": legacy["delay"] as Any, "life": legacy["life"] as Any] as Object
        layer["size"] = legacy["size"]
        var forces: Object = [:]
        forces["gravity"] = legacy["gravity"]
        forces["drag"] = legacy["drag"]
        if !forces.isEmpty { layer["forces"] = forces }

        // One motion: the legacy interpreter applies wave, then orbit, then spring, each replacing the last, but orbit also
        // moves the particle and a glide reshapes it, so a combination cannot be written as one schema 4 motion.
        let orbit = legacy["orbit"] as? Bool == true
        let motions = [legacy["wave"] != nil, orbit, legacy["spring"] != nil].filter { $0 }.count
        guard motions <= 1 else { throw Failure(path: path, message: "a layer with more than one of wave, orbit and spring has no schema 4 form") }
        if let spring = legacy["spring"] {
            var motion = spring as? Object ?? [:]
            motion["type"] = "spring"
            layer["motion"] = motion
        } else if orbit {
            var motion: Object = ["type": "orbit", "radius": legacy["radius"] ?? 0]
            motion["spinRate"] = legacy["spinRate"]
            layer["motion"] = motion
        } else if let wave = legacy["wave"] {
            guard let values = wave as? [NSNumber], values.count == 4 else {
                throw Failure(path: path + "/wave", message: "a wave is [amplitude low, amplitude high, frequency low, frequency high]")
            }
            var motion: Object = ["type": "wave", "amplitude": [values[0], values[1]], "frequency": [values[2], values[3]]]
            motion["glide"] = legacy["glide"]
            layer["motion"] = motion
        }

        var modifiers: Object = [:]
        for key in modifierKeys { modifiers[key] = legacy[key] }
        if !modifiers.isEmpty { layer["modifiers"] = modifiers }
        var beam: Object = [:]
        beam["reach"] = legacy["reach"]
        beam["lit"] = legacy["lit"]
        if !beam.isEmpty { layer["beam"] = beam }
        if let points = legacy["points"] {
            var stroke: Object = ["points": points]
            stroke["segment"] = legacy["segment"]
            stroke["solid"] = legacy["solid"]
            layer["stroke"] = stroke
        }
        return layer
    }

    static func nonEmpty(_ value: Any?) -> Any? {
        guard let array = value as? [Any] else { return value }
        return array.isEmpty ? nil : array
    }

    static func renamed(_ object: Object, _ from: String, to: String) -> Object {
        var object = object
        object[to] = object.removeValue(forKey: from)
        return object
    }

    // MARK: Schema 4 → compiler input

    /// A structurally valid schema 4 recipe as the compiler's input layout.
    package static func lower(_ recipe: [String: Any]) throws(Failure) -> [String: Any] {
        guard let id = recipe["id"] as? String else { throw Failure(path: "/id", message: "a recipe needs an id") }
        let meta = recipe["meta"] as? Object ?? [:]
        let stage = recipe["stage"] as? Object ?? [:]
        let visual = recipe["visual"] as? Object ?? [:]
        let audio = recipe["audio"] as? Object ?? [:]
        let haptics = recipe["haptics"] as? Object ?? [:]
        let washes = visual["washes"] as? Object ?? [:]

        var out: Object = ["id": id, "schema": 3]
        out["name"] = meta["name"]
        out["version"] = meta["revision"]
        out["category"] = meta["category"]
        out["summary"] = meta["summary"]
        // An absent space plays `outdoor`, as an unknown one always has.
        out["space"] = stage["space"] ?? "outdoor"
        out["loop"] = stage["loop"]
        out["backdrop"] = stage["backdrop"].map(colors)
        out["text"] = (visual["text"] as? Object)?["profile"] ?? ""
        out["glyphs"] = visual["glyphs"]
        out["timeline"] = recipe["timeline"]
        let timeline = recipe["timeline"] as? Object ?? [:]
        out["layers"] = try (visual["layers"] as? [Object] ?? []).enumerated().map { (i, layer) throws(Failure) in
            try lower(layer: layer, at: "/visual/layers/\(i)", timeline: timeline)
        }
        out["fields"] = try (visual["fields"] as? [Object])?.enumerated().map { (i, block) throws(Failure) in
            try lower(nested: block, at: "/visual/fields/\(i)", timeline: timeline)
        }
        out["shapes"] = (visual["shapes"] as? [Object])?.map(colors)
        out["environment"] = try (visual["environment"] as? [Object])?.enumerated().map { (i, block) throws(Failure) in
            try lower(nested: block, at: "/visual/environment/\(i)", timeline: timeline)
        }
        out["passes"] = (visual["passes"] as? [Object])?.map { renamed(colors($0) as? Object ?? $0, "kind", to: "pass") }
        out["vignettes"] = (washes["vignettes"] as? [Any])?.map(colors)
        out["flashes"] = (washes["flashes"] as? [Any])?.map(colors)
        out["shakes"] = washes["shakes"]

        out["cues"] = (audio["cues"] as? [Object] ?? []).map { cue -> Object in
            var cue = renamed(cue, "sound", to: "kind")
            if cue["x"] == nil { cue["x"] = 0.5 }  // schema 4 makes the pan optional: centre
            return cue
        }
        out["motifs"] = (audio["motifs"] as? [Object])?.map { renamed($0, "sound", to: "kind") }
        if audio["gain"] != nil || audio["tracks"] != nil {
            var spec: Object = [:]
            spec["gain"] = audio["gain"]
            spec["tracks"] = audio["tracks"]
            out["audio"] = spec
        }
        out["haptics"] = haptics["beats"] ?? [Any]()
        if haptics["gain"] != nil || haptics["tracks"] != nil {
            var spec: Object = [:]
            spec["gain"] = haptics["gain"]
            spec["tracks"] = haptics["tracks"]
            out["haptic"] = spec
        }
        out["interaction"] = try (recipe["interaction"] as? [Object])?.enumerated().map { (i, rule) throws(Failure) in
            var rule = rule
            if let layer = rule["layer"] as? Object { rule["layer"] = try lower(layer: layer, at: "/interaction/\(i)/layer", timeline: timeline) }
            return rule
        }
        out["variation"] = recipe["variation"]
        out["quality"] = recipe["quality"]
        if let requires = recipe["requires"] as? Object {
            var kept: Object = [:]
            kept["audio"] = requires["audio"]
            kept["haptics"] = requires["haptics"]
            if !kept.isEmpty { out["requires"] = kept }
        }
        return out
    }

    static func lower(nested block: Object, at path: String, timeline: Object) throws(Failure) -> Object {
        var block = colors(block) as? Object ?? block
        if let layer = block["layer"] as? Object { block["layer"] = try lower(layer: layer, at: path + "/layer", timeline: timeline) }
        return block
    }

    static func lower(layer: Object, at path: String, timeline: Object) throws(Failure) -> Object {
        var out: Object = [:]
        let shape = (layer["shape"] as? String) ?? ""
        let parts = shape.split(separator: ".", maxSplits: 1).map(String.init)
        let kind = parts.first ?? ""
        out["kind"] = kind
        let modifiers = layer["modifiers"] as? Object ?? [:]
        if parts.count == 2 {
            let variant = parts[1]
            if kind == "emblem" {
                out["emblem"] = variant
            } else if let trail = EffectShapeVariants.legacyTrail(kind: kind, variant: variant) {
                guard modifiers["trail"] == nil else {
                    throw Failure(path: path + "/modifiers/trail", message: "a named variant (\(shape)) sets the sub-shape; drop `trail`")
                }
                out["trail"] = trail
            } else {
                throw Failure(path: path + "/shape", message: "no variant \(variant) of \(kind)")
            }
        }
        out["layer"] = layer["layer"]
        out["count"] = layer["count"]
        out["fixed"] = layer["fixedCount"]
        out["colors"] = (layer["colors"] as? [Any])?.map(color)
        out["material"] = layer["material"]
        out["entrance"] = layer["entrance"]

        let emitter = layer["emitter"] as? Object ?? [:]
        switch emitter["type"] as? String {
        case "area":
            out["x"] = emitter["x"]
            out["y"] = emitter["y"]
        case "point":
            out["at"] = emitter["at"]
            out["x"] = emitter["offsetX"]
            out["y"] = emitter["offsetY"]
        case "touch":
            out["x"] = emitter["offsetX"]
            out["y"] = emitter["offsetY"]
        default:
            throw Failure(path: path + "/emitter", message: "unknown emitter")
        }
        let velocity = layer["velocity"] as? Object ?? [:]
        out["vx"] = velocity["x"]
        out["vy"] = velocity["y"]
        out["speed"] = velocity["speed"]
        out["angle"] = velocity["angle"]

        let timing = layer["timing"] as? Object ?? [:]
        out["delay"] = timing["delay"]
        out["life"] = timing["life"]
        if let start = timing["start"] {
            // `timing.start` shifts the whole delay range: resolved here against the timeline, so the plan type (and with
            // it every legacy plan) is unchanged.
            guard let offset = resolve(start, in: timeline) else {
                throw Failure(path: path + "/timing/start", message: "names a label the timeline does not define")
            }
            switch timing["delay"] {
            case let pair as [NSNumber] where pair.count == 2: out["delay"] = [pair[0].doubleValue + offset, pair[1].doubleValue + offset]
            case let single as NSNumber: out["delay"] = single.doubleValue + offset
            default: out["delay"] = offset
            }
        }
        out["size"] = layer["size"]
        let forces = layer["forces"] as? Object ?? [:]
        out["gravity"] = forces["gravity"]
        out["drag"] = forces["drag"]

        if let motion = layer["motion"] as? Object {
            switch motion["type"] as? String {
            case "spring":
                var spring = motion
                spring.removeValue(forKey: "type")
                out["spring"] = spring
            case "orbit":
                out["orbit"] = true
                out["radius"] = motion["radius"]
                out["spinRate"] = motion["spinRate"]
            case "wave":
                let amplitude = motion["amplitude"] as? [Any] ?? []
                let frequency = motion["frequency"] as? [Any] ?? []
                out["wave"] = amplitude + frequency
                out["glide"] = motion["glide"]
            case "homing":
                var homing = motion
                homing.removeValue(forKey: "type")
                out["homing"] = homing
            case "bounce":
                var bounce = motion
                bounce.removeValue(forKey: "type")
                out["bounce"] = bounce
            case "figureEight":
                var fig = motion
                fig.removeValue(forKey: "type")
                out["figureEight"] = fig
            case "bezier":
                var bezier = motion
                bezier.removeValue(forKey: "type")
                out["bezier"] = bezier
            case "gust":
                var gust = motion
                gust.removeValue(forKey: "type")
                out["gust"] = gust
            default:
                break  // ballistic
            }
        }
        for (key, value) in modifiers where out[key] == nil { out[key] = value }
        if let beam = layer["beam"] as? Object {
            out["reach"] = beam["reach"]
            out["lit"] = beam["lit"]
        }
        if let stroke = layer["stroke"] as? Object {
            out["points"] = stroke["points"]
            out["segment"] = stroke["segment"]
            out["solid"] = stroke["solid"]
        }
        return out
    }

    /// Seconds for a schema 4 time reference (`EffectTimeline.resolve`): a number, `{at, offset}` (a beat, else an act's
    /// start) or `{act, u}`. Nil for a label the timeline does not define.
    static func resolve(_ ref: Any, in timeline: Object) -> Double? {
        if let seconds = ref as? NSNumber { return seconds.doubleValue }
        guard let ref = ref as? Object else { return nil }
        let beats = timeline["beats"] as? [Object] ?? []
        let acts = timeline["acts"] as? [Object] ?? []
        func act(_ id: String) -> Object? { acts.first { $0["id"] as? String == id } }
        func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? 0 }
        if let label = ref["at"] as? String {
            let base = beats.first { $0["id"] as? String == label }.map { number($0["t"]) } ?? act(label).map { number($0["start"]) }
            return base.map { $0 + number(ref["offset"]) }
        }
        if let label = ref["act"] as? String, let act = act(label) {
            let start = number(act["start"]), end = number(act["end"])
            return start + (end - start) * number(ref["u"])
        }
        return nil
    }

    /// `#RRGGBB(AA)` as `[r, g, b(, a)]`; arrays pass through.
    static func color(_ value: Any) -> Any {
        guard let text = value as? String, text.hasPrefix("#"), let bits = UInt64(text.dropFirst(), radix: 16) else { return value }
        let digits = text.count - 1
        let channels = digits == 8 ? 4 : 3
        return (0..<channels).map { index -> Double in
            let shift = UInt64((channels - 1 - index) * 8)
            return Double((bits >> shift) & 0xFF) / 255
        }
    }

    /// `color` and `colors` values anywhere in a block, converted by `color(_:)`.
    static func colors(_ value: Any) -> Any {
        guard var object = value as? Object else { return value }
        if let single = object["color"] { object["color"] = color(single) }
        if let many = object["colors"] as? [Any] { object["colors"] = many.map(color) }
        return object
    }
}
