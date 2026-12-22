#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

extension EffectRecipeV5 {
    /// Validates S18 (emoji identity), S19 (library capability & character refs), and S20 (known events).
    package var problems: [String] {
        var out = parseProblems
        var seen = Set<String>()
        for (i, ch) in characters.enumerated() {
            if !seen.insert(ch.id).inserted {
                out.append("/characters/\(i)/id: duplicate character id `\(ch.id)` (S18)")
            }
            if !EmojiLibrary.isSingleNativeEmoji(ch.emoji) {
                out.append("/characters/\(i)/emoji: `\(ch.emoji)` is not a single native emoji grapheme cluster (S18)")
            }
            if ch.at.count != 2 {
                out.append("/characters/\(i)/at: must have [x, y]")
            }
            for (ki, kf) in (ch.keyframes ?? []).enumerated() {
                if let swap = kf.emoji, !EmojiLibrary.isSingleNativeEmoji(swap) {
                    out.append("/characters/\(i)/keyframes/\(ki)/emoji: `\(swap)` is not a single native emoji (S18)")
                }
            }
        }
        func checkGlyphs(_ glyphs: [String], at path: String) {
            for (i, glyph) in glyphs.enumerated() where !EmojiLibrary.isSingleNativeEmoji(glyph) {
                out.append("\(path)/\(i): `\(glyph)` is not a single native emoji (S18)")
            }
        }
        checkGlyphs(visualGlyphs, at: "/visual/glyphs")
        var knownEvents = Set(timedEvents.map(\.id)).union(observedEvents.flatMap(\.events))
        for act in actions {
            if let aid = act.id {
                knownEvents.insert("\(aid).start")
                knownEvents.insert("\(aid).peak")
                knownEvents.insert("\(aid).end")
            }
            if let emit = act.emits { knownEvents.insert(emit) }
        }
        let line = timeline?.timeline ?? EffectTimeline()
        if let timeline {
            let actIDs = Set((timeline.acts ?? []).map(\.id))
            for beat in timeline.beats ?? [] where actIDs.contains(beat.id) {
                out.append("/timeline/beats/\(beat.id): beat and act share the label `\(beat.id)` (S4)")
            }
            if !line.remap.isEmpty, (!audioCues.isEmpty || !hapticEvents.isEmpty) {
                out.append("/timeline/remap: audio and haptics cannot be combined with a time remap (S10)")
            }
        }
        if let space = stageSpace, EffectRecipe.spaces[space] == nil {
            out.append("/stage/space: unknown acoustic space `\(space)`")
        }
        /// Curves another block can `ref`: a pass registers its `radius`, a ring its `size`.
        let named = Set(visualPasses.compactMap(\.name) + visualShapes.filter { $0.shape == .ring }.compactMap(\.name))
        func checkTimeRef(_ ref: RecipeTimeRef, at path: String) {
            switch ref {
            case .seconds: break
            case let .event(eid, _):
                if !knownEvents.contains(eid) { out.append("\(path): unknown event `\(eid)` (S20)") }
            case let .beat(bid, _):
                if line.beats[bid] == nil && line.act(bid) == nil { out.append("\(path): unknown beat `\(bid)` (S3)") }
            case let .act(aid, _):
                if line.act(aid) == nil { out.append("\(path): unknown act `\(aid)` (S3)") }
            }
        }
        func checkParam(_ param: EffectParam?, at path: String) {
            switch param {
            case nil, .number: break
            case let .ref(name, _): if !named.contains(name) { out.append("\(path): refs unknown curve `\(name)` (S3)") }
            case let .curve(rows): for (i, row) in rows.enumerated() { checkTimeRef(RecipeTimeRef(row.0), at: "\(path)/curve/\(i)") }
            }
        }
        for (i, ch) in characters.enumerated() {
            if let start = ch.start { checkTimeRef(start, at: "/characters/\(i)/start") }
            for (ki, kf) in (ch.keyframes ?? []).enumerated() { checkTimeRef(kf.t, at: "/characters/\(i)/keyframes/\(ki)/t") }
        }
        if let stageCamera {
            for (key, param) in stageCamera.params { checkParam(param, at: "/stage/camera/\(key)") }
        }
        for (i, act) in actions.enumerated() {
            if InteractionActionKind(rawValue: act.kind) == nil {
                out.append("/actions/\(i)/kind: unknown interaction action `\(act.kind)` (S19)")
            }
            if let missing = InteractionSolver.missingCast(act) {
                out.append("/actions/\(i): `\(act.kind)` needs \(missing), or it moves nobody (S19)")
            }
            for cid in [act.actor, act.target, act.from].compactMap({ $0 }) + act.actors where !seen.contains(cid) {
                out.append("/actions/\(i): unknown character `\(cid)` (S19)")
            }
            checkTimeRef(act.start, at: "/actions/\(i)/start")
        }
        for (i, ex) in expressions.enumerated() {
            if !seen.contains(ex.character) {
                out.append("/expressions/\(i)/character: unknown character `\(ex.character)` (S19)")
            }
            if ExpressionKind(rawValue: ex.expression) == nil {
                out.append("/expressions/\(i)/expression: unknown expression `\(ex.expression)` (S19)")
            }
            checkTimeRef(ex.start, at: "/expressions/\(i)/start")
            if let swap = ex.glyphSwap, !EmojiLibrary.isSingleNativeEmoji(swap) {
                out.append("/expressions/\(i)/glyphSwap: `\(swap)` is not a single native emoji (S18)")
            }
            if let ov = ex.overlayEmoji, !EmojiLibrary.isSingleNativeEmoji(ov) {
                out.append("/expressions/\(i)/overlayEmoji: `\(ov)` is not a single native emoji (S18)")
            }
        }
        for (i, item) in fx.enumerated() {
            if FXKind(rawValue: item.fx) == nil {
                out.append("/fx/\(i)/fx: unknown FX preset `\(item.fx)` (S19)")
            }
            if case let .character(cid, _, _) = item.at, !seen.contains(cid) {
                out.append("/fx/\(i)/at: unknown character `\(cid)` (S19)")
            }
            if case let .event(eid, _, _) = item.at, !knownEvents.contains(eid) {
                out.append("/fx/\(i)/at: unknown event `\(eid)` (S20)")
            }
            if case let .character(cid, _, _) = item.target, !seen.contains(cid) {
                out.append("/fx/\(i)/target: unknown character `\(cid)` (S19)")
            }
            if case let .event(eid, _, _) = item.target, !knownEvents.contains(eid) {
                out.append("/fx/\(i)/target: unknown event `\(eid)` (S20)")
            }
            checkTimeRef(item.start, at: "/fx/\(i)/start")
        }
        if let washes = visualWashes {
            for (i, w) in washes.vignettes.enumerated() { checkTimeRef(w.t, at: "/visual/washes/vignettes/\(i)/t") }
            for (i, w) in washes.flashes.enumerated() { checkTimeRef(w.t, at: "/visual/washes/flashes/\(i)/t") }
            for (i, s) in washes.shakes.enumerated() { checkTimeRef(s.t, at: "/visual/washes/shakes/\(i)/t") }
        }
        for (i, ref) in visualLayerEventStarts.enumerated() {
            if let ref { checkTimeRef(ref, at: "/visual/layers/\(i)/timing/start") }
        }
        func checkAnchor(_ anchor: FXAnchor, at path: String) {
            switch anchor {
            case .point: break
            case let .character(cid, _, _): if !seen.contains(cid) { out.append("\(path): unknown character `\(cid)` (S19)") }
            case let .event(eid, _, _): if !knownEvents.contains(eid) { out.append("\(path): unknown event `\(eid)` (S20)") }
            }
        }
        for (i, light) in visualLights.enumerated() {
            checkAnchor(light.at, at: "/visual/lights/\(i)/at")
            checkTimeRef(light.start, at: "/visual/lights/\(i)/start")
            if let end = light.end { checkTimeRef(end, at: "/visual/lights/\(i)/end") }
            checkParam(light.intensity, at: "/visual/lights/\(i)/intensity")
            checkParam(light.radius, at: "/visual/lights/\(i)/radius")
        }
        var forceFields = Set<String>()
        for (i, field) in visualForceFields.enumerated() {
            if !forceFields.insert(field.id).inserted { out.append("/visual/forceFields/\(i)/id: duplicate force field `\(field.id)` (S3)") }
            if let anchor = field.anchor { checkAnchor(anchor, at: "/visual/forceFields/\(i)/anchor") }
            checkParam(field.strength, at: "/visual/forceFields/\(i)/strength")
        }
        for (i, pass) in visualPasses.enumerated() {
            checkParam(pass.radius, at: "/visual/passes/\(i)/radius")
            checkParam(pass.strength, at: "/visual/passes/\(i)/strength")
            if pass.emits != nil, !Self.reaches(pass) { out.append("/visual/passes/\(i)/emits: only a pass with a `radius` can reach a character (S5)") }
            guard i < visualPassAnchors.count, let at = visualPassAnchors[i].at else { continue }
            checkAnchor(at, at: "/visual/passes/\(i)/at")
            if let problem = Self.anchorProblem(of: pass) { out.append("/visual/passes/\(i)/at: \(problem) (S5)") }
        }
        for (i, shape) in visualShapes.enumerated() {
            checkParam(shape.size, at: "/visual/shapes/\(i)/size")
            checkParam(shape.strength, at: "/visual/shapes/\(i)/strength")
            checkParam(shape.open, at: "/visual/shapes/\(i)/open")
            out += shape.bladeProblems.map { "/visual/shapes/\(i)/\($0) (S5)" }
            guard i < visualShapeAnchors.count else { continue }
            let reads = Self.anchorKeys(of: shape.shape)
            for (key, anchor) in visualShapeAnchors[i].all {
                checkAnchor(anchor, at: "/visual/shapes/\(i)/\(key)")
                if !reads.contains(key) { out.append("/visual/shapes/\(i)/\(key): `\(shape.shape.rawValue)` does not use `\(key)` (S5)") }
            }
        }
        for (key, blocks) in [("fields", visualFields.map(\.attractors)), ("forceFields", visualForceFields.map(\.forces.attractors)),
                              ("shapes", visualShapes.map { $0.then?.attractors }), ("environment", visualEnvironment.map { $0.then?.attractors })] {
            for (i, attractors) in blocks.enumerated() {
                for (ai, attractor) in (attractors ?? []).enumerated() where attractor.emits != nil && (attractor.capture ?? 0) <= 0 {
                    out.append("/visual/\(key)/\(i)\(["shapes", "environment"].contains(key) ? "/then" : "")/attractors/\(ai)/emits: `emits` needs `capture` (S5)")
                }
            }
        }
        /// Whether the field that carries these particles can consume them.
        func captures(_ extras: LayerExtrasSpec, at path: String) -> Bool {
            let parts = path.split(separator: "/"), index = parts.count > 2 ? Int(parts[2]) ?? 0 : 0
            let forces: [FlowFieldModule.Attractor]? = switch parts.dropFirst().first {
            case "fields": index < visualFields.count ? visualFields[index].attractors : nil
            case "environment": index < visualEnvironment.count ? visualEnvironment[index].then?.attractors : nil
            default: extras.forceField.flatMap { id in visualForceFields.first { $0.id == id }?.forces.attractors }
            }
            return (forces ?? []).contains { ($0.capture ?? 0) > 0 }
        }
        func checkLanding(_ layer: EffectRecipe.Layer?, _ free: Bool, at path: String) {
            if layer?.bounce?.emits != nil, !free { out.append("\(path)/motion/emits: a landing is only noticed on a stage layer that no force field carries (S5)") }
        }
        for (i, rule) in interaction.enumerated() { checkLanding(rule.layer, false, at: "/interaction/\(i)/layer") }
        func checkExtras(_ extras: LayerExtrasSpec, of layer: EffectRecipe.Layer, at path: String) {
            checkLanding(layer, path.hasPrefix("/visual/layers/") && extras.forceField == nil, at: path)
            checkGlyphs(extras.glyphs, at: "\(path)/glyphs")
            if let id = extras.forceField, !forceFields.contains(id) { out.append("\(path)/forceField: unknown force field `\(id)` (S3)") }
            if path.hasPrefix("/visual/layers/") == false, !extras.anchors.isEmpty {
                out.append("\(path)/emitter: only `visual.layers` can be attached to a character or an event (S5)")
                return
            }
            if let at = extras.anchors.emitter { checkAnchor(at, at: "\(path)/emitter/at") }
            if let to = extras.anchors.target { checkAnchor(to, at: "\(path)/motion/to") }
            for (field, message) in extras.anchors.problems(of: layer, forceField: extras.forceField) { out.append("\(path)/\(field): \(message) (S5)") }
            checkSubEmitters(extras.subEmitters, of: layer, extras: extras, at: path)
            if extras.subEmitters.contains(where: { $0.depth > 1 }) {
                if (extras.subEmitters.map(\.depth).max() ?? 0) > Self.maximumGenerations {
                    out.append("\(path)/subEmitters: at most \(Self.maximumGenerations) generations follow a layer (S22)")
                }
                let size = Self.familySize(count: layer.count, delay: layer.delay, life: layer.life, subEmitters: extras.subEmitters)
                let most = EffectBudget.standard.peakParticles
                if size.live > most { out.append("\(path)/subEmitters: about \(size.live) particles of this layer and its generations live at once, above the limit of \(most) (S22)") }
                if size.total > Self.maximumFamily { out.append("\(path)/subEmitters: this layer and its generations are \(size.total) particles, above the limit of \(Self.maximumFamily) (S22)") }
            }
        }
        func checkSubEmitters(_ subs: [SubEmitterSpec], of layer: EffectRecipe.Layer, extras: LayerExtrasSpec, at path: String, parent: SubEmitterSpec? = nil) {
            for (si, sub) in subs.enumerated() {
                let sp = "\(path)/subEmitters/\(si)"
                if EffectRecipe.kinds[sub.shape] == nil { out.append("\(sp)/shape: unknown shape `\(sub.shape)` (S1)") }
                else if EffectRecipe.drawable[sub.layer ?? parent?.layer ?? layer.layer]?.contains(sub.shape) != true {
                    out.append("\(sp)/layer: `\(sub.shape)` is not drawn on this layer (S2)")
                }
                if let material = sub.material, EffectRecipe.materials[material] == nil {
                    out.append("\(sp)/material: unknown material `\(material)` (S1)")
                }
                if sub.trigger == .onBounce, parent != nil || (layer.bounce == nil && extras.collides.isEmpty) || (extras.forceField != nil && extras.collides.isEmpty), (parent?.collides ?? []).isEmpty {
                    out.append("\(sp)/trigger: `onBounce` needs a layer that bounces and is not carried by a force field, or one with `collides` (S5)")
                }
                let carried = parent.map { parent in (visualForceFields.first { $0.id == parent.forceField }?.forces.attractors ?? []).contains { ($0.capture ?? 0) > 0 } }
                if sub.trigger == .onCapture, !(carried ?? captures(extras, at: path)) {
                    out.append("\(sp)/trigger: `onCapture` needs a field with an attractor that has `capture` (S5)")
                }
                if sub.trigger == .pathHead, parent != nil || layer.kind != "stroke" {
                    out.append("\(sp)/trigger: `pathHead` needs a `stroke` layer (S5)")
                }
                if let id = sub.forceField, !forceFields.contains(id) { out.append("\(sp)/forceField: unknown force field `\(id)` (S3)") }
                checkGlyphs(sub.glyphs, at: "\(sp)/glyphs")
                if !sub.glyphs.isEmpty, sub.shape != "glyph" { out.append("\(sp)/glyphs: `glyphs` is only for `glyph` children (S5)") }
                if let curves = sub.curves, !curves.emissionRate.isEmpty { out.append("\(sp)/curves/emissionRate: the trigger decides when children are born (S5)") }
                // The layer a child defaults to is its own parent's.
                var inherited = sub
                inherited.layer = sub.layer ?? parent?.layer ?? layer.layer
                checkSubEmitters(sub.subEmitters, of: layer, extras: extras, at: sp, parent: inherited)
            }
        }
        for (i, extras) in visualLayerExtras.enumerated() { checkExtras(extras, of: visualLayers[i], at: "/visual/layers/\(i)") }
        for (i, host) in visualFieldHosts.enumerated() where i < visualFields.count {
            if let start = host.start { checkTimeRef(start, at: "/visual/fields/\(i)/layer/timing/start") }
            checkExtras(host.extras, of: visualFields[i].layer, at: "/visual/fields/\(i)/layer")
        }
        for (i, host) in visualEnvironmentHosts.enumerated() where i < visualEnvironment.count {
            if let start = host.start { checkTimeRef(start, at: "/visual/environment/\(i)/layer/timing/start") }
            if let layer = visualEnvironment[i].layer { checkExtras(host.extras, of: layer, at: "/visual/environment/\(i)/layer") }
        }
        for (i, extras) in interactionExtras.enumerated() {
            let path = "/interaction/\(i)/layer"
            checkGlyphs(extras.glyphs, at: "\(path)/glyphs")
            if !extras.anchors.isEmpty { out.append("\(path)/emitter: only `visual.layers` can be attached to a character or an event (S5)") }
            if extras.forceField != nil { out.append("\(path)/forceField: interaction layers are not carried by force fields (S5)") }
            if !extras.subEmitters.isEmpty { out.append("\(path)/subEmitters: sub-emitters are for stage layers, not interaction layers (S5)") }
        }
        for (i, cue) in audioCues.enumerated() {
            checkTimeRef(cue.t, at: "/audio/\(i)/t")
            if let until = cue.loopUntil { checkTimeRef(until, at: "/audio/\(i)/loop/until") }
        }
        for (i, beat) in hapticEvents.enumerated() { checkTimeRef(RecipeTimeRef(beat.t), at: "/haptics/\(i)/t") }
        if let poster { checkTimeRef(poster, at: "/quality/poster") }
        checkScene(.init(anchor: { checkAnchor($0, at: $1) }, time: { checkTimeRef($0, at: $1) }, param: { checkParam($0, at: $1) }, report: { out.append($0) }))
        return out
    }

}
