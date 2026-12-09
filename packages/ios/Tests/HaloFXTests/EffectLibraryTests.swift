import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual
import HaloFXTestSupport

/// D2 (M1): the registry is an instance `EffectLibrary`. The presets keep their order and plans; a registered recipe plays
/// exactly as the shipped one does; a recipe with problems or a taken id is refused whole; libraries are values. Portable.
@Suite("Effect library (D2)")
struct EffectLibraryTests {
    static let phone = CGSize(width: 390, height: 844)

    @Test("the standard library is the hand-written presets then the shipped recipes, each id once, in registry order")
    func standard() {
        let handwritten = EffectRegistry.handwritten.map(\.id)
        let recipes = EffectRecipeBook.recipes.map(\.id).filter { !handwritten.contains($0) }
        #expect(EffectLibrary.standard.ids == handwritten + recipes)
        #expect(Set(EffectLibrary.standard.ids).count == EffectLibrary.standard.ids.count)
        #expect(EffectRegistry.ids == EffectLibrary.standard.ids, "the façade is the standard library")
        #expect(EffectLibrary.empty.ids.isEmpty)
    }

    @Test("a recipe registered under a new id plays the same plan as the shipped recipe, and the copy it was added to only")
    func registerPlaysSame() throws {
        let recipe = try #require(EffectRecipeBook.recipe("heart_explosion"))
        var library = EffectLibrary.empty
        try library.register(recipe, as: "my_heart")
        #expect(library.ids == ["my_heart"])
        #expect(!EffectLibrary.empty.contains("my_heart"), "a library is a value")
        let shipped = EffectScript(effect: "heart_explosion", seed: 7, size: Self.phone, in: .standard)
        let registered = EffectScript(effect: "my_heart", seed: 7, size: Self.phone, in: library)
        #expect(PlanHash.hash(registered) == PlanHash.hash(shipped))
        #expect(recipe.variation != nil, "the v1.0 recipe declares its variation")
        #expect(EffectVariationProfile.profile(for: "my_heart", in: library).hue
            == EffectVariationProfile.profile(for: "heart_explosion", in: .standard).hue, "its variation comes from the recipe")
    }

    @Test("a recipe with problems is refused whole, and nothing is added")
    func refusesProblems() throws {
        var recipe = try #require(EffectRecipeBook.recipe("heart_explosion"))
        recipe.schema = 99  // newer than this engine reads
        var library = EffectLibrary.empty
        #expect(throws: EffectLibrary.RegistrationError.self) { try library.register(recipe) }
        #expect(library.ids.isEmpty)
    }

    @Test("an id already in the library is refused: a registration never replaces a preset")
    func refusesTakenID() throws {
        let recipe = try #require(EffectRecipeBook.recipe("heart_explosion"))
        var library = EffectLibrary.standard
        let before = library.ids
        do {
            try library.register(recipe, as: "fireworks")
            Issue.record("registering over a preset should throw")
        } catch {
            #expect(error.id == "fireworks")
        }
        #expect(library.ids == before)
    }

    @Test("an unknown id gives an empty show in any library")
    func unknown() {
        #expect(EffectScript(effect: "nope", seed: 1, size: Self.phone, in: .standard).duration == 0)
        #expect(EffectScript(effect: "fireworks", seed: 1, size: Self.phone, in: .empty).duration == 0)
    }

    @Test("configuration: only .metal asks for the Metal layer until the M6 gate; nothing is read from the process")
    func configuration() {
        #expect(HaloFXConfiguration.default.renderer == .automatic)
        #expect(!HaloFXConfiguration(renderer: .canvas).prefersMetal)
        #expect(HaloFXConfiguration(renderer: .metal).prefersMetal)
    }
}
