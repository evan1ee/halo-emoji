#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// One effect the engine can play: its wire ID (`EffectID` in HaloDomain) and the choreography that composes its show,
/// plus the recipe when the effect plays one (its variation block and text profile come from it).
package struct EffectDefinition: Sendable {
    /// Recipes are large values: held by reference, so a table of hundreds of definitions fits on a worker thread's stack.
    private final class Box<Recipe: Sendable>: Sendable {
        let value: Recipe
        init(_ value: Recipe) { self.value = value }
    }

    package let id: String
    private let box: Box<EffectRecipe>?
    private let v5Box: Box<EffectRecipeV5>?
    package var recipe: EffectRecipe? { box?.value }
    package var recipeV5: EffectRecipeV5? { v5Box?.value }
    package let compose: @Sendable (inout EffectStage) -> Void
    /// The variation family this effect varies by when its recipe names none (D6). Shipped effects take theirs from their
    /// module's frozen table; anything else is `standard`.
    package private(set) var family: EffectVariationProfile.Family = .standard

    /// `quality.minimumTier`: below it the recipe is not played at all, and `fallback` (its `requires.fallback`) plays instead.
    package var minimumTier: EffectTier?
    package var fallback: String?

    package init(id: String, recipe: EffectRecipe? = nil, recipeV5: EffectRecipeV5? = nil, compose: @escaping @Sendable (inout EffectStage) -> Void) {
        self.id = id
        self.box = recipe.map(Box.init)
        self.v5Box = recipeV5.map(Box.init)
        self.compose = compose
    }

    /// This definition with its family taken from `table` (`standard` when absent).
    package func family(from table: [String: EffectVariationProfile.Family]) -> EffectDefinition {
        var copy = self
        copy.family = table[id] ?? .standard
        return copy
    }

    /// The same effect under another id.
    package func named(_ id: String) -> EffectDefinition {
        var copy = EffectDefinition(id: id, recipe: recipe, recipeV5: recipeV5, compose: compose)
        (copy.family, copy.minimumTier, copy.fallback) = (family, minimumTier, fallback)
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
