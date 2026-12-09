import Foundation
import HaloFXArchive
import HaloFXCore
import HaloFXLibrary
import HaloFXTestSupport
import Testing

/// The core and the preset library without any UI, GPU, audio or haptics framework (ADR-0015). It builds and runs on Linux
/// in CI, and under `swift test` on macOS.
///
/// The golden file was recorded on Apple platforms, and the plan is computed with the platform's `sin`, `cos`, `exp` and
/// `pow`. glibc and Darwin's libm differ in the last bits, so on Linux 115 of the 183 effects (1,410 configurations)
/// differ from the file (observed 2026-12-09, swift:6.2-noble): the golden comparison runs where the libm is Darwin's, and
/// a portable math layer is recorded as follow-up work in ADR-0015. The configuration that needs a glyph rasterizer
/// (`seed7-message`, CoreText) is checked by the iOS suite only.
@Suite("Portable core: golden plans")
struct PortableGoldenPlanTests {
    #if canImport(Darwin)
    static let goldenLibm = true
    #else
    static let goldenLibm = false
    #endif

    @Test("every effect's plan matches the committed golden plans, without a platform",
          .enabled(if: goldenLibm, "golden plans are bit-exact on Darwin's libm; glibc differs in the last bits (ADR-0015)"))
    func golden() throws {
        let computed = GoldenPlans.computed(glyphs: nil)
        let golden = try GoldenPlans.stored().effects
        #expect(Set(golden.keys) == Set(computed.keys), "the set of effects changed")
        let changed = GoldenPlans.changed(computed, from: golden)
        #expect(changed.isEmpty, "\(changed.count) plans changed: \(changed.prefix(20).joined(separator: ", "))")
    }

    @Test("plans are deterministic within one run")
    func deterministic() {
        for effect in EffectLibrary.complete.ids {
            for (name, build) in GoldenPlans.configurations(effect, glyphs: nil) {
                #expect(PlanHash.hash(build()) == PlanHash.hash(build()), "\(effect) \(name)")
            }
        }
    }

    @Test("every shipped recipe validates and plays")
    func shippedRecipes() throws {
        let recipes = try EffectRecipeBook.loaded.get() + EffectArchive.recipes.loaded.get()
        #expect(!recipes.isEmpty)
        for recipe in recipes {
            #expect(recipe.problems.isEmpty, "\(recipe.id): \(recipe.problems)")
        }
    }
}
