#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

extension EffectRecipeV5 {
    /// Every reason this recipe cannot play as written: what `ruleProblems` found in its JSON, then what the parsed blocks say.
    /// The rules are `tools/spec-check/src/semantic.mjs`'s, and each problem ends with its rule: `/path: message (S5)`.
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
        }
        if let space = stageSpace, EffectRecipe.spaces[space] == nil {
            out.append("/stage/space: unknown acoustic space `\(space)` (S1)")
        }
        /// Curves another block can `ref`: a pass registers its `radius`, a ring its `size`.
        let named = Set(visualPasses.compactMap(\.spec.name) + visualShapes.filter { $0.block.shape == .ring }.compactMap(\.block.name))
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
                out.append("/actions/\(i)/kind: unknown interaction action `\(act.kind)` (S1)")
            }
            if let missing = InteractionSolver.missingCast(act) {
                out.append("/actions/\(i): `\(act.kind)` needs \(missing), or it moves nobody (S19)")
            }
            let cast = [("actor", act.actor), ("target", act.target), ("from", act.from)] + act.actors.enumerated().map { ("actors/\($0)", $1) }
            for case let (key, cid?) in cast where !seen.contains(cid) {
                out.append("/actions/\(i)/\(key): unknown character `\(cid)` (S19)")
            }
            checkTimeRef(act.start, at: "/actions/\(i)/start")
        }
        for (i, ex) in expressions.enumerated() {
            if !seen.contains(ex.character) {
                out.append("/expressions/\(i)/character: unknown character `\(ex.character)` (S19)")
            }
            if ExpressionKind(rawValue: ex.expression) == nil {
                out.append("/expressions/\(i)/expression: unknown expression `\(ex.expression)` (S1)")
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
                out.append("/fx/\(i)/fx: unknown FX preset `\(item.fx)` (S1)")
            }
            if case let .character(cid, _, _, _) = item.at, !seen.contains(cid) {
                out.append("/fx/\(i)/at: unknown character `\(cid)` (S19)")
            }
            if case let .event(eid, _, _) = item.at, !knownEvents.contains(eid) {
                out.append("/fx/\(i)/at: unknown event `\(eid)` (S20)")
            }
            if case let .character(cid, _, _, _) = item.target, !seen.contains(cid) {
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
        func checkAnchor(_ anchor: FXAnchor, at path: String) {
            switch anchor {
            case .point: break
            case let .character(cid, _, _, _): if !seen.contains(cid) { out.append("\(path): unknown character `\(cid)` (S19)") }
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
        for (i, item) in visualPasses.enumerated() {
            let pass = item.spec
            checkParam(pass.radius, at: "/visual/passes/\(i)/radius")
            checkParam(pass.strength, at: "/visual/passes/\(i)/strength")
            if pass.emits != nil, !Self.reaches(pass) { out.append("/visual/passes/\(i)/emits: only a pass with a `radius` can reach a character (S5)") }
            guard let at = item.anchors.at else { continue }
            checkAnchor(at, at: "/visual/passes/\(i)/at")
            if let problem = Self.anchorProblem(of: pass) { out.append("/visual/passes/\(i)/at: \(problem) (S5)") }
        }
        for (i, item) in visualShapes.enumerated() {
            let shape = item.block
            checkParam(shape.size, at: "/visual/shapes/\(i)/size")
            checkParam(shape.strength, at: "/visual/shapes/\(i)/strength")
            checkParam(shape.open, at: "/visual/shapes/\(i)/open")
            out += shape.bladeProblems.map { "/visual/shapes/\(i)/\($0) (S5)" }
            let reads = Self.anchorKeys(of: shape.shape)
            for (key, anchor) in item.anchors.all {
                checkAnchor(anchor, at: "/visual/shapes/\(i)/\(key)")
                if !reads.contains(key) { out.append("/visual/shapes/\(i)/\(key): `\(shape.shape.rawValue)` does not use `\(key)` (S5)") }
            }
        }
        for (key, blocks) in [("fields", visualFields.map(\.block.attractors)), ("forceFields", visualForceFields.map(\.forces.attractors)),
                              ("shapes", visualShapes.map { $0.block.then?.attractors }), ("environment", visualEnvironment.map { $0.block.then?.attractors })] {
            for (i, attractors) in blocks.enumerated() {
                for (ai, attractor) in (attractors ?? []).enumerated() where attractor.emits != nil && (attractor.capture ?? 0) <= 0 {
                    out.append("/visual/\(key)/\(i)\(["shapes", "environment"].contains(key) ? "/then" : "")/attractors/\(ai)/emits: `emits` needs `capture` (S5)")
                }
            }
        }
        /// Whether these forces can consume the particles they carry.
        func capture(_ attractors: [FlowFieldModule.Attractor]?) -> Bool { (attractors ?? []).contains { ($0.capture ?? 0) > 0 } }
        func attractors(of field: String?) -> [FlowFieldModule.Attractor]? { visualForceFields.first { $0.id == field }?.forces.attractors }
        func checkLanding(_ layer: EffectRecipe.Layer?, _ free: Bool, at path: String) {
            if layer?.bounce?.emits != nil, !free { out.append("\(path)/motion/emits: a landing is only noticed on a stage layer that no force field carries (S5)") }
        }
        for (i, rule) in interaction.enumerated() { checkLanding(rule.spec.layer, false, at: "/interaction/\(i)/layer") }
        /// `onStage`: one of `visual.layers`, not carried by a block.
        func checkExtras(_ extras: LayerExtrasSpec, of layer: EffectRecipe.Layer, at path: String, onStage: Bool = false, captured: Bool) {
            checkLanding(layer, onStage && extras.forceField == nil, at: path)
            checkGlyphs(extras.glyphs, at: "\(path)/glyphs")
            if let id = extras.forceField, !forceFields.contains(id) { out.append("\(path)/forceField: unknown force field `\(id)` (S3)") }
            if !onStage, !extras.anchors.isEmpty {
                out.append("\(path)/\(extras.anchors.field): only `visual.layers` can be attached to a character or an event (S5)")
                return
            }
            if let at = extras.anchors.emitter { checkAnchor(at, at: "\(path)/emitter/at") }
            if let to = extras.anchors.target { checkAnchor(to, at: "\(path)/motion/to") }
            for (field, message) in extras.anchors.problems(of: layer, forceField: extras.forceField) { out.append("\(path)/\(field): \(message) (S5)") }
            checkSubEmitters(extras.subEmitters, of: layer, extras: extras, at: path, captured: captured)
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
        func checkSubEmitters(_ subs: [SubEmitterSpec], of layer: EffectRecipe.Layer, extras: LayerExtrasSpec, at path: String, captured: Bool, parent: SubEmitterSpec? = nil) {
            for (si, sub) in subs.enumerated() {
                let sp = "\(path)/subEmitters/\(si)"
                let kind = String(sub.shape.prefix { $0 != "." })
                if !EffectCapabilities.known.contains("shape.\(sub.shape)") { out.append("\(sp)/shape: unknown shape `\(sub.shape)` (S1)") }
                if kind != sub.shape { out.append("\(sp)/shape: sub-emitters take a plain shape, not a variant (S5)") }
                if EffectRecipe.kinds[kind] != nil, EffectRecipe.drawable[sub.layer ?? parent?.layer ?? layer.layer]?.contains(kind) != true {
                    out.append("\(sp)/layer: `\(sub.shape)` is not drawn on this layer (S2)")
                }
                if let material = sub.material, EffectRecipe.materials[material] == nil {
                    out.append("\(sp)/material: unknown material `\(material)` (S1)")
                }
                if sub.trigger == .onBounce, parent != nil || (layer.bounce == nil && extras.collides.isEmpty) || (extras.forceField != nil && extras.collides.isEmpty), (parent?.collides ?? []).isEmpty {
                    out.append("\(sp)/trigger: `onBounce` needs a layer that bounces and is not carried by a force field, or one with `collides` (S5)")
                }
                if sub.trigger == .onCapture, !captured {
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
                checkSubEmitters(sub.subEmitters, of: layer, extras: extras, at: sp, captured: capture(attractors(of: sub.forceField)), parent: inherited)
            }
        }
        for (i, item) in visualLayers.enumerated() {
            checkExtras(item.extras, of: item.layer, at: "/visual/layers/\(i)", onStage: true, captured: capture(attractors(of: item.extras.forceField)))
        }
        for (i, host) in visualFields.enumerated() {
            checkExtras(host.extras, of: host.block.layer, at: "/visual/fields/\(i)/layer", captured: capture(host.block.attractors))
        }
        for (i, host) in visualEnvironment.enumerated() {
            if let layer = host.block.layer { checkExtras(host.extras, of: layer, at: "/visual/environment/\(i)/layer", captured: capture(host.block.then?.attractors)) }
        }
        for (i, rule) in interaction.enumerated() {
            let path = "/interaction/\(i)/layer", extras = rule.extras
            checkGlyphs(extras.glyphs, at: "\(path)/glyphs")
            if !extras.anchors.isEmpty { out.append("\(path)/\(extras.anchors.field): only `visual.layers` can be attached to a character or an event (S5)") }
            if extras.forceField != nil { out.append("\(path)/forceField: interaction layers are not carried by force fields (S5)") }
            for si in extras.subEmitters.indices { out.append("\(path)/subEmitters/\(si): sub-emitters are for stage layers, not interaction layers (S5)") }
        }
        if let poster { checkTimeRef(poster, at: "/quality/poster") }
        checkScene(.init(anchor: { checkAnchor($0, at: $1) }, time: { checkTimeRef($0, at: $1) }, param: { checkParam($0, at: $1) }, report: { out.append($0) }))
        return out
    }

}
