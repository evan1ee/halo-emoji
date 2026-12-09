import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXArchive
@testable import HaloFXCore
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// Emblems (`EffectEmblem`): the generated geometry parses into closed shapes inside the design box, a variant survives the
/// `trail` round trip, and recipes name emblems by their registry variant (`shape.emblem.<name>`).
@Suite("Effect emblems")
struct EffectEmblemTests {
    @Test("every emblem parses into closed shapes inside the design box")
    func geometry() {
        for emblem in EffectEmblem.allCases {
            let shapes = emblem.shapes
            #expect(shapes.count >= 2, "\(emblem) has a body and shading")
            #expect(shapes.contains { $0.role == .base }, "\(emblem) has a base part")
            for shape in shapes {
                guard case .move = shape.commands.first else {
                    Issue.record("\(emblem) part does not start with a move")
                    continue
                }
                #expect(shape.commands.last == .close, "\(emblem) parts are closed")
                for command in shape.commands {
                    let values: [Double] = switch command {
                    case let .move(x, y), let .line(x, y): [x, y]
                    case let .quad(a, b, x, y): [a, b, x, y]
                    case let .cubic(a, b, c, d, x, y): [a, b, c, d, x, y]
                    case .close: []
                    }
                    #expect(values.allSatisfy { $0 >= -0.5 && $0 <= 0.5 }, "\(emblem) stays in the box")
                }
            }
        }
    }

    @Test("the parser drops what it does not understand instead of failing")
    func parser() {
        #expect(EffectEmblem.parse("M 0 0 L 200 200 Z") == [.move(-0.5, -0.5), .line(0.5, 0.5), .close])
        #expect(EffectEmblem.parse("M 0 X A 1 2 L 100 100") == [.line(0, 0)])
        #expect(EffectEmblem.parse("") == [])
    }

    @Test("a variant survives the trail round trip, and the order is the registry's")
    func trail() {
        for emblem in EffectEmblem.allCases { #expect(EffectEmblem(trail: emblem.trail()) == emblem) }
        #expect(EffectEmblem(trail: 99) == .trophy)
        #expect(EffectEmblem(trail: EffectEmblem.rose.trail(settled: true)) == .rose)
        #expect(EffectEmblem.isSettled(trail: EffectEmblem.rose.trail(settled: true)))
        #expect(!EffectEmblem.isSettled(trail: EffectEmblem.rose.trail()))
        #expect(EffectEmblem.allCases.prefix(3).map(\.rawValue) == ["trophy", "crown", "rose"])
        #expect(EffectEmblem.heartHands.rawValue == "heartHands")
    }

    @Test("a recipe names an emblem by its variant; a wrong or misplaced name is a problem")
    func recipes() throws {
        let good = try EffectRecipeTests.recipe("""
        {"id":"t","space":"studio","text":"heart","cues":[],"haptics":[],
         "layers":[{"kind":"emblem","emblem":"crown","layer":"front","count":2,"colors":[[1,0.8,0.2]],"delay":0,"life":1,"size":90}]}
        """)
        #expect(good.problems.isEmpty, "\(good.problems)")
        var stage = EffectStage(seed: 3, size: EffectRecipeTests.phone)
        stage.perform(good)
        #expect(stage.script.front.count == 2)
        #expect(stage.script.front.allSatisfy { $0.kind == .emblem && EffectEmblem(trail: $0.trail) == .crown })

        let bad = try EffectRecipeTests.recipe("""
        {"id":"t","space":"studio","text":"heart","cues":[],"haptics":[],
         "layers":[{"kind":"emblem","emblem":"dragon","layer":"front","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":9},
                   {"kind":"emblem","layer":"light","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":9},
                   {"kind":"spark","emblem":"crown","layer":"light","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":9},
                   {"kind":"emblem","emblem":"rose","layer":"back","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":9},
                   {"kind":"emblem","emblem":"rose","entrance":"sideways","layer":"front","count":1,"colors":[[1,1,1]],"delay":0,"life":1,"size":9}]}
        """)
        let problems = bad.problems.joined(separator: " | ")
        for word in ["emblem dragon", "emblem missing", "emblem on spark", "emblem not drawn on back", "entrance sideways"] {
            #expect(problems.contains(word), "reports \(word)")
        }
    }

    @Test("adding the emblem key does not change the random draws of a layer")
    func draws() throws {
        func recipe(_ emblem: String) throws -> EffectRecipe {
            try EffectRecipeTests.recipe("""
            {"id":"t","space":"studio","text":"heart","cues":[],"haptics":[],
             "layers":[{"kind":"emblem",\(emblem)"layer":"front","count":5,"colors":[[1,1,1]],"x":[0,1],"delay":[0,1],"life":1,"size":[5,9]}]}
            """)
        }
        let plain = try recipe("")
        let named = try recipe(#""emblem":"rocket","#)
        var a = EffectStage(seed: 11, size: EffectRecipeTests.phone)
        var b = EffectStage(seed: 11, size: EffectRecipeTests.phone)
        a.perform(plain)
        b.perform(named)
        #expect(a.script.front.map(\.origin) == b.script.front.map(\.origin))
        #expect(a.script.front.map(\.size) == b.script.front.map(\.size))
        #expect(b.script.front.allSatisfy { EffectEmblem(trail: $0.trail) == .rocket })
    }
}
