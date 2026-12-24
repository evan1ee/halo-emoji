#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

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
        package var depth: EffectParam?
        package var focus: EffectParam?
        package var aperture: EffectParam?

        /// Whether things need to know their depth.
        package var tellsDepth: Bool { depth != nil || focus != nil || aperture != nil }

        package var params: [(key: String, param: EffectParam?)] {
            [("zoom", zoom), ("panX", panX), ("panY", panY), ("roll", roll), ("chromaticAberration", chromaticAberration), ("depth", depth),
             ("focus", focus), ("aperture", aperture)]
        }
    }

    private typealias Item = [String: Any]

    /// Writes every time counted in beats as seconds, then plays out `templates` and `instances` (with their `repeat`) into the
    /// recipe's own blocks, before parsing. Mirrors `expandTemplates` in `tools/spec-check/src/templates.mjs`, and
    /// `spec/conformance/expressive/expansions.json` holds both to the same result.
    package static func expandTemplates(in rawJSON: [String: Any]) -> [String: Any] {
        let counted = BeatCount(rawJSON)?.apply(to: rawJSON) ?? rawJSON
        guard let templates = counted["templates"] as? [String: Item], let instances = counted["instances"] as? [Item],
              !templates.isEmpty, !instances.isEmpty
        else { return counted }

        var json = counted
        let clock = TemplateClock(counted["timeline"])
        var lists: [String: [Item]] = [:]
        var camera: [String: [[Any]]] = [:]
        var copies: [String: Int] = [:]

        for instance in instances {
            guard let name = instance["template"] as? String, let template = templates[name], let first = instance["start"] else { continue }
            let own = OwnNames(template)
            let scale = asDouble(instance["scale"]) ?? 1, intensity = asDouble(instance["intensity"]) ?? 1
            let colors = (instance["colors"] as? [Any]).flatMap { $0.isEmpty ? nil : $0 }
            let home = pair(instance["at"])
            let repetition = instance["repeat"] as? Item
            var after = 0.0, gap = asDouble(repetition?["every"]) ?? 0
            for copy in 0..<max(1, (asDouble(repetition?["count"])).map(Int.init) ?? 1) {
                let number = (copies[name] ?? 0) + 1
                copies[name] = number
                let start = copy > 0 ? clock.sum(after, first) : first
                after += gap
                gap *= asDouble(repetition?["gapScale"]) ?? 1
                let step = pair(repetition?["stagger"]) ?? (0, 0)
                let dx = step.0 * Double(copy), dy = step.1 * Double(copy), moves = dx != 0 || dy != 0
                let at: Any? = moves ? home.map { [$0.0 + dx, $0.1 + dy] } : instance["at"]
                let suffix = number > 1 ? "_\(number)" : ""

                func sum(_ ref: Any?) -> Any {
                    // An event of the template's own already moves with the copy that fires it.
                    if var ref = ref as? Item, ref.removeValue(forKey: OwnNames.mark) != nil { return ref }
                    return clock.sum(ref, start)
                }
                /// Single items are put at `at`, or moved by the stagger where they are.
                func put(_ item: inout Item, _ key: String, written: Any?) {
                    if own.holds(written) { return }
                    if let at { item[key] = at; return }
                    guard moves, let place = item[key] else { return }
                    if let p = pair(place) { item[key] = [p.0 + dx, p.1 + dy] } else if var anchor = place as? Item {
                        let offset = pair(anchor["offset"]) ?? (0, 0)
                        anchor["offset"] = [offset.0 + dx, offset.1 + dy]
                        item[key] = anchor
                    }
                }
                // Scenes are drawn around the middle of the stage, which goes to `at`.
                let middle = home.map { ($0.0 + dx, $0.1 + dy) } ?? (0.5 + dx, 0.5 + dy)
                let stays = home == nil && !moves && scale == 1
                func moved(_ place: Any) -> Any {
                    guard !stays, let p = pair(place) else { return place }
                    return [middle.0 + (p.0 - 0.5) * scale, middle.1 + (p.1 - 0.5) * scale]
                }
                func move(_ item: inout Item, _ keys: String...) { for key in keys { if let place = item[key] { item[key] = moved(place) } } }
                func when(_ item: inout Item, _ key: String) { if let time = item[key] { item[key] = sum(time) } }
                func shift(_ item: inout Item, _ keys: String...) {
                    for key in keys {
                        guard let rows = (item[key] as? Item)?["curve"] as? [[Any]] else { continue }
                        item[key] = ["curve": rows.map { $0.isEmpty ? $0 : [sum($0[0])] + $0.dropFirst() }]
                    }
                }
                func bend(_ event: inout Item, _ keys: String...) {
                    guard var curves = event["curves"] as? Item else { return }
                    for key in keys { shift(&curves, key) }
                    event["curves"] = curves
                }
                func times(_ item: inout Item, by factor: Double, _ keys: String...) {
                    guard factor != 1 else { return }
                    for key in keys {
                        if let value = asDouble(item[key]) { item[key] = value * factor } else if let rows = (item[key] as? Item)?["curve"] as? [[Any]] {
                            item[key] = ["curve": rows.map { row in
                                guard row.count > 1, let value = asDouble(row[1]) else { return row }
                                return [row[0], value * factor] + row.dropFirst(2)
                            }]
                        }
                    }
                }
                func dim(_ value: Double) -> Double { min(1, value * intensity) }
                func dim(_ item: inout Item, _ key: String, default fallback: Double? = nil) {
                    guard intensity != 1, let value = asDouble(item[key]) ?? fallback else { return }
                    item[key] = dim(value)
                }
                func each(_ raw: Any?, into list: String, _ apply: (inout Item, Item) -> Void) {
                    for raw in raw as? [Item] ?? [] {
                        var item = own.renamed(raw, suffix) as? Item ?? raw
                        apply(&item, raw)
                        lists[list, default: []].append(item)
                    }
                }
                func label(_ item: inout Item) { if let id = item["id"] as? String { item["id"] = id + suffix } }

                each(template["characters"], into: "characters") { c, _ in
                    label(&c)
                    c["start"] = sum(c["start"])
                    move(&c, "at")
                    if scale != 1 { c["scale"] = (asDouble(c["scale"]) ?? 1) * scale }
                    if let keys = c["keyframes"] as? [Item] {
                        c["keyframes"] = keys.map { key in
                            var key = key
                            key["t"] = sum(key["t"])
                            move(&key, "at")
                            times(&key, by: scale, "scale", "scaleX", "scaleY")
                            return key
                        }
                    }
                }
                each(template["expressions"], into: "expressions") { e, _ in
                    e["start"] = sum(e["start"])
                    dim(&e, "intensity", default: 1)
                }
                each(template["actions"], into: "actions") { a, _ in
                    label(&a)
                    a["start"] = sum(a["start"])
                    move(&a, "to")
                    times(&a, by: scale, "distance")
                    dim(&a, "intensity", default: 1)
                }
                each(template["shapes"], into: "visual.shapes") { s, _ in
                    s["delay"] = sum(s["delay"])
                    when(&s, "release")
                    move(&s, "at", "from", "to")
                    if s["at"] == nil, !stays, ["fragments", "ring", "bloom", "unfold"].contains(s["shape"] as? String) { s["at"] = [middle.0, middle.1] }
                    for key in ["points", "target"] { if let places = s[key] as? [Any] { s[key] = places.map(moved) } }
                    shift(&s, "size", "strength", "open")
                    times(&s, by: scale, "radius", "width", "jitter", "amplitude", "size")
                    times(&s, by: intensity, "strength")
                    if let colors { s["colors"] = colors }
                }
                each(template["passes"], into: "visual.passes") { p, _ in
                    p["start"] = sum(p["start"])
                    when(&p, "end")
                    if p["at"] != nil { move(&p, "at") } else if !stays { p["at"] = [middle.0, middle.1] }
                    shift(&p, "radius", "strength")
                    times(&p, by: scale, "radius", "width")
                    times(&p, by: intensity, "strength")
                    if let colors { p["colors"] = colors }
                }
                for (key, param) in own.renamed(template["camera"] as? Item ?? [:], suffix) as? Item ?? [:] {
                    let rows = (param as? Item)?["curve"] as? [[Any]] ?? []
                    camera[key, default: []] += rows.map { $0.isEmpty ? $0 : [sum($0[0])] + $0.dropFirst() }
                }
                each(template["fx"], into: "fx") { fx, written in
                    fx["start"] = sum(fx["start"])
                    put(&fx, "at", written: written["at"])
                    if scale != 1 { fx["scale"] = (asDouble(fx["scale"]) ?? 1) * scale }
                    dim(&fx, "intensity", default: 1)
                    if let colors { fx["colors"] = colors }
                }
                each(template["layers"], into: "visual.layers") { layer, written in
                    if var emitter = layer["emitter"] as? Item {
                        if emitter["type"] as? String == "point" { put(&emitter, "at", written: (written["emitter"] as? Item)?["at"]) } else if moves, emitter["type"] as? String == "area" {
                            for (key, d) in [("x", dx), ("y", dy)] {
                                if let v = asDouble(emitter[key]) { emitter[key] = [v + d] } else if let span = pair(emitter[key]) { emitter[key] = [span.0 + d, span.1 + d] }
                            }
                        }
                        layer["emitter"] = emitter
                    }
                    if var timing = layer["timing"] as? Item {
                        timing["start"] = sum(timing["start"])
                        layer["timing"] = timing
                    }
                    if scale != 1 {
                        if let size = asDouble(layer["size"]) { layer["size"] = size * scale } else if let size = pair(layer["size"]) { layer["size"] = [size.0 * scale, size.1 * scale] }
                    }
                    if let colors { layer["colors"] = colors }
                }
                each(template["lights"], into: "visual.lights") { light, written in
                    light["start"] = sum(light["start"])
                    when(&light, "end")
                    shift(&light, "intensity", "radius")
                    put(&light, "at", written: written["at"])
                    if let colors { light["color"] = colors[0] }
                }
                let washes = template["washes"] as? Item
                for key in ["vignettes", "flashes", "shakes"] {
                    each(washes?[key], into: "visual.washes.\(key)") { wash, _ in
                        wash["t"] = sum(wash["t"])
                        if key == "flashes" { dim(&wash, "strength") }
                        if key == "shakes" { times(&wash, by: intensity, "amplitude") }
                    }
                }
                each(template["audio"], into: "audio") { ev, written in
                    ev["t"] = sum(ev["t"])
                    if var loop = ev["loop"] as? Item {
                        loop["until"] = sum(loop["until"])
                        ev["loop"] = loop
                    }
                    bend(&ev, "gain", "pan", "pitch", "cutoff")
                    if ev["at"] != nil { put(&ev, "at", written: written["at"]) } else if let at, ev["x"] == nil, (ev["curves"] as? Item)?["pan"] == nil, let x = pair(at)?.0 { ev["x"] = x }
                    dim(&ev, "gain")
                }
                each(template["haptics"], into: "haptics") { ev, _ in
                    ev["t"] = sum(ev["t"])
                    bend(&ev, "intensity", "sharpness")
                    if intensity != 1, let range = ev["intensity"] as? [Any] {
                        ev["intensity"] = range.map { asDouble($0).map(dim) ?? $0 }
                    } else { dim(&ev, "intensity") }
                }
            }
        }

        for (path, items) in lists where path != "audio" && path != "haptics" { append(items, at: path.split(separator: ".").map(String.init)[...], to: &json) }
        if let events = lists["audio"] { append([["role": "impact", "events": events]], at: ["audio", "tracks"], to: &json) }
        if let events = lists["haptics"] { append([["events": events]], at: ["haptics", "tracks"], to: &json) }
        if !camera.isEmpty {
            var stage = json["stage"] as? Item ?? [:], rig = stage["camera"] as? Item ?? [:]
            for (key, rows) in camera {
                let base: [[Any]]
                if let value = asDouble(rig[key]) { base = [[0.0, value]] } else if rig[key] == nil { base = [] } else if let own = (rig[key] as? Item)?["curve"] as? [[Any]] { base = own } else { continue }
                rig[key] = ["curve": base + rows]
            }
            stage["camera"] = rig
            json["stage"] = stage
        }
        return json
    }

    private static func append(_ items: [Item], at path: ArraySlice<String>, to holder: inout Item) {
        guard let key = path.first else { return }
        if path.count == 1 { holder[key] = (holder[key] as? [Any] ?? []) + items; return }
        var inner = holder[key] as? Item ?? [:]
        append(items, at: path.dropFirst(), to: &inner)
        holder[key] = inner
    }

    private static func pair(_ any: Any?) -> (Double, Double)? {
        guard let list = any as? [Any], list.count == 2, let a = asDouble(list[0]), let b = asDouble(list[1]) else { return nil }
        return (a, b)
    }

    /// `{ "beat": n }` as a moment and `{ "beats": n }` as a length, in seconds (`timeline.tempo`). In a template, beats count
    /// from the start of its copy. Counting without a tempo is reported by `templateProblems`.
    private struct BeatCount {
        private let beat: Double, offset: Double

        init?(_ json: Item) {
            guard let tempo = (json["timeline"] as? Item)?["tempo"] as? Item, let bpm = asDouble(tempo["bpm"]), bpm > 0 else { return nil }
            (beat, offset) = (60 / bpm, asDouble(tempo["offset"]) ?? 0)
        }

        func apply(to json: Item) -> Item {
            var out: Item = [:]
            for (key, value) in json { out[key] = seconds(value, from: key == "templates" ? 0 : offset) }
            return out
        }

        private func seconds(_ value: Any, from start: Double) -> Any {
            if let list = value as? [Any] { return list.map { seconds($0, from: start) } }
            guard let item = value as? Item else { return value }
            if let n = asDouble(item["beat"]) { return max(0, start + n * beat + (asDouble(item["offset"]) ?? 0)) }
            if let n = asDouble(item["beats"]) { return n * beat }
            return item.mapValues { seconds($0, from: start) }
        }
    }

    /// What a template calls its own: characters, events and curves. Each later copy gets names of its own (`hero`, `hero_2`, …).
    private struct OwnNames {
        /// Marks an event of the template's own until its time is worked out.
        static let mark = "own"
        private var characters = Set<String>(), events = Set<String>(), heads = Set<String>(), curves = Set<String>()

        init(_ template: Item) {
            characters = Set((template["characters"] as? [Item] ?? []).compactMap { $0["id"] as? String })
            heads = Set((template["actions"] as? [Item] ?? []).compactMap { $0["id"] as? String })
            curves = Set(((template["passes"] as? [Item] ?? []) + (template["shapes"] as? [Item] ?? [])).compactMap { $0["name"] as? String })
            collect(template)
            heads.formUnion(events)
        }

        private mutating func collect(_ value: Any) {
            if let list = value as? [Any] { for item in list { collect(item) } }
            guard let item = value as? Item else { return }
            for (key, value) in item { if key == "emits", let event = value as? String { events.insert(event) } else { collect(value) } }
        }

        private func split(_ event: String) -> (head: String, tail: String)? {
            guard let dot = event.lastIndex(of: "."), heads.contains(String(event[..<dot])) else { return nil }
            return (String(event[..<dot]), String(event[event.index(after: dot)...]))
        }

        func owns(_ event: String) -> Bool { events.contains(event) || split(event) != nil }

        /// A place on one of the template's own characters or events moves with it.
        func holds(_ place: Any?) -> Bool {
            guard let place = place as? Item else { return false }
            return (place["character"] as? String).map(characters.contains) == true || (place["event"] as? String).map(owns) == true
        }

        func renamed(_ value: Any, _ suffix: String, key: String = "") -> Any {
            func other(_ id: String) -> String { characters.contains(id) ? id + suffix : id }
            if let list = value as? [Any] {
                return list.map { item -> Any in if key == "actors", let id = item as? String { return other(id) } else { return renamed(item, suffix) } }
            }
            if let item = value as? Item {
                var out: Item = [:]
                for (key, value) in item { out[key] = key == "params" ? value : renamed(value, suffix, key: key) }
                if let event = item["on"] as? String, owns(event) { out[Self.mark] = true }
                return out
            }
            guard let name = value as? String else { return value }
            switch key {
            case "character", "actor", "target", "from": return other(name)
            case "emits": return name + suffix
            case "on", "event":
                if events.contains(name) { return name + suffix }
                return split(name).map { "\($0.head)\(suffix).\(other($0.tail))" } ?? name
            case "ref", "name": return curves.contains(name) ? name + suffix : name
            default: return name
            }
        }
    }

    /// Adds a template item's time to its instance's start.
    ///
    /// Beats and acts are fixed in the recipe, so they become seconds here. Events are only known once the characters have been
    /// simulated, so a sum keeps its one event and carries the rest as the offset. Two events have no sum: `templateProblems`
    /// reports that. A name that does not exist is passed through for validation to report.
    private struct TemplateClock {
        private let timeline: EffectTimeline

        init(_ raw: Any?) {
            let spec: EffectTimelineSpec? = EffectRecipeV5.decodeJSON(raw)
            timeline = spec?.timeline ?? EffectTimeline()
        }

        enum Term { case seconds(Double), event(id: String, offset: Double), unknown }

        func term(_ ref: Any?) -> Term {
            guard let ref else { return .seconds(0) }
            if let t = asDouble(ref) { return .seconds(t) }
            guard let d = ref as? [String: Any] else { return .unknown }
            let offset = asDouble(d["offset"]) ?? 0
            if let on = d["on"] as? String { return .event(id: on, offset: offset) }
            if let at = d["at"] as? String {
                return (timeline.beats[at] ?? timeline.act(at)?.start).map { .seconds($0 + offset) } ?? .unknown
            }
            if let id = d["act"] as? String {
                return timeline.act(id).map { .seconds($0.start + ($0.end - $0.start) * (asDouble(d["u"]) ?? 0)) } ?? .unknown
            }
            return .unknown
        }

        func sum(_ item: Any?, _ start: Any) -> Any {
            switch (term(item), term(start)) {
            case let (.seconds(a), .seconds(b)): return max(0, a + b)
            case let (.seconds(a), .event(id, b)), let (.event(id, a), .seconds(b)): return ["on": id, "offset": a + b] as [String: Any]
            case (.unknown, _): return item ?? 0
            case (_, .unknown), (.event, .event): return start
            }
        }
    }

    private static func asDouble(_ any: Any?) -> Double? {
        if let d = any as? Double { return d }
        if let n = any as? NSNumber { return n.doubleValue }
        return nil
    }

    /// What the schema allows in each list. Templates add to the recipe's own lists, so the total is checked after expansion.
    static let expandedLimits = [
        "characters": 12, "expressions": 48, "actions": 64, "fx": 32, "visual.layers": 48, "visual.lights": 8, "visual.shapes": 16,
        "visual.passes": 6, "visual.washes.vignettes": 16, "visual.washes.flashes": 16,
        "visual.washes.shakes": 8, "audio.tracks": 8, "haptics.tracks": 4,
    ]

    /// Instances that cannot be expanded as written, and lists that grow past the schema's limits once they are.
    static func templateProblems(in raw: [String: Any], expanded: [String: Any]) -> [String] {
        var out: [String] = []
        if (raw["timeline"] as? Item)?["tempo"] == nil {
            func count(_ value: Any, _ path: String) {
                if let list = value as? [Any] { for (i, item) in list.enumerated() { count(item, "\(path)/\(i)") } }
                guard let item = value as? Item else { return }
                if asDouble(item["beat"]) != nil || asDouble(item["beats"]) != nil { out.append("\(path): counts in beats, but `timeline.tempo` is not set (S3)"); return }
                for (key, value) in item { count(value, "\(path)/\(key)") }
            }
            count(raw, "")
            out.sort()
        }
        guard let instances = raw["instances"] as? [[String: Any]], !instances.isEmpty else { return out }
        let templates = raw["templates"] as? [String: [String: Any]] ?? [:]
        let clock = TemplateClock(raw["timeline"])
        func isEvent(_ ref: Any?) -> Bool {
            if case .event = clock.term(ref) { return true }
            return false
        }
        func times(_ any: Any?) -> [Any] {
            if let list = any as? [Any] { return list.flatMap(times) }
            guard let d = any as? [String: Any] else { return [] }
            return d.flatMap { key, value in
                if key == "curve" { return (value as? [[Any]] ?? []).compactMap(\.first) }
                return ["start", "end", "t", "until", "delay", "release"].contains(key) && !(value is [Any]) ? [value] : times(value)
            }
        }
        for (i, instance) in instances.enumerated() {
            let name = instance["template"] as? String ?? ""
            guard let template = templates[name] else {
                out.append("/instances/\(i)/template: unknown template `\(name)` (S21)")
                continue
            }
            let own = OwnNames(template)
            for (key, param) in template["camera"] as? Item ?? [:] where (param as? Item)?["curve"] == nil {
                out.append("/templates/\(name)/camera/\(key): a template moves the camera with a `curve`; a fixed value belongs in `stage.camera` (S21)")
            }
            for (key, param) in ((raw["stage"] as? Item)?["camera"] as? Item ?? [:]) where (param as? Item)?["ref"] != nil && (template["camera"] as? Item)?[key] != nil {
                out.append("/stage/camera/\(key): a template cannot add to a camera value that refs another curve (S21)")
            }
            if isEvent(instance["start"]), times(template).contains(where: { isEvent($0) && (($0 as? Item)?["on"] as? String).map(own.owns) == false }) {
                out.append("/instances/\(i)/start: starts on an event, but `\(name)` also times an item by an event (S21)")
            }
        }
        for (path, limit) in expandedLimits.sorted(by: { $0.key < $1.key }) {
            let list = path.split(separator: ".").reduce(expanded as Any?) { ($0 as? [String: Any])?[String($1)] } as? [Any] ?? []
            if list.count > limit { out.append("/instances: expand `\(path)` to \(list.count) entries, above the limit of \(limit) (S21)") }
        }
        for (key, param) in (expanded["stage"] as? Item)?["camera"] as? Item ?? [:] {
            let keys = ((param as? Item)?["curve"] as? [Any] ?? []).count
            if keys > 32 { out.append("/instances: expand `stage.camera.\(key)` to \(keys) keys, above the limit of 32 (S21)") }
        }
        for (path, list) in [("audio", "audio"), ("haptics", "haptics")].map({ ($0.0, (expanded[$0.1] as? [String: Any])?["tracks"] as? [[String: Any]] ?? []) }) {
            for count in list.map({ ($0["events"] as? [Any])?.count ?? 0 }) where count > 64 {
                out.append("/instances: expand `\(path)` to a track of \(count) events, above the limit of 64 (S21)")
            }
        }
        return out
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
        stage.script.camera?.parallax = cam.depth?.resolve(timeline, named: stage.namedCurves, unit: 1.0)
        if cam.focus != nil || cam.aperture != nil {
            stage.script.camera?.focus = .init(depth: cam.focus?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.5),
                                               aperture: cam.aperture?.resolve(timeline, named: stage.namedCurves, unit: 1.0) ?? .constant(0.5))
        }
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
            let seed = EffectNoise.derive(stage.seed, 0xA400_0000 ^ UInt64(idx))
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
                Self.tag(fragments: grid * grid, like: track, &stage)
                // Crisp flash & sparkle accent at shatter moment
                stage.light(.init(
                    kind: .flash, color: EffectColor(red: 1, green: 0.96, blue: 0.88),
                    origin: origin, velocity: .zero, delay: burstTime, life: 0.12, size: 75 * s * act.intensity
                ))

            case .fxAssemble:
                compileAssembly(act, start: startT, track: track, baseSide: baseEmojiSide, into: &stage, unit: unit)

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
