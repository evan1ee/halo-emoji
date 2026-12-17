import Foundation

/// Foundation-only JSON parser for Schema 5 (`halo-emoji.recipe`) documents (ADR-0030, Phase 6).
/// Parses `characters`, `expressions`, `actions`, `fx`, `visual.washes`, `audio`, and `haptics` into `EffectRecipeV5`.
extension EffectRecipeV5 {
    package static func parse(json: [String: Any]) -> EffectRecipeV5 {
        let id = json["id"] as? String ?? "untitled"
        let characters = (json["characters"] as? [[String: Any]] ?? []).compactMap(parseCharacter)
        let expressions = (json["expressions"] as? [[String: Any]] ?? []).compactMap(parseExpression)
        let actions = (json["actions"] as? [[String: Any]] ?? []).compactMap(parseAction)
        let fx = (json["fx"] as? [[String: Any]] ?? []).compactMap(parseFX)
        let visualDict = json["visual"] as? [String: Any]
        let visualLayers = parseVisualLayers(visualDict)
        let visualWashes = parseVisualWashes(visualDict?["washes"] as? [String: Any])
        let visualText = parseVisualText(visualDict?["text"] as? [String: Any])
        let audioCues = parseAudio(json["audio"] as? [String: Any])
        let hapticCues = parseHaptics(json["haptics"] as? [String: Any])
        return EffectRecipeV5(
            id: id,
            characters: characters,
            expressions: expressions,
            actions: actions,
            fx: fx,
            visualLayers: visualLayers,
            visualWashes: visualWashes,
            visualText: visualText,
            audioCues: audioCues,
            hapticCues: hapticCues,
            poster: ((json["quality"] as? [String: Any])?["poster"]).map(timeRef)
        )
    }

    private static func parseVisualWashes(_ d: [String: Any]?) -> WashesSpec? {
        guard let d, !d.isEmpty else { return nil }
        func parseWash(_ raw: [String: Any]) -> WashSpec? {
            guard let t = num(raw["t"]),
                  let color = parseColor(raw["color"]),
                  let strength = num(raw["strength"]),
                  let life = num(raw["life"]) else { return nil }
            return WashSpec(t: t, color: color, strength: strength, life: life)
        }
        func parseShake(_ raw: [String: Any]) -> ShakeSpec? {
            guard let t = num(raw["t"]),
                  let amplitude = num(raw["amplitude"]),
                  let life = num(raw["life"]) else { return nil }
            return ShakeSpec(t: t, amplitude: amplitude, life: life)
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

    private static func parseVisualLayers(_ visual: [String: Any]?) -> [EffectRecipe.Layer] {
        guard let rawLayers = visual?["layers"] as? [[String: Any]], !rawLayers.isEmpty else { return [] }
        let decoder = JSONDecoder()
        var out: [EffectRecipe.Layer] = []
        for (index, raw) in rawLayers.enumerated() {
            guard let lowered = try? EffectRecipeMigration.lower(layer: raw, at: "/visual/layers/\(index)", timeline: [:]),
                  let data = try? JSONSerialization.data(withJSONObject: lowered),
                  let layer = try? decoder.decode(EffectRecipe.Layer.self, from: data)
            else { continue }
            out.append(layer)
        }
        return out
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
        if let dict = any as? [String: Any], let on = dict["on"] as? String {
            return .event(id: on, offset: num(dict["offset"]) ?? 0)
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
                ease: (kf["ease"] as? String).flatMap(CharacterEase.init(rawValue:))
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
            keyframes: keyframes
        )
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
            emits: d["emits"] as? String
        )
    }

    private static func parseFX(_ d: [String: Any]) -> FXSpec? {
        guard let fx = d["fx"] as? String,
              let at = anchor(d["at"]),
              let duration = num(d["duration"]) else { return nil }
        let colors = (d["colors"] as? [Any] ?? []).compactMap(parseColor)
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
            colors: colors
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
