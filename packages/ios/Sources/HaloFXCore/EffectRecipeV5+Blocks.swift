/// The blocks of a recipe as the runtime plays them: what a module or the stage already understands, with what Schema 5 says
/// about it beyond that. Each is one value, so nothing a block asks for can come apart from it.
extension EffectRecipeV5 {
    /// `visual.layers[]`.
    package struct VisualLayer: Sendable {
        package var layer: EffectRecipe.Layer
        package var depth: EffectRecipe.Span?
        /// `timing.start` when it names an event (beats and acts are resolved while parsing).
        package var start: RecipeTimeRef?
        package var extras = LayerExtrasSpec()
    }

    /// `visual.fields[]` or `visual.environment[]`: a block that carries a layer of its own, which `start` and `extras` are about.
    package struct CarryingBlock<Block: Sendable>: Sendable {
        package var block: Block
        package var start: RecipeTimeRef?
        package var extras = LayerExtrasSpec()
    }

    /// `visual.shapes[]`.
    package struct VisualShape: Sendable {
        package var block: ShapeGrowthModule.Block
        package var anchors = SceneAnchorSpec()
        package var mask: String?
    }

    /// `visual.passes[]`.
    package struct VisualPass: Sendable {
        package var spec: EffectPassSpec
        package var anchors = SceneAnchorSpec()
    }

    /// `interaction[]`: `extras` are its layer's.
    package struct InteractionRule: Sendable {
        package var spec: EffectRecipe.InteractionSpec
        package var extras = LayerExtrasSpec()
    }
}
