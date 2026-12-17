import Foundation

/// One effect the engine can play: its wire ID (`EffectID` in HaloDomain) and the choreography that composes its show,
/// plus the recipe when the effect plays one (its variation block and text profile come from it).
package struct EffectDefinition: Sendable {
    private final class V5Box: Sendable {
        let value: EffectRecipeV5
        init(_ value: EffectRecipeV5) { self.value = value }
    }

    package let id: String
    package let recipe: EffectRecipe?
    private let v5Box: V5Box?
    package var recipeV5: EffectRecipeV5? { v5Box?.value }
    package let compose: @Sendable (inout EffectStage) -> Void
    /// The variation family this effect varies by when its recipe names none (D6). Shipped effects take theirs from their
    /// module's frozen table; anything else is `standard`.
    package private(set) var family: EffectVariationProfile.Family = .standard

    package init(id: String, recipe: EffectRecipe? = nil, recipeV5: EffectRecipeV5? = nil, compose: @escaping @Sendable (inout EffectStage) -> Void) {
        self.id = id
        self.recipe = recipe
        self.v5Box = recipeV5.map(V5Box.init)
        self.compose = compose
    }

    /// This definition with its family taken from `table` (`standard` when absent).
    package func family(from table: [String: EffectVariationProfile.Family]) -> EffectDefinition {
        var copy = self
        copy.family = table[id] ?? .standard
        return copy
    }

    /// `recipe` played under `id`.
    package static func recipe(_ recipe: EffectRecipe, as id: String) -> EffectDefinition {
        EffectDefinition(id: id, recipe: recipe) { $0.perform(recipe) }
    }

    /// Halo Emoji schema 5 `recipe` played under `id` (ADR-0030).
    package static func recipeV5(_ recipe: EffectRecipeV5, as id: String) -> EffectDefinition {
        EffectDefinition(id: id, recipeV5: recipe) { recipe.compile(into: &$0) }
    }
}
