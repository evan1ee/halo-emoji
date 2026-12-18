import Foundation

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
        let visualFields = parseVisualFields(visualDict, timeline: timelineDict)
        let visualForceFields = parseVisualForceFields(visualDict)
        let visualShapes = parseVisualShapes(visualDict)
        let visualEnvironment = parseVisualEnvironment(visualDict, timeline: timelineDict)
        let visualPasses = parseVisualPasses(visualDict)
        let visualLights = parseVisualLights(visualDict)
        let visualWashes = parseVisualWashes(visualDict?["washes"] as? [String: Any])
        let visualText = parseVisualText(visualDict?["text"] as? [String: Any])
        let audioCues = parseAudio(json["audio"] as? [String: Any])
        let hapticCues = parseHaptics(json["haptics"] as? [String: Any])
        let variation: EffectRecipe.VariationSpec? = decodeJSON(json["variation"])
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
            visualFields: visualFields,
            visualForceFields: visualForceFields,
            visualShapes: visualShapes,
            visualEnvironment: visualEnvironment,
            visualPasses: visualPasses,
            visualLights: visualLights,
            visualWashes: visualWashes,
            visualText: visualText,
            audioCues: audioCues,
            hapticCues: hapticCues,
            variation: variation,
            interaction: interaction,
            poster: ((json["quality"] as? [String: Any])?["poster"]).map(timeRef)
        )
        recipe.parseProblems = templateProblems(in: rawJSON, expanded: json)
        recipe.visualGlyphs = (visualDict?["glyphs"] as? [String] ?? []).filter { !$0.isEmpty }
        // Every visual block must survive parsing: one that cannot be read would leave part of the show missing.
        func expect(_ path: String, _ parsed: Int) {
            let raw = path.split(separator: "/").reduce(json as Any?) { ($0 as? [String: Any])?[String($1)] } as? [Any] ?? []
            if raw.count != parsed { recipe.parseProblems.append("\(path): \(raw.count - parsed) of \(raw.count) entries cannot be read") }
        }
        expect("/fx", fx.count)
        expect("/visual/layers", parsedLayers.layers.count)
        expect("/visual/fields", visualFields.count)
        expect("/visual/forceFields", visualForceFields.count)
        expect("/visual/shapes", visualShapes.count)
        expect("/visual/environment", visualEnvironment.count)
        expect("/visual/passes", visualPasses.count)
        expect("/visual/lights", visualLights.count)
        expect("/visual/washes/vignettes", visualWashes?.vignettes.count ?? 0)
        expect("/visual/washes/flashes", visualWashes?.flashes.count ?? 0)
        expect("/visual/washes/shakes", visualWashes?.shakes.count ?? 0)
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
            chromaticAberration: param("chromaticAberration")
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
            var eventStart: RecipeTimeRef?
            if var timing = raw["timing"] as? [String: Any],
               let startDict = timing["start"] as? [String: Any],
               startDict["on"] is String {
                eventStart = timeRef(startDict)
                timing.removeValue(forKey: "start")
                raw["timing"] = timing
            }
            let layerExtra = parseLayerExtras(raw)
            raw.removeValue(forKey: "curves")
            raw.removeValue(forKey: "stretch")
            raw.removeValue(forKey: "forceField")
            raw.removeValue(forKey: "subEmitters")
            raw.removeValue(forKey: "glyphs")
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

    private static func parseSpan(_ raw: Any?, default fallback: EffectRecipe.Span) -> EffectRecipe.Span {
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
        extra.glyphs = (raw["glyphs"] as? [String] ?? []).filter(EmojiLibrary.isSingleNativeEmoji)
        if let cDict = raw["curves"] as? [String: Any] {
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
            extra.curves = curves
        }
        extra.subEmitters = (raw["subEmitters"] as? [[String: Any]] ?? []).compactMap { d in
            guard let trigStr = d["trigger"] as? String,
                  let trigger = SubEmitterSpec.Trigger(rawValue: trigStr),
                  let shape = d["shape"] as? String,
                  let count = (d["count"] as? NSNumber)?.intValue else { return nil }
            let colors = (d["colors"] as? [Any] ?? []).compactMap(parseColor)
            return SubEmitterSpec(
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
        }
        return extra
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
                rim: num(d["rim"]) ?? 0.65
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

    private static func parseVisualFields(_ visual: [String: Any]?, timeline: [String: Any]) -> [FlowFieldModule.Block] {
        guard let rawFields = visual?["fields"] as? [[String: Any]], !rawFields.isEmpty else { return [] }
        return rawFields.enumerated().compactMap { index, block in
            guard let lowered = try? EffectRecipeMigration.lower(nested: block, at: "/visual/fields/\(index)", timeline: timeline) else { return nil }
            return decodeJSON(lowered)
        }
    }

    private static func parseVisualShapes(_ visual: [String: Any]?) -> [ShapeGrowthModule.Block] {
        guard let rawShapes = visual?["shapes"] as? [[String: Any]], !rawShapes.isEmpty else { return [] }
        return rawShapes.compactMap { decodeJSON(EffectRecipeMigration.colors($0)) }
    }

    private static func parseVisualEnvironment(_ visual: [String: Any]?, timeline: [String: Any]) -> [EnvironmentModule.Block] {
        guard let rawEnv = visual?["environment"] as? [[String: Any]], !rawEnv.isEmpty else { return [] }
        return rawEnv.enumerated().compactMap { index, block in
            guard let lowered = try? EffectRecipeMigration.lower(nested: block, at: "/visual/environment/\(index)", timeline: timeline) else { return nil }
            return decodeJSON(lowered)
        }
    }

    private static func parseVisualPasses(_ visual: [String: Any]?) -> [EffectPassSpec] {
        guard let rawPasses = visual?["passes"] as? [[String: Any]], !rawPasses.isEmpty else { return [] }
        return rawPasses.compactMap { raw in
            var obj = EffectRecipeMigration.colors(raw) as? [String: Any] ?? raw
            if let kind = obj.removeValue(forKey: "kind") { obj["pass"] = kind }
            return decodeJSON(obj)
        }
    }

    private static func parseInteraction(_ raw: Any?, timeline: [String: Any]) -> [EffectRecipe.InteractionSpec] {
        guard let rawRules = raw as? [[String: Any]], !rawRules.isEmpty else { return [] }
        return rawRules.enumerated().compactMap { index, ruleOrig in
            var rule = ruleOrig
            if let layer = rule["layer"] as? [String: Any] {
                guard let lowered = try? EffectRecipeMigration.lower(layer: layer, at: "/interaction/\(index)/layer", timeline: timeline) else { return nil }
                rule["layer"] = lowered
            }
            return decodeJSON(rule)
        }
    }

    private static func num(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }

    private static func point(_ any: Any?) -> [Double]? {
        guard let arr = any as? [Any], arr.count == 2, let x = num(arr[0]), let y = num(arr[1]) else { return nil }
        return [x, y]
    }

    private static func timeRef(_ any: Any?) -> RecipeTimeRef {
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

    private static func anchor(_ any: Any?) -> FXAnchor? {
        if let pt = point(any) { return .point(x: pt[0], y: pt[1]) }
        if let dict = any as? [String: Any] {
            let off = point(dict["offset"]) ?? [0, 0]
            if let ch = dict["character"] as? String { return .character(id: ch, offsetX: off[0], offsetY: off[1]) }
            if let ev = dict["event"] as? String { return .event(id: ev, offsetX: off[0], offsetY: off[1]) }
        }
        return nil
    }

    private static func parseColor(_ any: Any?) -> EffectColor? {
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
            guard let t = num(kf["t"]) else { return nil }
            return Keyframe(
                t: t,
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
                swap: kf["swap"] as? String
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
            start: num(d["start"]),
            duration: num(d["duration"]),
            enter: parseTransition(d["enter"]),
            exit: parseTransition(d["exit"]),
            keyframes: keyframes,
            path: d["path"] as? String,
            ghost: (d["ghost"] as? [String: Any]).map {
                GhostSpec(count: ($0["count"] as? NSNumber)?.intValue, spacing: num($0["spacing"]), opacity: num($0["opacity"]),
                          tint: rgba($0["tint"]))
            },
            shadow: (d["shadow"] as? [String: Any]).map { ShadowSpec(ground: num($0["ground"]), opacity: num($0["opacity"])) }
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
        let boolType = type(of: NSNumber(value: true))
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
        return FXSpec(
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
    }

    private static func parseAudio(_ audio: [String: Any]?) -> [AudioCueSpec] {
        guard let audio else { return [] }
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
                let envelope = (ev["envelope"] as? [String: Any]).map { (attack: num($0["attack"]) ?? 0, release: num($0["release"]) ?? 0) }
                let loop = ev["loop"] as? [String: Any]
                out.append(AudioCueSpec(
                    t: timeRef(ev["t"]),
                    kind: kind,
                    intensity: num(ev["gain"]) ?? 0.8,
                    x: num(ev["x"]),
                    pitch: pitch,
                    pitchHigh: pitchHigh,
                    variants: variants,
                    gainJitter: num(ev["gainJitter"]) ?? 0,
                    timingJitter: num(ev["timingJitter"]) ?? 0,
                    varies: true,
                    envelope: envelope,
                    loopUntil: loop.map { timeRef($0["until"]) },
                    crossfade: loop.flatMap { num($0["crossfade"]) } ?? 0.02
                ))
            }
        }
        return out
    }

    private static func parseHaptics(_ haptics: [String: Any]?) -> [HapticCueSpec] {
        guard let haptics else { return [] }
        var out: [HapticCueSpec] = []
        let mapKind: (String) -> EffectScript.Haptic.Kind = { name in
            switch name {
            case "tap": return .tap
            case "thud", "impact": return .thud
            case "swell", "ramp": return .swell
            case "flutter", "pattern": return .flutter
            case "pulse", "rumble": return .pulse
            default: return .tap
            }
        }
        for beat in haptics["beats"] as? [[String: Any]] ?? [] {
            guard let k = beat["kind"] as? String else { continue }
            out.append(HapticCueSpec(
                t: timeRef(beat["t"]),
                kind: mapKind(k),
                intensity: num(beat["intensity"]) ?? 0.8,
                sharpness: num(beat["sharpness"]) ?? 0.6,
                duration: num(beat["duration"]) ?? 0.08
            ))
        }
        for track in haptics["tracks"] as? [[String: Any]] ?? [] {
            for ev in track["events"] as? [[String: Any]] ?? [] {
                guard let k = ev["kind"] as? String else { continue }
                let intensity: Double
                if let v = num(ev["intensity"]) { intensity = v }
                else if let arr = ev["intensity"] as? [Any], let first = num(arr.first) { intensity = first }
                else { intensity = 0.8 }
                out.append(HapticCueSpec(
                    t: timeRef(ev["t"]),
                    kind: mapKind(k),
                    intensity: intensity,
                    sharpness: num(ev["sharpness"]) ?? 0.6,
                    duration: num(ev["duration"]) ?? 0.08
                ))
            }
        }
        return out
    }
}
