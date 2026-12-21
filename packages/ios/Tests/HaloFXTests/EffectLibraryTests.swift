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

    @Test("the standard library is the Schema 5 Halo Emoji catalogue")
    func standard() throws {
        #expect(EffectLibrary.standard.ids == HaloEmojiCatalogueBook.orderedIDs)
        #expect(EffectLibrary.standard.ids.count == 34)
        #expect(EffectRegistry.ids == EffectLibrary.standard.ids, "the façade is the standard library")
        #expect(Set(EffectLibrary.standard.ids).count == EffectLibrary.standard.ids.count)
        #expect(EffectLibrary.empty.ids.isEmpty)
    }

    @Test("a Schema 5 recipe registered under a new id plays the same plan as the shipped recipe")
    func registerPlaysSame() throws {
        let def = try #require(EffectLibrary.standard.definition("heart_explosion"))
        var library = EffectLibrary.empty
        try library.register(def, as: "my_heart")
        #expect(library.ids == ["my_heart"])
        #expect(!EffectLibrary.empty.contains("my_heart"), "a library is a value")
        let shipped = EffectScript(effect: "heart_explosion", seed: 7, size: Self.phone, in: .standard)
        let registered = EffectScript(effect: "my_heart", seed: 7, size: Self.phone, in: library)
        #expect(PlanHash.hash(registered) == PlanHash.hash(shipped))
    }

    @Test("an id already in the library is refused: a registration never replaces a preset")
    func refusesTakenID() throws {
        let def = try #require(EffectLibrary.standard.definition("heart_explosion"))
        var library = EffectLibrary.standard
        let before = library.ids
        do {
            try library.register(def, as: "firework_burst")
            Issue.record("registering over a preset should throw")
        } catch {
            #expect(error.id == "firework_burst")
        }
        #expect(library.ids == before)
    }

    @Test("an unknown id gives an empty show in any library")
    func unknown() {
        #expect(EffectScript(effect: "nope", seed: 1, size: Self.phone, in: .standard).duration == 0)
        #expect(EffectScript(effect: "firework_burst", seed: 1, size: Self.phone, in: .empty).duration == 0)
    }

    @Test("configuration: Metal by default where it covers the show (ADR-0028); nothing is read from the process")
    func configuration() {
        #expect(HaloFXConfiguration.default.renderer == .automatic)
        #expect(HaloFXConfiguration.default.usesMetal(metalAvailable: true, coversShow: true))
        #expect(!HaloFXConfiguration(renderer: .canvas).usesMetal(metalAvailable: true, coversShow: true))
        #expect(HaloFXConfiguration(renderer: .metal).usesMetal(metalAvailable: true, coversShow: true))
    }
}
