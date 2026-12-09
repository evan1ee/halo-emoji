import Foundation
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
import Testing

/// The public engine (M2, docs/integration/IOS_INTEGRATION.md): every recipe validated on the device, never half a recipe,
/// fallbacks declared by the recipe, handles that report their phase and seed.
@MainActor
@Suite("HaloFXEngine")
struct HaloFXEngineTests {
    static let valid = """
    {"format":"halo-fx.recipe","schema":4,"id":"test.spark","meta":{"name":"Spark"},
     "visual":{"layers":[{"shape":"spark","layer":"light","count":12,"colors":["#FFD27A"],
       "emitter":{"type":"point","at":[0.5,0.5]},"velocity":{"speed":[60,120],"angle":[0,6.28]},
       "timing":{"delay":0,"life":1},"size":2}]}}
    """

    static func invalid(fallback: String?) -> String {
        let requires = fallback.map { #","requires":{"fallback":"\#($0)"}"# } ?? ""
        return #"{"format":"halo-fx.recipe","schema":4,"id":"test.bad","meta":{"name":"Bad"},"visual":{"sparkle":true}\#(requires)}"#
    }

    @Test("play: a preset plays with the given seed; an unknown id is refused")
    func play() {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let id = engine.library.ids[0]
        let handle = engine.play(id, options: .init(seed: 42), in: surface)
        #expect(handle.seed == 42)
        #expect(handle.phase == .preparing)
        #expect(surface.handles.map(\.id) == [handle.id])
        let unknown = engine.play("no_such_effect", in: surface)
        guard case .refused = unknown.phase else { Issue.record("unknown id played"); return }
        #expect(surface.handles.count == 1)
    }

    @Test("a seed left out is drawn and recorded, so the play can be repeated")
    func seedRecorded() {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let a = engine.play(engine.library.ids[0], in: surface)
        let b = engine.play(engine.library.ids[0], in: surface)
        #expect(a.seed != b.seed)
    }

    @Test("playRecipe: a valid recipe plays from its own library")
    func playRecipe() {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let handle = engine.playRecipe(HaloFXRecipe(json: Self.valid), options: .init(seed: 1), in: surface)
        #expect(handle.effect == "test.spark")
        #expect(handle.fellBack == nil)
        #expect(handle.phase == .preparing)
        #expect(!engine.library.contains("test.spark"), "an inline recipe is not registered")
    }

    @Test("playRecipe: an invalid recipe plays its declared fallback, and says why")
    func fallback() throws {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let preset = engine.library.ids[0]
        let handle = engine.playRecipe(HaloFXRecipe(json: Self.invalid(fallback: preset)), in: surface)
        #expect(handle.effect == preset)
        let why = try #require(handle.fellBack)
        #expect(why.problems.contains { $0.contains("/visual/sparkle") })
    }

    @Test("playRecipe: an invalid recipe without a playable fallback plays nothing")
    func refused() {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        for fallback in [nil, "not_here"] {
            let handle = engine.playRecipe(HaloFXRecipe(json: Self.invalid(fallback: fallback)), in: surface)
            guard case .refused = handle.phase else { Issue.record("played: \(handle)"); continue }
        }
        #expect(surface.handles.isEmpty)
    }

    @Test("register: a valid recipe joins the library; an invalid one or a taken id changes nothing")
    func register() throws {
        let engine = HaloFXEngine()
        let before = engine.library.ids.count
        try engine.register(HaloFXRecipe(json: Self.valid))
        #expect(engine.library.contains("test.spark"))
        try engine.register(HaloFXRecipe(json: Self.valid), as: "mine")
        #expect(engine.library.ids.count == before + 2)
        #expect(throws: RecipeProblems.self) { try engine.register(HaloFXRecipe(json: Self.valid)) }
        #expect(throws: RecipeProblems.self) { try engine.register(HaloFXRecipe(json: Self.invalid(fallback: nil))) }
        #expect(engine.library.ids.count == before + 2)
        let surface = HaloFXSurface()
        #expect(engine.play("mine", in: surface).phase == .preparing)
    }

    @Test("legacy recipes register through migration")
    func legacy() throws {
        let engine = HaloFXEngine(library: .empty)
        let legacy = #"{"id":"old","space":"outdoor","text":"","layers":[{"kind":"spark","layer":"light","count":5,"colors":[[1,1,1]],"x":[0,1],"y":[0,1],"delay":0,"life":1,"size":2}],"cues":[],"haptics":[]}"#
        try engine.register(HaloFXRecipe(json: legacy))
        #expect(engine.library.contains("old"))
    }

    @Test("preview: silent and still whatever the reader's settings, and loops until stopped")
    func preview() throws {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let handle = engine.preview(.id(engine.library.ids[0]), options: .init(seed: 3, loops: true), in: surface)
        let play = try #require(surface.plays.first)
        #expect(!play.preferences.sound && !play.preferences.haptics)
        #expect(play.loops)
        surface.ended(handle)  // the show ends: it starts again
        #expect(surface.plays.first?.round == 1)
        #expect(!handle.phase.isOver)
        engine.stop(handle)
        #expect(handle.phase == .cancelled)
        #expect(surface.handles.isEmpty)
    }

    @Test("stop: one handle, or every play on every surface; a stopped play stays cancelled")
    func stop() async {
        let engine = HaloFXEngine()
        let a = HaloFXSurface(), b = HaloFXSurface()
        let first = engine.play(engine.library.ids[0], in: a)
        let second = engine.play(engine.library.ids[1], in: b)
        let third = engine.play(engine.library.ids[2], in: b)
        engine.stop(first)
        #expect(first.phase == .cancelled)
        #expect(a.handles.isEmpty && b.handles.count == 2)
        engine.stop()
        #expect(second.phase == .cancelled && third.phase == .cancelled)
        b.ended(second)  // a late finish after a stop
        #expect(second.phase == .cancelled)
        await first.finished()  // returns at once once over
    }

    @Test("a play that ends naturally finishes and wakes its waiters")
    func finishes() async {
        let engine = HaloFXEngine()
        let surface = HaloFXSurface()
        let handle = engine.play(engine.library.ids[0], in: surface)
        handle.advance(to: .playing)
        async let waited: Void = handle.finished()
        surface.ended(handle)
        await waited
        #expect(handle.phase == .finished)
        #expect(surface.handles.isEmpty)
    }

    @Test("validate reports without playing")
    func validate() {
        let engine = HaloFXEngine()
        #expect(engine.validate(Data(Self.valid.utf8)).isPlayable)
        let report = engine.validate(Data(Self.invalid(fallback: "x").utf8))
        #expect(!report.isPlayable)
        #expect(report.fallback == "x")
        #expect(report.id == "test.bad")
        #expect(!engine.validate(Data("not json".utf8)).isPlayable)
    }
}
