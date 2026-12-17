import Foundation

/// Phase 4 extensions for Schema 5:
/// 1. Compile-time expansion of recipe-local `templates` and `instances` (shrinking repetitive multi-stage sequences).
/// 2. 2D `stage.camera` rig (`zoom`, `panX`, `panY`, `roll`, `chromaticAberration`).
/// 3. Physical/elemental action FX synthesis (`interaction.fx.shatter`, `dissolve`, `ignite`, `freeze`).
/// Platform-independent (Foundation-only, ADR-0015).
extension EffectRecipeV5 {
    package struct CameraSpec: Sendable {
        package var zoom: EffectParam?
        package var panX: EffectParam?
        package var panY: EffectParam?
        package var roll: EffectParam?
        package var chromaticAberration: EffectParam?
    }

    /// Expands top-level `templates` and `instances` into `fx`, `visual.layers`, `visual.lights`, `visual.washes`,
    /// `audio.tracks`, and `haptics.tracks` deterministically before parsing.
    package static func expandTemplates(in rawJSON: [String: Any]) -> [String: Any] {
        guard let templates = rawJSON["templates"] as? [String: [String: Any]],
              let instances = rawJSON["instances"] as? [[String: Any]],
              !templates.isEmpty, !instances.isEmpty
        else { return rawJSON }

        var json = rawJSON
        var fxList = json["fx"] as? [[String: Any]] ?? []
        var visual = json["visual"] as? [String: Any] ?? [:]
        var layers = visual["layers"] as? [[String: Any]] ?? []
        var lights = visual["lights"] as? [[String: Any]] ?? []
        var washes = visual["washes"] as? [String: Any] ?? [:]
        var vignettes = washes["vignettes"] as? [[String: Any]] ?? []
        var flashes = washes["flashes"] as? [[String: Any]] ?? []
        var shakes = washes["shakes"] as? [[String: Any]] ?? []
        var audio = json["audio"] as? [String: Any] ?? [:]
        var audioTracks = audio["tracks"] as? [[String: Any]] ?? []
        var haptics = json["haptics"] as? [String: Any] ?? [:]
        var hapticTracks = haptics["tracks"] as? [[String: Any]] ?? []

        func asDouble(_ any: Any?) -> Double? {
            if let d = any as? Double { return d }
            if let n = any as? NSNumber { return n.doubleValue }
            return nil
        }

        func offsetTimeRef(_ ref: Any?, by startRef: Any) -> Any {
            if let base = asDouble(startRef) {
                if let t = asDouble(ref) { return base + t }
                if var d = ref as? [String: Any] {
                    d["offset"] = (asDouble(d["offset"]) ?? 0) + base
                    return d
                }
                return base
            }
            if var startDict = startRef as? [String: Any] {
                let extra = asDouble(ref) ?? 0
                startDict["offset"] = (asDouble(startDict["offset"]) ?? 0) + extra
                return startDict
            }
            return ref ?? 0
        }

        var expandedAudioEvents: [[String: Any]] = []
        var expandedHapticEvents: [[String: Any]] = []

        for inst in instances {
            guard let name = inst["template"] as? String,
                  let tpl = templates[name],
                  let startRef = inst["start"] else { continue }
            let atPt = inst["at"] as? [Any]
            let scaleMult = asDouble(inst["scale"]) ?? 1.0
            let intMult = asDouble(inst["intensity"]) ?? 1.0
            let colorsOverride = inst["colors"] as? [Any]

            for var item in tpl["fx"] as? [[String: Any]] ?? [] {
                item["start"] = offsetTimeRef(item["start"], by: startRef)
                if let atPt { item["at"] = atPt }
                if scaleMult != 1.0 { item["scale"] = (asDouble(item["scale"]) ?? 1.0) * scaleMult }
                if intMult != 1.0 { item["intensity"] = min(1.0, (asDouble(item["intensity"]) ?? 1.0) * intMult) }
                if let colorsOverride, !colorsOverride.isEmpty { item["colors"] = colorsOverride }
                fxList.append(item)
            }

            for var layer in tpl["layers"] as? [[String: Any]] ?? [] {
                if let atPt, var emitter = layer["emitter"] as? [String: Any], emitter["type"] as? String == "point" {
                    emitter["at"] = atPt
                    layer["emitter"] = emitter
                }
                if var timing = layer["timing"] as? [String: Any] {
                    timing["start"] = offsetTimeRef(timing["start"], by: startRef)
                    layer["timing"] = timing
                }
                if scaleMult != 1.0 {
                    if let sz = asDouble(layer["size"]) {
                        layer["size"] = sz * scaleMult
                    } else if let arr = layer["size"] as? [Any], arr.count == 2, let lo = asDouble(arr[0]), let hi = asDouble(arr[1]) {
                        layer["size"] = [lo * scaleMult, hi * scaleMult]
                    }
                }
                if let colorsOverride, !colorsOverride.isEmpty { layer["colors"] = colorsOverride }
                layers.append(layer)
            }

            for var light in tpl["lights"] as? [[String: Any]] ?? [] {
                light["start"] = offsetTimeRef(light["start"], by: startRef)
                if light["end"] != nil { light["end"] = offsetTimeRef(light["end"], by: startRef) }
                if let atPt { light["at"] = atPt }
                if let colorsOverride, let first = colorsOverride.first { light["color"] = first }
                lights.append(light)
            }

            if let tplWashes = tpl["washes"] as? [String: Any] {
                for var v in tplWashes["vignettes"] as? [[String: Any]] ?? [] {
                    v["t"] = offsetTimeRef(v["t"], by: startRef)
                    vignettes.append(v)
                }
                for var f in tplWashes["flashes"] as? [[String: Any]] ?? [] {
                    f["t"] = offsetTimeRef(f["t"], by: startRef)
                    if intMult != 1.0, let s = asDouble(f["strength"]) { f["strength"] = min(1.0, s * intMult) }
                    flashes.append(f)
                }
                for var sh in tplWashes["shakes"] as? [[String: Any]] ?? [] {
                    sh["t"] = offsetTimeRef(sh["t"], by: startRef)
                    if intMult != 1.0, let a = asDouble(sh["amplitude"]) { sh["amplitude"] = a * intMult }
                    shakes.append(sh)
                }
            }

            for var ev in tpl["audio"] as? [[String: Any]] ?? [] {
                ev["t"] = offsetTimeRef(ev["t"], by: startRef)
                if let atPt, ev["x"] == nil, let px = asDouble(atPt.first) { ev["x"] = px }
                if intMult != 1.0, let g = asDouble(ev["gain"]) { ev["gain"] = min(1.0, g * intMult) }
                expandedAudioEvents.append(ev)
            }

            for var ev in tpl["haptics"] as? [[String: Any]] ?? [] {
                ev["t"] = offsetTimeRef(ev["t"], by: startRef)
                if intMult != 1.0, let g = asDouble(ev["intensity"]) { ev["intensity"] = min(1.0, g * intMult) }
                expandedHapticEvents.append(ev)
            }
        }

        if !fxList.isEmpty { json["fx"] = fxList }
        if !layers.isEmpty { visual["layers"] = layers }
        if !lights.isEmpty { visual["lights"] = lights }
        if !vignettes.isEmpty { washes["vignettes"] = vignettes }
        if !flashes.isEmpty { washes["flashes"] = flashes }
        if !shakes.isEmpty { washes["shakes"] = shakes }
        if !washes.isEmpty { visual["washes"] = washes }
        if !visual.isEmpty { json["visual"] = visual }
        if !expandedAudioEvents.isEmpty {
            audioTracks.append(["role": "impact", "events": expandedAudioEvents])
            audio["tracks"] = audioTracks
            json["audio"] = audio
        }
        if !expandedHapticEvents.isEmpty {
            hapticTracks.append(["events": expandedHapticEvents])
            haptics["tracks"] = hapticTracks
            json["haptics"] = haptics
        }
        return json
    }

    /// Compiles `stage.camera` into `stage.script.camera`.
    package func compileCamera(into stage: inout EffectStage, timeline: EffectTimeline) {
        guard let cam = stageCamera else { return }
        stage.script.camera = EffectScript.Camera(
            zoom: cam.zoom?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(1.0),
            panX: cam.panX?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.0),
            panY: cam.panY?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.0),
            roll: cam.roll?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.0),
            chromaticAberration: cam.chromaticAberration?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.0)
        )
    }

    /// Synthesizes deterministic procedural FX & UV-clipped emoji fragments for physical/elemental actions
    /// (`interaction.fx.shatter`, `dissolve`, `ignite`, `freeze`).
    package func compilePhysicalActionFX(
        into stage: inout EffectStage,
        events: [String: InteractionEvent],
        timeline: EffectTimeline
    ) {
        let s = stage.scale
        let baseEmojiSide = 96.0 * s
        for (idx, act) in actions.enumerated() {
            guard let kind = InteractionActionKind(rawValue: act.kind),
                  let startT = act.start.resolve(events: events, timeline: timeline),
                  let cid = act.actor,
                  let track = stage.script.characters.first(where: { $0.id == cid }),
                  let pose = track.pose(at: min(max(startT, track.start), track.end))
            else { continue }

            let origin = CGPoint(x: pose.x * stage.width, y: pose.y * stage.height)
            let seed = EffectNoise.derive(stage.seed, UInt64(0xA400_0000 ^ idx))
            var rng = SplitMix(seed: seed)
            func unit() -> Double { Double(rng.next() >> 11) / Double(UInt64(1) << 53) }

            switch kind {
            case .fxShatter:
                let grid = max(2, min(6, act.params["grid"]?.intValue ?? 4))
                let emojiSide = baseEmojiSide * pose.scaleX
                let cellSize = emojiSide / Double(grid)
                let burstTime = startT + act.duration * 0.16
                let speedBase = (act.params["speed"]?.doubleValue ?? 210) * s * act.intensity
                let gravity = (act.params["gravity"]?.doubleValue ?? 520) * s
                for gy in 0..<grid {
                    for gx in 0..<grid {
                        let u0 = Float(gx) / Float(grid), u1 = Float(gx + 1) / Float(grid)
                        let v0 = Float(gy) / Float(grid), v1 = Float(gy + 1) / Float(grid)
                        let localX = (Double(gx) + 0.5 - Double(grid) * 0.5) * cellSize
                        let localY = (Double(gy) + 0.5 - Double(grid) * 0.5) * cellSize
                        let cellOrigin = CGPoint(x: origin.x + localX, y: origin.y + localY)
                        let angle = atan2(localY, localX) + (unit() - 0.5) * 0.65
                        let speed = speedBase * (0.55 + 0.9 * unit())
                        stage.script.emojiFragments.append(EffectScript.EmojiFragment(
                            emoji: pose.emoji,
                            uvMin: SIMD2(u0, v0),
                            uvMax: SIMD2(u1, v1),
                            origin: cellOrigin,
                            velocity: EffectVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 60 * s),
                            gravity: gravity,
                            drag: 0.65,
                            delay: burstTime,
                            life: max(0.35, act.duration * (0.7 + 0.4 * unit())),
                            size: cellSize * 1.05,
                            spin: (unit() - 0.5) * 14,
                            rotation: pose.rotation
                        ))
                    }
                }
                // Crisp flash & sparkle accent at shatter moment
                stage.light(.init(
                    kind: .flash, color: EffectColor(red: 1, green: 0.96, blue: 0.88),
                    origin: origin, velocity: .zero, delay: burstTime, life: 0.12, size: 75 * s * act.intensity
                ))

            case .fxDissolve:
                let count = max(12, stage.count(28 * act.intensity))
                let rimColor = EffectColor(red: 1.0, green: 0.62, blue: 0.20)
                for i in 0..<count {
                    let frac = Double(i) / Double(max(1, count - 1))
                    let ox = origin.x + (unit() - 0.5) * baseEmojiSide * pose.scaleX * 0.85
                    let oy = origin.y + (0.5 - frac) * baseEmojiSide * pose.scaleY * 0.85
                    stage.light(.init(
                        kind: .spark, color: rimColor,
                        origin: CGPoint(x: ox, y: oy),
                        velocity: EffectVector(dx: (unit() - 0.5) * 45 * s, dy: (-45 - 65 * unit()) * s),
                        gravity: -25 * s, drag: 1.6,
                        delay: startT + frac * act.duration * 0.85,
                        life: 0.35 + 0.35 * unit(),
                        size: (2.2 + 2.8 * unit()) * s,
                        twinkle: true,
                        material: .ember
                    ))
                }

            case .fxIgnite:
                let count = max(6, stage.count(12 * act.intensity))
                for i in 0..<count {
                    let frac = Double(i) / Double(max(1, count - 1))
                    var p = EffectScript.Particle(
                        kind: .flame,
                        color: EffectColor(red: 1.0, green: 0.55, blue: 0.12),
                        origin: CGPoint(x: origin.x + (unit() - 0.5) * 32 * s, y: origin.y + (unit() - 0.5) * 24 * s),
                        velocity: EffectVector(dx: (unit() - 0.5) * 26 * s, dy: (-55 - 60 * unit()) * s),
                        gravity: -35 * s, drag: 1.3,
                        delay: startT + frac * act.duration * 0.75,
                        life: 0.35 + 0.35 * unit(),
                        size: (32 + 28 * unit()) * s * act.intensity,
                        material: .volumetricFire
                    )
                    p.phase = unit() * 6.28
                    stage.light(p)
                }
                stage.script.pointLights.append(EffectScript.PointLight(
                    position: origin, anchorCharacter: cid,
                    color: EffectColor(red: 1.0, green: 0.55, blue: 0.14),
                    intensity: .constant(1.8 * act.intensity),
                    radius: .constant(220 * s),
                    start: startT, end: startT + act.duration
                ))

            case .fxFreeze:
                let count = max(6, stage.count(10 * act.intensity))
                for i in 0..<count {
                    let angle = Double(i) / Double(max(1, count)) * .pi * 2 + unit() * 0.4
                    let dist = (18 + 26 * unit()) * s
                    var p = EffectScript.Particle(
                        kind: .shard,
                        color: EffectColor(red: 0.62, green: 0.90, blue: 1.0),
                        origin: CGPoint(x: origin.x + cos(angle) * dist, y: origin.y + sin(angle) * dist),
                        velocity: EffectVector(dx: cos(angle) * 22 * s, dy: sin(angle) * 22 * s),
                        drag: 2.2,
                        delay: startT + unit() * act.duration * 0.25,
                        life: act.duration * (0.65 + 0.35 * unit()),
                        size: (18 + 18 * unit()) * s * act.intensity,
                        material: .iceCrystal
                    )
                    p.phase = angle
                    stage.front(p)
                }
                stage.script.pointLights.append(EffectScript.PointLight(
                    position: origin, anchorCharacter: cid,
                    color: EffectColor(red: 0.45, green: 0.85, blue: 1.0),
                    intensity: .constant(1.5 * act.intensity),
                    radius: .constant(200 * s),
                    start: startT, end: startT + act.duration
                ))

            default:
                break
            }
        }
    }
}
