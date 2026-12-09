import Foundation

/// One effect the engine can play: its wire ID (`EffectID` in HaloDomain) and the choreography that composes its show,
/// plus the recipe when the effect plays one (its variation block and text profile come from it).
package struct EffectDefinition: Sendable {
    package let id: String
    package let recipe: EffectRecipe?
    package let compose: @Sendable (inout EffectStage) -> Void

    package init(id: String, recipe: EffectRecipe? = nil, compose: @escaping @Sendable (inout EffectStage) -> Void) {
        self.id = id
        self.recipe = recipe
        self.compose = compose
    }

    /// `recipe` played under `id`.
    package static func recipe(_ recipe: EffectRecipe, as id: String) -> EffectDefinition {
        EffectDefinition(id: id, recipe: recipe) { $0.perform(recipe) }
    }
}
