#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

extension EffectRecipeV5 {
    /// The rules that are about what the recipe *says*, checked on its JSON: parsing drops a name it does not know and clamps a
    /// number that is too large, so by then there is nothing left to refuse. `problems` checks the rest on the parsed recipe.
    ///
    /// Mirrors `validateSemantics` in `tools/spec-check/src/semantic.mjs`, rule for rule and path for path;
    /// `spec/conformance/expressive/scene-rules.json` holds both to the same verdicts. Three findings of the reference are left
    /// to authoring, because the show still plays as written or as close as this runtime can: content past the five second cap
    /// (S12, clamped here, and the reference can only estimate it), a capability used without being declared (S13), and
    /// mistakes in a template that no instance plays.
    static func ruleProblems(in json: [String: Any], source: [String: Any], events: Set<String>) -> [String] {
        var rules = RecipeRules(json: json, events: events)
        rules.checkTimeline()
        rules.checkVisual()
        rules.checkActions()
        rules.checkAudio()
        rules.checkHaptics()
        rules.checkInteraction()
        rules.checkVariation()
        rules.checkText(of: source)
        rules.checkOwnership(of: source)
        return rules.problems
    }
}

private struct RecipeRules {
    typealias Item = [String: Any]

    private(set) var problems: [String] = []
    private let json: Item, visual: Item
    private let events: Set<String>, characters: Set<String>, acts: Set<String>, labels: Set<String>, curves: Set<String>

    init(json: Item, events: Set<String>) {
        self.json = json
        self.events = events
        visual = json["visual"] as? Item ?? [:]
        let timeline = json["timeline"] as? Item
        func names(_ list: Any?, _ key: String) -> Set<String> { Set((list as? [Item] ?? []).compactMap { $0[key] as? String }) }
        characters = names(json["characters"], "id")
        acts = names(timeline?["acts"], "id")
        labels = acts.union(names(timeline?["beats"], "id"))
        // A pass registers its `radius` and a ring its `size`; no other shape has a curve to share.
        curves = names(visual["passes"], "name").union(names((visual["shapes"] as? [Item])?.filter { $0["shape"] as? String == "ring" }, "name"))
    }

    // MARK: Shared checks

    private mutating func report(_ rule: String, _ path: String, _ message: String) { problems.append("\(path): \(message) (\(rule))") }

    private mutating func need(_ id: String, _ path: String, _ what: String) {
        if !EffectCapabilities.known.contains(id) { report("S1", path, "unknown \(what) `\(id.split(separator: ".").dropFirst().joined(separator: "."))`") }
    }

    private func num(_ raw: Any?) -> Double? { EffectRecipeV5.num(raw) }

    private func high(_ span: Any?) -> Double? { num(span) ?? (span as? [Any])?.compactMap(num).max() }

    private mutating func time(_ raw: Any?, _ path: String) {
        guard let ref = raw as? Item else { return }
        if let on = ref["on"] as? String {
            if !events.contains(on) { report("S20", path, "unknown event `\(on)`") }
        } else if let at = ref["at"] as? String {
            if !labels.contains(at) { report("S3", path, "unknown beat `\(at)`") }
        } else if let act = ref["act"] as? String, !acts.contains(act) { report("S3", path, "unknown act `\(act)`") }
    }

    private mutating func param(_ raw: Any?, _ path: String) {
        guard let param = raw as? Item else { return }
        if let name = param["ref"] as? String {
            if !curves.contains(name) { report("S3", path, "refs unknown curve `\(name)`") }
        } else {
            for (i, row) in (param["curve"] as? [[Any]] ?? []).enumerated() { time(row.first, "\(path)/curve/\(i)") }
        }
    }

    private mutating func anchor(_ raw: Any?, _ path: String) {
        guard let place = raw as? Item else { return }
        if let id = place["character"] as? String, !characters.contains(id) { report("S19", path, "unknown character `\(id)`") }
        if let id = place["event"] as? String, !events.contains(id) { report("S20", path, "unknown event `\(id)`") }
    }

    // MARK: Timeline

    mutating func checkTimeline() {
        let timeline = json["timeline"] as? Item
        for act in timeline?["acts"] as? [Item] ?? [] {
            if let start = num(act["start"]), let end = num(act["end"]), end < start { report("S4", "/timeline/acts/\(act["id"] as? String ?? "")", "act ends before it starts") }
        }
        // Sound and touch are scheduled in show time; a remap would move the picture off their beats.
        let timed = [("audio", ["cues", "motifs", "tracks"]), ("haptics", ["beats", "tracks"])]
            .contains { block, lists in lists.contains { ((json[block] as? Item)?[$0] as? [Any])?.isEmpty == false } }
        if (timeline?["remap"] as? [Any])?.isEmpty == false, timed { report("S10", "/timeline/remap", "audio and haptics cannot be combined with a time remap") }
        guard let loop = (json["stage"] as? Item)?["loop"] as? Item, let from = num(loop["from"]), let to = num(loop["to"]), let times = num(loop["times"]) else { return }
        if to - from < EffectScript.Loop.shortest - 1e-9 { report("S4", "/stage/loop", "a part that repeats lasts at least \(EffectScript.Loop.shortest) s") }
        if (to - from) * (times - 1) > EffectScript.Loop.longest + 1e-9 { report("S4", "/stage/loop", "repeats add at most \(EffectScript.Loop.longest) s") }
        if (timeline?["remap"] as? [Any])?.isEmpty == false { report("S10", "/stage/loop", "a loop cannot be combined with a time remap") }
    }

    // MARK: Visual

    mutating func checkVisual() {
        if json["visual"] == nil, characters.isEmpty, (json["fx"] as? [Any] ?? []).isEmpty {
            report("S18", "/", "a recipe must define at least one of `characters`, `fx`, or `visual`")
        }
        for (i, layer) in (visual["layers"] as? [Item] ?? []).enumerated() { check(layer, "/visual/layers/\(i)") }
        for (i, field) in (visual["fields"] as? [Item] ?? []).enumerated() {
            if let layer = field["layer"] as? Item { check(layer, "/visual/fields/\(i)/layer") }
        }
        for (i, block) in (visual["environment"] as? [Item] ?? []).enumerated() {
            let path = "/visual/environment/\(i)"
            if let layer = block["layer"] as? Item { check(layer, "\(path)/layer") }
            else if block["kind"] as? String == "accumulate" { report("S5", path, "`accumulate` needs a `layer`") }
            time(block["delay"], "\(path)/delay")
            param(block["strength"], "\(path)/strength")
        }
        for (i, shape) in (visual["shapes"] as? [Item] ?? []).enumerated() {
            let path = "/visual/shapes/\(i)"
            time(shape["delay"], "\(path)/delay")
            time(shape["release"], "\(path)/release")
            if shape["shape"] as? String == "morph", shape["points"] == nil || shape["target"] == nil { report("S5", path, "`morph` needs `points` and `target`") }
        }
        for (i, pass) in (visual["passes"] as? [Item] ?? []).enumerated() {
            time(pass["start"], "/visual/passes/\(i)/start")
            time(pass["end"], "/visual/passes/\(i)/end")
        }
    }

    /// A layer's names, and the parts that only go with some shapes and emitters.
    private mutating func check(_ layer: Item, _ path: String, touch: Bool = false) {
        let shape = layer["shape"] as? String ?? "", kind = String(shape.prefix { $0 != "." })
        need("shape.\(shape)", "\(path)/shape", "shape")
        if let plane = layer["layer"] as? String, EffectRecipe.kinds[kind] != nil, EffectRecipe.drawable[plane]?.contains(kind) != true {
            report("S2", "\(path)/layer", "`\(kind)` is not drawn on the `\(plane)` layer")
        }
        if let material = layer["material"] as? String { need("material.\(material)", "\(path)/material", "material") }
        if kind == "emblem" { report("S18", "\(path)/shape", "deprecated `shape.emblem.*` clip-art is forbidden (ADR-0030)") }
        if kind == "emblem", shape == kind { report("S5", "\(path)/shape", "`emblem` needs a variant") }

        let emitter = (layer["emitter"] as? Item)?["type"] as? String, velocity = layer["velocity"] as? Item ?? [:]
        let orbits = (layer["motion"] as? Item)?["type"] as? String == "orbit"
        if emitter == "touch", !touch { report("S5", "\(path)/emitter", "`touch` emitters are only valid in interaction layers") }
        if emitter == "area" {
            if kind == "beam" || orbits { report("S5", "\(path)/emitter", "`\(kind == "beam" ? "beam" : "orbit")` needs a point emitter") }
            if velocity["speed"] != nil || velocity["angle"] != nil { report("S5", "\(path)/velocity", "area emitters take velocity `x`/`y`, not `speed`/`angle`") }
        } else if velocity["x"] != nil || velocity["y"] != nil {
            report("S5", "\(path)/velocity", "point and touch emitters take `speed`/`angle`, not `x`/`y`")
        }
        if kind == "stroke", layer["stroke"] == nil { report("S5", path, "`stroke` needs `stroke.points`") }
        for (key, only) in [("stroke", "stroke"), ("beam", "beam"), ("entrance", "emblem"), ("glyphs", "glyph")] where layer[key] != nil && kind != only {
            report("S5", "\(path)/\(key)", "`\(key)` is only for `\(only)` layers")
        }
        if kind == "glyph", (layer["glyphs"] as? [Any] ?? []).isEmpty, (visual["glyphs"] as? [Any] ?? []).isEmpty {
            report("S5", path, "`glyph` shape without `visual.glyphs` or the layer's own `glyphs`")
        }
        if touch, (layer["modifiers"] as? Item)?["depth"] != nil { report("S5", "\(path)/modifiers/depth", "`depth` is for stage layers, not interaction layers") }
        time((layer["timing"] as? Item)?["start"], "\(path)/timing/start")
    }

    // MARK: Actions

    /// How long a chain of actions, each waiting for the last, may be.
    mutating func checkActions() {
        var producer: [String: String] = [:], waits: [(node: String, event: String)] = []
        for (i, act) in (json["actions"] as? [Item] ?? []).enumerated() {
            let id = act["id"] as? String, node = id ?? "#\(i)"
            if let id { for moment in ["start", "peak", "end"] { producer["\(id).\(moment)"] = node } }
            if let event = act["emits"] as? String { producer[event] = node }
            if let event = (act["start"] as? Item)?["on"] as? String { waits.append((node, event)) }
        }
        let next = Dictionary(waits.map { ($0.node, $0.event) }) { $1 }
        for (start, _) in waits {
            var seen: Set<String> = [start], node = start, depth = 0
            // A loop is reported by `EventGraph`.
            while let event = next[node], let before = producer[event], seen.insert(before).inserted {
                (node, depth) = (before, depth + 1)
                if depth > 8 { report("S20", "/actions", "event dependency chain exceeds depth limit (8) at `\(event)`"); break }
            }
        }
    }

    // MARK: Sound and touch

    mutating func checkAudio() {
        let audio = json["audio"] as? Item
        for (i, cue) in (audio?["cues"] as? [Item] ?? []).enumerated() {
            need("audio.sound.\(cue["sound"] as? String ?? "")", "/audio/cues/\(i)/sound", "sound")
            time(cue["t"], "/audio/cues/\(i)/t")
        }
        for (i, motif) in (audio?["motifs"] as? [Item] ?? []).enumerated() { need("audio.sound.\(motif["sound"] as? String ?? "")", "/audio/motifs/\(i)/sound", "sound") }
        each(audio, "/audio") { rules, event, path in
            rules.time(event["t"], "\(path)/t")
            rules.time((event["loop"] as? Item)?["until"], "\(path)/loop/until")
            rules.anchor(event["at"], "\(path)/at")
            let curves = event["curves"] as? Item ?? [:]
            for key in curves.keys.sorted() { rules.param(curves[key], "\(path)/curves/\(key)") }
            if event["at"] != nil, event["x"] != nil || curves["pan"] != nil { rules.report("S5", "\(path)/at", "say where it is once: `at`, `x` or `curves.pan`") }
            let sounds = [event["sound"] as? String].compactMap { $0 } + (event["variants"] as? [Item] ?? []).compactMap { $0["sound"] as? String }
            if sounds.isEmpty { rules.report("S5", path, "event has no `sound` or `variants`") }
            for sound in sounds { rules.need("audio.sound.\(sound)", path, "sound") }
            if let pitch = (event["pitch"] as? [Any])?.compactMap(rules.num), pitch.count == 2, pitch[1] / max(pitch[0], 1e-6) > 1 + 2 * EffectRecipe.maxPitchJitter + 1e-9 {
                rules.report("S8", "\(path)/pitch", "pitch range too wide")
            }
            rules.jitter(event["timingJitter"], EffectRecipe.maxTimingJitter, "\(path)/timingJitter")
            rules.jitter(event["gainJitter"], EffectRecipe.maxGainJitter, "\(path)/gainJitter")
        }
    }

    mutating func checkHaptics() {
        let haptics = json["haptics"] as? Item
        for (i, beat) in (haptics?["beats"] as? [Item] ?? []).enumerated() {
            need("haptic.\(beat["kind"] as? String ?? "")", "/haptics/beats/\(i)/kind", "haptic kind")
            time(beat["t"], "/haptics/beats/\(i)/t")
        }
        var energy = 0.0
        each(haptics, "/haptics") { rules, event, path in
            let kind = event["kind"] as? String ?? "", lasts = EffectRecipe.continuousTouch.contains(kind)
            rules.time(event["t"], "\(path)/t")
            rules.need("haptic.\(kind)", "\(path)/kind", "haptic kind")
            if let curves = event["curves"] as? Item {
                for key in curves.keys.sorted() { rules.param(curves[key], "\(path)/curves/\(key)") }
                if !lasts { rules.report("S5", "\(path)/curves", "a `\(kind)` is over at once; only `swell`, `pulse`, `rumble` and `ramp` last") }
            }
            if kind == "impact", let style = event["style"] as? String { rules.need("haptic.style.\(style)", "\(path)/style", "impact style") }
            rules.jitter(event["timingJitter"], EffectRecipe.maxTimingJitter, "\(path)/timingJitter")
            if lasts, event["optional"] as? Bool != true { energy += (rules.high(event["intensity"]) ?? 0.6) * (rules.num(event["duration"]) ?? 0.3) }
        }
        // What repeats is felt each time.
        energy *= num(((json["stage"] as? Item)?["loop"] as? Item)?["times"]) ?? 1
        if energy > EffectRecipe.hapticComfortBudget + 1e-9 { report("S9", "/haptics", "continuous haptic energy \(energy) exceeds the comfort budget \(EffectRecipe.hapticComfortBudget)") }
    }

    /// Every event of a block's tracks, at its own path.
    private mutating func each(_ block: Item?, _ path: String, _ check: (inout RecipeRules, Item, String) -> Void) {
        for (ti, track) in (block?["tracks"] as? [Item] ?? []).enumerated() {
            for (ei, event) in (track["events"] as? [Item] ?? []).enumerated() { check(&self, event, "\(path)/tracks/\(ti)/events/\(ei)") }
        }
    }

    private mutating func jitter(_ raw: Any?, _ most: Double, _ path: String) {
        if let value = num(raw), value > most { report("S8", path, "jitter above \(most)") }
    }

    // MARK: Interaction and variation

    mutating func checkInteraction() {
        for (i, rule) in (json["interaction"] as? [Item] ?? []).enumerated() {
            let path = "/interaction/\(i)"
            if let sound = rule["sound"] as? String { need("audio.sound.\(sound)", "\(path)/sound", "sound") }
            if let layer = rule["layer"] as? Item { check(layer, "\(path)/layer", touch: true) }
            else if rule["sound"] == nil, rule["haptic"] == nil { report("S5", path, "interaction does nothing") }
        }
    }

    /// A recipe may ask for less than the ceilings, never more.
    mutating func checkVariation() {
        guard let variation = json["variation"] as? Item else { return }
        if let profile = variation["profile"] as? String { need("variation.profile.\(profile)", "/variation/profile", "variation profile") }
        let most = EffectVariationProfile.ceilings
        if let energy = (variation["energy"] as? [Any])?.compactMap(num), energy.count == 2,
           energy[0] > energy[1] || energy[0] < most.energy[0] || energy[1] > most.energy[1] {
            report("S11", "/variation/energy", "energy must be an ordered range inside \(most.energy)")
        }
        for (key, ceiling) in [("eventJitter", most.eventJitter), ("hue", most.hue), ("warmth", most.warmth), ("wind", most.wind),
                               ("flicker", most.flicker), ("flickerRate", most.flickerRate)] {
            if let value = num(variation[key]), value > ceiling { report("S11", "/variation/\(key)", "\(value) is above the ceiling \(ceiling)") }
        }
        // The jitter of every sound and touch event that states none, under the same bounds.
        jitter(variation["pitch"], EffectRecipe.maxPitchJitter, "/variation/pitch")
        jitter(variation["timing"], EffectRecipe.maxTimingJitter, "/variation/timing")
        jitter(variation["gain"], EffectRecipe.maxGainJitter, "/variation/gain")
    }

    // MARK: Data only, attribution and lineage

    /// Recipes are data, and name nobody directly.
    mutating func checkText(of source: Item) {
        let meta = source["meta"] as? Item ?? [:]
        var texts: [(String, Any?)] = [("/id", source["id"]), ("/meta/name", meta["name"]), ("/meta/summary", meta["summary"])]
        texts += (meta["tags"] as? [Any] ?? []).enumerated().map { ("/meta/tags/\($0)", $1) }
        texts += (source["characters"] as? [Item] ?? []).enumerated().map { ("/characters/\($0)/role", $1["role"]) }
        for case let (path, text as String) in texts {
            // A character that every match contains is looked for first: almost no text gets as far as a pattern.
            if text.contains(where: { $0 == ":" || $0 == "<" }), RecipeSchemaValidator.matches(text, pattern: #"(?i)(?:https?://|file://|javascript:|<script\b)"#) {
                report("S2", path, "recipes are data only: URLs and script tags are forbidden")
            }
            if text.contains("@"), RecipeSchemaValidator.matches(text, pattern: #"(?:^|\s)(?:@[^\s:]+:[^\s]+|[^\s@]+@[^\s@]+\.[^\s@]+)"#) {
                report("S16", path, "direct identifiers (emails or Matrix IDs) are forbidden in recipes")
            }
        }
    }

    mutating func checkOwnership(of source: Item) {
        let meta = source["meta"] as? Item ?? [:], lineage = meta["lineage"] as? [Item] ?? [], author = meta["author"] as? Item
        // S15: distinct ancestors, never the recipe itself, and the parent and root hashes agree with them.
        var seen = Set<String>()
        for (i, entry) in lineage.enumerated() {
            let id = entry["id"] as? String ?? "", key = "\(id)@\(num(entry["revision"]) ?? 0)"
            if !seen.insert(key).inserted { report("S15", "/meta/lineage/\(i)", "ancestor `\(id)` appears twice") }
            if id == source["id"] as? String { report("S15", "/meta/lineage/\(i)", "a recipe cannot list itself as an ancestor") }
        }
        let parent = lineage.last, hash = parent?["hash"] as? String, root = parent?["rootHash"] as? String ?? hash
        if meta["parentHash"] as? String != hash { report("S15", "/meta/parentHash", parent == nil ? "an original has no parentHash" : "must equal the last lineage entry's hash") }
        if meta["rootHash"] as? String != root { report("S15", "/meta/rootHash", parent == nil ? "an original has no rootHash" : "must equal the parent's rootHash (or its hash when the parent is an original)") }
        // S16: attribution is present, pseudonymous and well-formed.
        if author == nil, !lineage.isEmpty || meta["sharing"] != nil { report("S16", "/meta/author", "a shared or derived recipe must name its author") }
        check(creator: author, "/meta/author")
        for (i, entry) in lineage.enumerated() { check(creator: entry["author"] as? Item, "/meta/lineage/\(i)/author") }
        // S17: deriving from someone else's recipe needs that recipe to have been public.
        for (i, entry) in lineage.enumerated() where entry["permission"] as? String != "public" {
            let deriver = i + 1 < lineage.count ? lineage[i + 1]["author"] as? Item : author
            if !same(entry["author"] as? Item, deriver) { report("S17", "/meta/lineage/\(i)/permission", "only public recipes by others may be remixed") }
        }
    }

    private mutating func check(creator: Item?, _ path: String) {
        guard let creator else { return }
        let kind = creator["kind"] as? String ?? "", id = creator["id"] as? String
        if (kind == "anonymous") != (id == nil) { report("S16", path, kind == "anonymous" ? "anonymous attribution carries no id" : "a \(kind) attribution needs an id") }
        if kind == "creator", let id, !RecipeSchemaValidator.matches(id, pattern: "^cr_[0-9a-z]{26}$") { report("S16", path, "creator ids must be pseudonymous Creator IDs (cr_ + 26 base32 characters)") }
    }

    private func same(_ a: Item?, _ b: Item?) -> Bool {
        guard let a, let b, let kind = a["kind"] as? String, kind != "anonymous" else { return false }
        return kind == b["kind"] as? String && a["id"] as? String == b["id"] as? String
    }
}
