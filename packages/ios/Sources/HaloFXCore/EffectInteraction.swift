#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// What a gesture does during an experience ([Unified Experience Engine §Interaction](docs/effects/experience/HALO_UNIFIED_EXPERIENCE_ENGINE_ARCHITECTURE.md)).
/// The show itself stays precomposed and deterministic; a gesture adds a small **response**: particles composed where the
/// finger is, from the interaction stream (seeded by the show's seed and the response's index), plus a live sound and tap.
/// Responses are drawn over the show on the same clock, so one gesture's visual, sound and touch start together.
package struct EffectInteraction: Sendable {
    /// Responses per gesture when the recipe does not say, and the most it may ask for.
    package static let defaultResponses = 12
    package static let maxResponsesPerGesture = 48

    package enum Gesture: String, Sendable { case tap, longPress, drag }

    package let gesture: Gesture
    package let layer: EffectRecipe.Layer?
    package let sound: EffectScript.Cue.Kind?
    package let soundIntensity: Double
    package let haptic: Double?
    package let sharpness: Double
    package let limit: Int
    /// Schema 5: the layer's `curves`, `stretch` and `glyphs`, and the glyph table its particles index (nil and empty unless
    /// the recipe uses them).
    package private(set) var layerExtras: EffectRecipeV5.LayerExtrasSpec?
    package private(set) var glyphTable: [String] = []

    package init?(_ spec: EffectRecipe.InteractionSpec) {
        guard let gesture = Gesture(rawValue: spec.on) else { return nil }
        self.gesture = gesture
        layer = spec.layer
        sound = spec.sound.flatMap { EffectRecipe.cueKinds[$0] }
        soundIntensity = spec.soundIntensity ?? 0.6
        haptic = spec.haptic
        sharpness = spec.sharpness ?? 0.6
        limit = min(max(spec.limit ?? EffectInteraction.defaultResponses, 1), EffectInteraction.maxResponsesPerGesture)
    }

    package init?(_ spec: EffectRecipe.InteractionSpec, extras: EffectRecipeV5.LayerExtrasSpec, glyphs: [String]) {
        self.init(spec)
        if !extras.isEmpty { layerExtras = extras }
        if spec.layer?.kind == "glyph" { glyphTable = glyphs }
    }

    /// One response, composed off the stage's clock: `at` is the touch point, `strength` 0…1 (a long press's hold, a drag's
    /// speed) scales the count and loudness, so the reader controls the intensity.
    package struct Response: Sendable {
        package let start: Double
        package let script: EffectScript
        package let cue: EffectScript.Cue?
        package let haptic: (intensity: Double, sharpness: Double)?
    }

    package func respond(at point: CGPoint, strength: Double, start: Double, index: Int, seed: UInt64, size: CGSize,
                 tier: EffectTier) -> Response {
        var stage = EffectStage(seed: EffectNoise.derive(seed, EffectStage.Stream.interaction.rawValue &+ UInt64(index)), size: size,
                                tier: tier)
        let strength = min(max(strength, 0.2), 1)
        if var layer {
            layer.at = [Double(point.x / max(size.width, 1)), Double(point.y / max(size.height, 1))]
            if layer.spawn == nil { layer.spawn = "burst" }
            layer = layer.scaled(count: strength)
            stage.script.glyphs = glyphTable
            let host = EffectRecipeV5(id: "", characters: [])
            host.compose(layer, extras: layerExtras ?? .init(), layerIndex: 0x180, into: &stage) { $0.perform(layer: layer) }
        }
        let ends = (stage.script.back + stage.script.light + stage.script.front).map { $0.delay + $0.life }
        stage.script.duration = min(ends.max() ?? 0, EffectLimits.maximumDuration)
        let cue = sound.map {
            EffectScript.Cue(time: 0, kind: $0, intensity: min(1, soundIntensity * (0.6 + 0.4 * strength)),
                             pan: Double(point.x / max(size.width, 1)) * 2 - 1, variation: stage.random.next())
        }
        return Response(start: start, script: stage.script, cue: cue, haptic: haptic.map { ($0 * (0.6 + 0.4 * strength), sharpness) })
    }
}

extension EffectRecipe.Layer {
    /// The same layer with `count` × `share` particles (at least one), fixed so intensity doesn't scale it again.
    package func scaled(count share: Double) -> Self {
        var copy = self
        copy.count = max(1, (count * share).rounded())
        copy.fixed = true
        return copy
    }
}
