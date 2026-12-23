#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Foundation-only JSON parser for Schema 5 (`halo-emoji.recipe`) documents (ADR-0030, Phase 6).
/// Parses the full Schema 5 surface including `stage`, `timeline`, `characters`, `expressions`, `actions`, `fx`,
/// `visual` (`layers` + `depth`, `fields`, `shapes`, `environment`, `passes`, `washes`, `text`), `audio`, `haptics`,
/// `variation`, `interaction`, and `quality.poster` into `EffectRecipeV5`.
extension EffectRecipeV5 {
    package static func parse(json rawJSON: [String: Any]) -> EffectRecipeV5 {
        let json = expandTemplates(in: rawJSON)
        let id = json["id"] as? String ?? "untitled"
        let stageDict = json["stage"] as? [String: Any]
        let stageSpace = stageDict?["space"] as? String
        let stageBackdrop = parseBackdrop(stageDict?["backdrop"])
        let stageCamera = parseCamera(stageDict?["camera"])
        let timelineDict = json["timeline"] as? [String: Any] ?? [:]
        let timeline: EffectTimelineSpec? = decodeJSON(json["timeline"])
        let characters = (json["characters"] as? [[String: Any]] ?? []).compactMap(parseCharacter)
        let expressions = (json["expressions"] as? [[String: Any]] ?? []).compactMap(parseExpression)
        let actions = (json["actions"] as? [[String: Any]] ?? []).compactMap(parseAction)
        let fx = (json["fx"] as? [[String: Any]] ?? []).compactMap(parseFX)
        let visualDict = json["visual"] as? [String: Any]
        let parsedLayers = parseVisualLayers(visualDict, timeline: timelineDict)
        let fields = parseNested(visualDict?["fields"], at: "/visual/fields", timeline: timelineDict, as: FlowFieldModule.Block.self)
        let visualForceFields = parseVisualForceFields(visualDict)
        let visualShapes = parseVisualShapes(visualDict)
        let environment = parseNested(visualDict?["environment"], at: "/visual/environment", timeline: timelineDict, as: EnvironmentModule.Block.self)
        let visualPasses = parseVisualPasses(visualDict)
        let visualLights = parseVisualLights(visualDict)
        let visualWashes = parseVisualWashes(visualDict?["washes"] as? [String: Any])
        let visualText = parseVisualText(visualDict?["text"] as? [String: Any])
        let variation: EffectRecipe.VariationSpec? = decodeJSON(json["variation"])
        let audioCues = parseAudio(json["audio"] as? [String: Any], defaults: variation)
        let hapticEvents = parseHaptics(json["haptics"] as? [String: Any], defaults: variation)
        let interaction = parseInteraction(json["interaction"], timeline: timelineDict)
        var recipe = EffectRecipeV5(
            id: id,
            stageSpace: stageSpace,
            stageBackdrop: stageBackdrop,
            stageCamera: stageCamera,
            timeline: timeline,
            characters: characters,
            expressions: expressions,
            actions: actions,
            fx: fx,
            visualLayers: parsedLayers.layers,
            visualLayerDepths: parsedLayers.depths,
            visualLayerEventStarts: parsedLayers.eventStarts,
            visualLayerExtras: parsedLayers.extras,
            visualFields: fields.blocks,
            visualForceFields: visualForceFields,
            visualShapes: visualShapes.map(\.block),
            visualEnvironment: environment.blocks,
            visualPasses: visualPasses.map(\.spec),
            visualLights: visualLights,
            visualWashes: visualWashes,
            visualText: visualText,
            audioCues: audioCues,
            hapticEvents: hapticEvents,
            variation: variation,
            interaction: interaction.rules,
            poster: ((json["quality"] as? [String: Any])?["poster"]).map(timeRef)
        )
        let graph = EventGraph(json)
        recipe.observedEvents = graph.observed
        recipe.parseProblems = templateProblems(in: rawJSON, expanded: json) + graph.problems + ruleProblems(in: json, source: rawJSON, events: graph.events)
        recipe.visualShapeAnchors = visualShapes.map(\.anchors)
        recipe.visualPassAnchors = visualPasses.map(\.anchors)
        recipe.scene = parseScene(json)
        recipe.visualFieldHosts = fields.hosts
        recipe.visualEnvironmentHosts = environment.hosts
        recipe.interactionExtras = interaction.extras
        recipe.mix = ExperienceDefaults(soundGain: num((json["audio"] as? [String: Any])?["gain"]) ?? 1,
                                        hapticGain: num((json["haptics"] as? [String: Any])?["gain"]) ?? 1)
        recipe.parseProblems += fields.problems + environment.problems
        for (key, param) in stageCamera?.params ?? [] where param == nil && (stageDict?["camera"] as? [String: Any])?[key] != nil {
            recipe.parseProblems.append("/stage/camera/\(key): cannot be read")
        }
        recipe.visualGlyphs = visualDict?["glyphs"] as? [String] ?? []
        // Every visual block must survive parsing: one that cannot be read would leave part of the show missing.
        func expect(_ path: String, _ parsed: Int) {
            let raw = path.split(separator: "/").reduce(json as Any?) { ($0 as? [String: Any])?[String($1)] } as? [Any] ?? []
            // A rule that names the entry has already said why.
            if raw.count != parsed, !recipe.parseProblems.contains(where: { $0.hasPrefix("\(path)/") }) { recipe.parseProblems.append("\(path): \(raw.count - parsed) of \(raw.count) entries cannot be read") }
        }
        expect("/fx", fx.count)
        expect("/visual/layers", parsedLayers.layers.count)
        expect("/visual/fields", fields.blocks.count)
        expect("/visual/forceFields", visualForceFields.count)
        expect("/visual/shapes", visualShapes.count)
        expect("/visual/environment", environment.blocks.count)
        expect("/visual/passes", visualPasses.count)
        expect("/visual/lights", visualLights.count)
        expect("/visual/colliders", recipe.scene.colliders.count)
        expect("/visual/masks", recipe.scene.masks.count)
        expect("/visual/liquids", recipe.scene.liquids.count)
        expect("/visual/chains", recipe.scene.chains.count)
        expect("/visual/washes/vignettes", visualWashes?.vignettes.count ?? 0)
        expect("/visual/washes/flashes", visualWashes?.flashes.count ?? 0)
        expect("/visual/washes/shakes", visualWashes?.shakes.count ?? 0)
        expect("/interaction", interaction.rules.count)
        return recipe
    }

    static func decodeJSON<T: Decodable>(_ raw: Any?) -> T? {
        guard let raw,
              JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw)
        else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func parseBackdrop(_ raw: Any?) -> EffectRecipe.Backdrop? {
        guard let raw else { return nil }
        return decodeJSON(EffectRecipeMigration.colors(raw))
    }

    private static func parseCamera(_ raw: Any?) -> CameraSpec? {
        guard let d = raw as? [String: Any], !d.isEmpty else { return nil }
        func param(_ key: String) -> EffectParam? {
            decodeJSON(d[key]) ?? num(d[key]).map { .number($0) }
        }
        return CameraSpec(
            zoom: param("zoom"),
            panX: param("panX"),
            panY: param("panY"),
            roll: param("roll"),
            chromaticAberration: param("chromaticAberration"),
            depth: param("depth")
        )
    }

    private static func parseVisualWashes(_ d: [String: Any]?) -> WashesSpec? {
        guard let d, !d.isEmpty else { return nil }
        func parseWash(_ raw: [String: Any]) -> WashSpec? {
            guard raw["t"] != nil,
                  let color = parseColor(raw["color"]),
                  let strength = num(raw["strength"]),
                  let life = num(raw["life"]) else { return nil }
            return WashSpec(t: timeRef(raw["t"]), color: color, strength: strength, life: life)
        }
        func parseShake(_ raw: [String: Any]) -> ShakeSpec? {
            guard raw["t"] != nil,
                  let amplitude = num(raw["amplitude"]),
                  let life = num(raw["life"]) else { return nil }
            return ShakeSpec(t: timeRef(raw["t"]), amplitude: amplitude, life: life)
        }
        let vignettes = (d["vignettes"] as? [[String: Any]] ?? []).compactMap(parseWash)
        let flashes = (d["flashes"] as? [[String: Any]] ?? []).compactMap(parseWash)
        let shakes = (d["shakes"] as? [[String: Any]] ?? []).compactMap(parseShake)
        if vignettes.isEmpty && flashes.isEmpty && shakes.isEmpty { return nil }
        return WashesSpec(vignettes: vignettes, flashes: flashes, shakes: shakes)
    }

    private static func parseVisualText(_ d: [String: Any]?) -> TextSpec? {
        guard let d, !d.isEmpty else { return nil }
        let colors = (d["colors"] as? [Any])?.compactMap(parseColor)
        return TextSpec(
            profile: d["profile"] as? String,
            shape: (d["shape"] as? String).flatMap(EffectTextFormation.Shape.init(rawValue:)),
            spawn: (d["spawn"] as? String).flatMap(EffectTextFormation.Spawn.init(rawValue:)),
            hold: (d["hold"] as? String).flatMap(EffectTextFormation.Hold.init(rawValue:)),
            disperse: (d["disperse"] as? String).flatMap(EffectTextFormation.Disperse.init(rawValue:)),
            colors: (colors?.isEmpty == false) ? colors : nil,
            additive: d["additive"] as? Bool,
            minBackdrop: num(d["minBackdrop"]),
            backdropColor: parseColor(d["backdropColor"]),
            position: d["position"] as? String,
            anchorY: num(d["anchorY"]),
            delay: num(d["delay"])
        )
    }

    private static func parseVisualLayers(
        _ visual: [String: Any]?,
        timeline: [String: Any]
    ) -> (layers: [EffectRecipe.Layer], depths: [EffectRecipe.Span?]?, eventStarts: [RecipeTimeRef?], extras: [LayerExtrasSpec]) {
        guard let rawLayers = visual?["layers"] as? [[String: Any]], !rawLayers.isEmpty else { return ([], nil, [], []) }
        let decoder = JSONDecoder()
        var out: [EffectRecipe.Layer] = []
        var depths: [EffectRecipe.Span?] = []
        var hasDepth = false
        var eventStarts: [RecipeTimeRef?] = []
        var extras: [LayerExtrasSpec] = []
        for (index, rawOrig) in rawLayers.enumerated() {
            var raw = rawOrig
            let eventStart = takeEventStart(&raw)
            var layerExtra = parseLayerExtras(raw)
            layerExtra.anchors = takeAnchors(&raw)
            raw.removeValue(forKey: "curves")
            raw.removeValue(forKey: "stretch")
            raw.removeValue(forKey: "forceField")
            raw.removeValue(forKey: "subEmitters")
            raw.removeValue(forKey: "glyphs")
            raw.removeValue(forKey: "mask")
            raw.removeValue(forKey: "collides")
            guard let lowered = try? EffectRecipeMigration.lower(layer: raw, at: "/visual/layers/\(index)", timeline: timeline),
                  let data = try? JSONSerialization.data(withJSONObject: lowered),
                  let layer = try? decoder.decode(EffectRecipe.Layer.self, from: data)
            else { continue }
            var depthSpan: EffectRecipe.Span?
            if let rawDepth = lowered["depth"],
               let depthData = try? JSONSerialization.data(withJSONObject: rawDepth, options: .fragmentsAllowed) {
                depthSpan = try? decoder.decode(EffectRecipe.Span.self, from: depthData)
                if depthSpan != nil { hasDepth = true }
            }
            out.append(layer)
            depths.append(depthSpan)
            eventStarts.append(eventStart)
            extras.append(layerExtra)
        }
        return (out, hasDepth ? depths : nil, eventStarts, extras)
    }

    static func parseSpan(_ raw: Any?, default fallback: EffectRecipe.Span) -> EffectRecipe.Span {
        if let v = num(raw) { return EffectRecipe.Span(v, v) }
        if let arr = raw as? [Any], arr.count == 2, let lo = num(arr[0]), let hi = num(arr[1]) {
            return EffectRecipe.Span(lo, hi)
        }
        return fallback
    }

    private static func parseLayerExtras(_ raw: [String: Any]) -> LayerExtrasSpec {
        var extra = LayerExtrasSpec()
        if let s = num(raw["stretch"]) { extra.stretch = max(0, min(8, s)) }
        extra.forceField = raw["forceField"] as? String
        extra.glyphs = raw["glyphs"] as? [String] ?? []
        extra.curves = parseCurves(raw["curves"])
        extra.subEmitters = parseSubEmitters(raw["subEmitters"])
        extra.mask = raw["mask"] as? String
        extra.collides = raw["collides"] as? [String] ?? []
        return extra
    }

    private static func parseCurves(_ raw: Any?) -> LayerCurvesSpec? {
        guard let cDict = raw as? [String: Any] else { return nil }
        var curves = LayerCurvesSpec()
        func parseNumCurve(_ key: String) -> [EffectScript.Particle.CurveKey] {
            (cDict[key] as? [[Any]] ?? []).compactMap { pair in
                guard pair.count == 2, let x = num(pair[0]), let y = num(pair[1]) else { return nil }
                return EffectScript.Particle.CurveKey(t: x, value: y)
            }.sorted { $0.t < $1.t }
        }
        curves.sizeOverLife = parseNumCurve("sizeOverLife")
        curves.opacityOverLife = parseNumCurve("opacityOverLife")
        curves.emissionRate = parseNumCurve("emissionRate")
        curves.colorOverLife = (cDict["colorOverLife"] as? [[Any]] ?? []).compactMap { pair in
            guard pair.count == 2, let t = num(pair[0]), let col = parseColor(pair[1]) else { return nil }
            return EffectScript.Particle.ColorKey(t: t, color: col)
        }.sorted { $0.t < $1.t }
        return curves
    }

    private static func parseSubEmitters(_ raw: Any?) -> [SubEmitterSpec] {
        (raw as? [[String: Any]] ?? []).compactMap { d in
            guard let trigStr = d["trigger"] as? String,
                  let trigger = SubEmitterSpec.Trigger(rawValue: trigStr),
                  let shape = d["shape"] as? String,
                  let count = (d["count"] as? NSNumber)?.intValue else { return nil }
            let colors = (d["colors"] as? [Any] ?? []).compactMap(parseColor)
            var sub = SubEmitterSpec(
                trigger: trigger,
                interval: num(d["interval"]) ?? 0.12,
                count: max(1, min(32, count)),
                shape: shape,
                layer: d["layer"] as? String,
                colors: colors,
                speed: parseSpan(d["speed"], default: EffectRecipe.Span(60, 160)),
                angle: parseSpan(d["angle"], default: EffectRecipe.Span(0, .pi * 2)),
                life: parseSpan(d["life"], default: EffectRecipe.Span(0.25, 0.55)),
                size: parseSpan(d["size"], default: EffectRecipe.Span(2.5, 5.0)),
                gravity: num(d["gravity"]) ?? 200,
                drag: num(d["drag"]) ?? 1.4,
                trail: parseSpan(d["trail"], default: EffectRecipe.Span(0.06, 0.10)),
                material: d["material"] as? String,
                stretch: num(d["stretch"]) ?? 0
            )
            sub.curves = parseCurves(d["curves"])
            sub.glyphs = d["glyphs"] as? [String] ?? []
            sub.forceField = d["forceField"] as? String
            sub.subEmitters = parseSubEmitters(d["subEmitters"])
            sub.collides = d["collides"] as? [String] ?? []
            return sub
        }
    }

    private static func parseVisualLights(_ visual: [String: Any]?) -> [PointLightSpec] {
        guard let rawLights = visual?["lights"] as? [[String: Any]], !rawLights.isEmpty else { return [] }
        return rawLights.compactMap { d in
            guard let at = anchor(d["at"]),
                  let color = parseColor(d["color"]),
                  let intensity: EffectParam = decodeJSON(d["intensity"]) ?? num(d["intensity"]).map({ .number($0) }),
                  let radius: EffectParam = decodeJSON(d["radius"]) ?? num(d["radius"]).map({ .number($0) })
            else { return nil }
            return PointLightSpec(
                id: d["id"] as? String,
                at: at,
                color: color,
                intensity: intensity,
                radius: radius,
                start: timeRef(d["start"]),
                end: d["end"].map(timeRef),
                falloff: num(d["falloff"]) ?? 1.6,
                rim: num(d["rim"]) ?? 0.65,
                casts: d["casts"] as? Bool ?? false
            )
        }
    }

    private static func parseVisualForceFields(_ visual: [String: Any]?) -> [SceneForceFieldSpec] {
        guard let rawFields = visual?["forceFields"] as? [[String: Any]], !rawFields.isEmpty else { return [] }
        return rawFields.compactMap { d in
            guard let id = d["id"] as? String else { return nil }
            // A field that cannot be read is left out, and `problems` then refuses the recipe: never an empty field in its place.
            guard let forces: FlowFieldModule.Forces = decodeJSON(d) else { return nil }
            let strength: EffectParam? = decodeJSON(d["strength"]) ?? num(d["strength"]).map({ .number($0) })
            return SceneForceFieldSpec(id: id, anchor: anchor(d["anchor"]), strength: strength, forces: forces)
        }
    }

    /// The blocks of `visual.fields` or `visual.environment`, what each block's own layer asks for beyond a plain one, and what
    /// it asks for that a layer carried by a module cannot have.
    private static func parseNested<Block: Decodable>(
        _ raw: Any?, at path: String, timeline: [String: Any], as _: Block.Type
    ) -> (blocks: [Block], hosts: [NestedLayerSpec], problems: [String]) {
        var blocks: [Block] = [], hosts: [NestedLayerSpec] = [], problems: [String] = []
        for (index, rawBlock) in (raw as? [[String: Any]] ?? []).enumerated() {
            var block = rawBlock, host = NestedLayerSpec()
            if var layer = block["layer"] as? [String: Any] {
                let here = "\(path)/\(index)/layer"
                host.extras = parseLayerExtras(layer)
                host.extras.anchors = takeAnchors(&layer)
                host.start = takeEventStart(&layer)
                // The module bakes the path, so a second source of motion would have no effect (S5).
                if let motion = (layer["motion"] as? [String: Any])?["type"] as? String, motion != "ballistic" {
                    problems.append("\(here)/motion: these particles are carried by the block, so `\(motion)` cannot move them (S5)")
                }
                if layer["forceField"] != nil {
                    problems.append("\(here)/forceField: these particles are carried by the block's own forces (S5)")
                }
                if path == "/visual/fields", let shape = layer["shape"] as? String, ["stroke", "beam", "bolt"].contains(shape) {
                    problems.append("\(path)/\(index): a field cannot carry `\(shape)` (S5)")
                }
                block["layer"] = layer
            }
            guard let lowered = try? EffectRecipeMigration.lower(nested: block, at: "\(path)/\(index)", timeline: timeline),
                  let parsed: Block = decodeJSON(lowered) else { continue }
            blocks.append(parsed)
            hosts.append(host)
        }
        return (blocks, hosts, problems)
    }

    /// Removes `timing.start` from `layer` when it names an event, which is only known once the actions are timed.
    private static func takeEventStart(_ layer: inout [String: Any]) -> RecipeTimeRef? {
        guard var timing = layer["timing"] as? [String: Any], let start = timing["start"] as? [String: Any], start["on"] is String else { return nil }
        timing.removeValue(forKey: "start")
        layer["timing"] = timing
        return timeRef(start)
    }

    private static func parseVisualShapes(_ visual: [String: Any]?) -> [(block: ShapeGrowthModule.Block, anchors: SceneAnchorSpec)] {
        (visual?["shapes"] as? [[String: Any]] ?? []).compactMap { raw in
            var raw = raw
            let anchors = takeSceneAnchors(&raw)
            let block: ShapeGrowthModule.Block? = decodeJSON(EffectRecipeMigration.colors(raw))
            return block.map { ($0, anchors) }
        }
    }

    private static func parseVisualPasses(_ visual: [String: Any]?) -> [(spec: EffectPassSpec, anchors: SceneAnchorSpec)] {
        (visual?["passes"] as? [[String: Any]] ?? []).compactMap { raw in
            var obj = EffectRecipeMigration.colors(raw) as? [String: Any] ?? raw
            let anchors = takeSceneAnchors(&obj)
            if let kind = obj.removeValue(forKey: "kind") { obj["pass"] = kind }
            let spec: EffectPassSpec? = decodeJSON(obj)
            return spec.map { ($0, anchors) }
        }
    }

    private static func parseInteraction(
        _ raw: Any?, timeline: [String: Any]
    ) -> (rules: [EffectRecipe.InteractionSpec], extras: [LayerExtrasSpec]) {
        var rules: [EffectRecipe.InteractionSpec] = [], extras: [LayerExtrasSpec] = []
        for (index, ruleOrig) in (raw as? [[String: Any]] ?? []).enumerated() {
            var rule = ruleOrig, extra = LayerExtrasSpec()
            if var layer = rule["layer"] as? [String: Any] {
                let anchors = takeAnchors(&layer)
                guard let lowered = try? EffectRecipeMigration.lower(layer: layer, at: "/interaction/\(index)/layer", timeline: timeline) else { continue }
                extra = parseLayerExtras(layer)
                extra.anchors = anchors
                rule["layer"] = lowered
            }
            guard let parsed: EffectRecipe.InteractionSpec = decodeJSON(rule) else { continue }
            rules.append(parsed)
            extras.append(extra)
        }
        return (rules, extras)
    }

    static func num(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }

    static func point(_ any: Any?) -> [Double]? {
        guard let arr = any as? [Any], arr.count == 2, let x = num(arr[0]), let y = num(arr[1]) else { return nil }
        return [x, y]
    }

    static func timeRef(_ any: Any?) -> RecipeTimeRef {
        if let t = num(any) { return .seconds(t) }
        if let dict = any as? [String: Any] {
            if let on = dict["on"] as? String {
                return .event(id: on, offset: num(dict["offset"]) ?? 0)
            }
            if let at = dict["at"] as? String {
                return .beat(id: at, offset: num(dict["offset"]) ?? 0)
            }
            if let act = dict["act"] as? String {
                return .act(id: act, u: num(dict["u"]) ?? 0)
            }
        }
        return .seconds(0)
    }

    static func anchor(_ any: Any?) -> FXAnchor? {
        if let pt = point(any) { return .point(x: pt[0], y: pt[1]) }
        if let dict = any as? [String: Any] {
            let off = point(dict["offset"]) ?? [0, 0]
            if let ch = dict["character"] as? String { return .character(id: ch, offsetX: off[0], offsetY: off[1]) }
            if let ev = dict["event"] as? String { return .event(id: ev, offsetX: off[0], offsetY: off[1]) }
        }
        return nil
    }

    static func parseColor(_ any: Any?) -> EffectColor? {
        if let arr = any as? [Any], arr.count >= 3, let r = num(arr[0]), let g = num(arr[1]), let b = num(arr[2]) {
            return EffectColor(red: r, green: g, blue: b, opacity: arr.count >= 4 ? (num(arr[3]) ?? 1) : 1)
        }
        if let hex = any as? String, hex.hasPrefix("#") {
            let digits = String(hex.dropFirst())
            guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
            if digits.count == 6 {
                return EffectColor(
                    red: Double((value >> 16) & 0xFF) / 255.0,
                    green: Double((value >> 8) & 0xFF) / 255.0,
                    blue: Double(value & 0xFF) / 255.0
                )
            } else {
                return EffectColor(
                    red: Double((value >> 24) & 0xFF) / 255.0,
                    green: Double((value >> 16) & 0xFF) / 255.0,
                    blue: Double((value >> 8) & 0xFF) / 255.0,
                    opacity: Double(value & 0xFF) / 255.0
                )
            }
        }
        return nil
    }

    private static func parseTransition(_ any: Any?) -> Transition? {
        guard let d = any as? [String: Any] else { return nil }
        let style = (d["style"] as? String).flatMap(CharacterTransitionStyle.init(rawValue:))
        return Transition(style: style, duration: num(d["duration"]))
    }

    private static func parseCharacter(_ d: [String: Any]) -> CharacterSpec? {
        guard let id = d["id"] as? String, let emoji = d["emoji"] as? String, let at = point(d["at"]) else { return nil }
        let keyframes: [Keyframe]? = (d["keyframes"] as? [[String: Any]])?.compactMap { kf in
            guard kf["t"] != nil else { return nil }
            return Keyframe(
                t: timeRef(kf["t"]),
                at: point(kf["at"]),
                scale: num(kf["scale"]),
                scaleX: num(kf["scaleX"]),
                scaleY: num(kf["scaleY"]),
                rotation: num(kf["rotation"]),
                opacity: num(kf["opacity"]),
                flipX: kf["flipX"] as? Bool,
                emoji: kf["emoji"] as? String,
                ease: (kf["ease"] as? String).flatMap(CharacterEase.init(rawValue:)),
                skewX: num(kf["skewX"]),
                skewY: num(kf["skewY"]),
                tint: rgba(kf["tint"]),
                tintAmount: num(kf["tintAmount"]),
                glow: num(kf["glow"]),
                glowColor: rgba(kf["glowColor"]),
                blur: num(kf["blur"]),
                wave: num(kf["wave"]),
                melt: num(kf["melt"]),
                wobble: num(kf["wobble"]),
                swap: kf["swap"] as? String,
                emits: kf["emits"] as? String
            )
        }
        return CharacterSpec(
            id: id,
            role: d["role"] as? String,
            emoji: emoji,
            at: at,
            scale: num(d["scale"]),
            rotation: num(d["rotation"]),
            opacity: num(d["opacity"]),
            zIndex: (d["zIndex"] as? NSNumber)?.intValue,
            facing: (d["facing"] as? String).flatMap(CharacterFacing.init(rawValue:)),
            anchor: point(d["anchor"]),
            start: d["start"].map(timeRef),
            duration: num(d["duration"]),
            enter: parseTransition(d["enter"]),
            exit: parseTransition(d["exit"]),
            keyframes: keyframes,
            path: d["path"] as? String,
            ghost: (d["ghost"] as? [String: Any]).map {
                GhostSpec(count: ($0["count"] as? NSNumber)?.intValue, spacing: num($0["spacing"]), opacity: num($0["opacity"]),
                          tint: rgba($0["tint"]))
            },
            shadow: (d["shadow"] as? [String: Any]).map { ShadowSpec(ground: num($0["ground"]), opacity: num($0["opacity"])) },
            mask: d["mask"] as? String,
            depth: num(d["depth"])
        )
    }

    private static func rgba(_ any: Any?) -> [Double]? {
        parseColor(any).map { [$0.red, $0.green, $0.blue, $0.opacity] }
    }

    private static func parseExpression(_ d: [String: Any]) -> ExpressionSpec? {
        guard let character = d["character"] as? String,
              let expression = d["expression"] as? String,
              let duration = num(d["duration"]) else { return nil }
        return ExpressionSpec(
            id: d["id"] as? String,
            character: character,
            expression: expression,
            start: timeRef(d["start"]),
            duration: duration,
            intensity: num(d["intensity"]),
            blendIn: num(d["blendIn"]),
            blendOut: num(d["blendOut"]),
            glyphSwap: d["glyphSwap"] as? String,
            overlayEmoji: d["overlayEmoji"] as? String
        )
    }

    private static func parseAction(_ d: [String: Any]) -> ActionSpec? {
        guard let kind = d["kind"] as? String, let duration = num(d["duration"]) else { return nil }
        return ActionSpec(
            id: d["id"] as? String,
            kind: kind,
            actor: d["actor"] as? String,
            actors: d["actors"] as? [String] ?? [],
            target: d["target"] as? String,
            from: d["from"] as? String,
            to: point(d["to"]),
            start: timeRef(d["start"]),
            duration: duration,
            intensity: num(d["intensity"]) ?? 1.0,
            distance: num(d["distance"]),
            emits: d["emits"] as? String,
            emitsAt: num(d["emitsAt"]),
            ease: (d["ease"] as? String).flatMap(CharacterEase.init(rawValue:)),
            persist: d["persist"] as? Bool,
            params: parseFXParams(d["params"])
        )
    }

    private static func parseFXParams(_ raw: Any?) -> [String: FXParamValue] {
        guard let dict = raw as? [String: Any], !dict.isEmpty else { return [:] }
        #if os(WASI)
        let boolType: Any.Type = Bool.self
        #else
        let boolType = type(of: NSNumber(value: true))
        #endif
        var out: [String: FXParamValue] = [:]
        for (k, v) in dict {
            if let s = v as? String {
                out[k] = .string(s)
            } else if type(of: v) == boolType, let b = v as? Bool {
                out[k] = .bool(b)
            } else if let d = num(v) {
                out[k] = .number(d)
            }
        }
        return out
    }

    private static func parseFX(_ d: [String: Any]) -> FXSpec? {
        guard let fx = d["fx"] as? String,
              let at = anchor(d["at"]),
              let duration = num(d["duration"]) else { return nil }
        let colors = (d["colors"] as? [Any] ?? []).compactMap(parseColor)
        let layer = (d["layer"] as? String).flatMap(FXLayerOverride.init(rawValue:))
        var spec = FXSpec(
            id: d["id"] as? String,
            fx: fx,
            at: at,
            target: anchor(d["target"]),
            start: timeRef(d["start"]),
            duration: duration,
            intensity: num(d["intensity"]),
            scale: num(d["scale"]),
            direction: num(d["direction"]),
            colors: colors,
            layer: layer,
            params: parseFXParams(d["params"])
        )
        (spec.emits, spec.emitsAt) = (d["emits"] as? String, num(d["emitsAt"]))
        return spec
    }

    /// `defaults` is the recipe's `variation`: the pitch, gain and timing jitter of events that do not state their own.
    private static func parseAudio(_ audio: [String: Any]?, defaults: EffectRecipe.VariationSpec?) -> [AudioCueSpec] {
        guard let audio else { return [] }
        let pitchJitter = min(max(defaults?.pitch ?? 0, 0), EffectRecipe.maxPitchJitter)
        var out: [AudioCueSpec] = []
        for cue in audio["cues"] as? [[String: Any]] ?? [] {
            guard let name = cue["sound"] as? String, let kind = EffectRecipe.cueKinds[name] else { continue }
            out.append(AudioCueSpec(
                t: timeRef(cue["t"]),
                kind: kind,
                intensity: num(cue["intensity"]) ?? 0.8,
                x: num(cue["x"]),
                pitch: num(cue["pitch"]) ?? 1.0
            ))
        }
        for motif in audio["motifs"] as? [[String: Any]] ?? [] {
            guard let name = motif["sound"] as? String, let kind = EffectRecipe.cueKinds[name] else { continue }
            let notes = (motif["notes"] as? [[Any]] ?? []).compactMap { $0.count == 3 ? $0.compactMap(num) : nil }.filter { $0.count == 3 }
            // `[time, pitch, intensity]`; a motif without an `x` walks across the stage, as `EffectStage.motif` does.
            for (index, note) in notes.enumerated() {
                out.append(AudioCueSpec(t: .seconds(note[0]), kind: kind, intensity: note[2],
                                        x: num(motif["x"]) ?? 0.25 + 0.5 * Double(index) / Double(max(1, notes.count - 1)), pitch: note[1]))
            }
        }
        for track in audio["tracks"] as? [[String: Any]] ?? [] {
            for ev in track["events"] as? [[String: Any]] ?? [] {
                // `variants` wins over `sound`, as in Schema 3/4; voices this runtime does not know are left out of the pick.
                let variants: [AudioCueSpec.Variant] = (ev["variants"] as? [[String: Any]] ?? []).compactMap { v in
                    guard let name = v["sound"] as? String, let kind = EffectRecipe.cueKinds[name] else { return nil }
                    return .init(kind: kind, weight: num(v["weight"]) ?? 1)
                }
                guard let kind = variants.first?.kind ?? (ev["sound"] as? String).flatMap({ EffectRecipe.cueKinds[$0] }) else { continue }
                // `pitch` is a multiplier or a `[low, high]` range drawn per seed.
                var pitch = 1.0, pitchHigh: Double?
                if let p = num(ev["pitch"]) {
                    pitch = p
                } else if let arr = ev["pitch"] as? [Any], arr.count == 2, let lo = num(arr[0]), let hi = num(arr[1]) {
                    (pitch, pitchHigh) = (lo, hi)
                }
                if pitchHigh == nil, pitchJitter > 0 { (pitch, pitchHigh) = (pitch * (1 - pitchJitter), pitch * (1 + pitchJitter)) }
                let envelope = (ev["envelope"] as? [String: Any]).map { (attack: num($0["attack"]) ?? 0, release: num($0["release"]) ?? 0) }
                let loop = ev["loop"] as? [String: Any]
                var cue = AudioCueSpec(
                    t: timeRef(ev["t"]),
                    kind: kind,
                    intensity: num(ev["gain"]) ?? 0.8,
                    x: num(ev["x"]),
                    pitch: pitch,
                    pitchHigh: pitchHigh,
                    variants: variants,
                    gainJitter: num(ev["gainJitter"]) ?? defaults?.gain ?? 0,
                    timingJitter: num(ev["timingJitter"]) ?? defaults?.timing ?? 0,
                    varies: true,
                    envelope: envelope,
                    loopUntil: loop.map { timeRef($0["until"]) },
                    crossfade: loop.flatMap { num($0["crossfade"]) } ?? 0.02
                )
                cue.impact = track["role"] as? String == "impact"
                cue.at = anchor(ev["at"])
                if let curves = ev["curves"] as? [String: Any] {
                    cue.changes = .init(gain: param(curves["gain"]), pan: param(curves["pan"]), pitch: param(curves["pitch"]), cutoff: param(curves["cutoff"]))
                }
                out.append(cue)
            }
        }
        return out
    }

    /// Every touch event as written: `EffectStage.performTouch` gives each kind, preset and rhythm its meaning.
    private static func parseHaptics(_ haptics: [String: Any]?, defaults: EffectRecipe.VariationSpec?) -> [EffectRecipe.HapticEvent] {
        let beats = haptics?["beats"] as? [[String: Any]] ?? []
        let tracks = (haptics?["tracks"] as? [[String: Any]] ?? []).flatMap { $0["events"] as? [[String: Any]] ?? [] }
        return beats.compactMap { decodeJSON($0) } + tracks.compactMap { raw in
            var event: EffectRecipe.HapticEvent? = decodeJSON(raw)
            if event?.timingJitter == nil { event?.timingJitter = defaults?.timing }
            return event
        }
    }
}
