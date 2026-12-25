import Foundation
@testable import HaloFXCore
import HaloFXTestSupport
import Testing

@Suite("Expressions played with the whole body (registry 34)")
struct ExpressionActingTests {
    private static let size = CGSize(width: 390, height: 844)

    private func track(_ expression: String, face: String = "😢", character: String = "", size: CGSize = Self.size) throws -> CharacterTrack {
        let json = """
        { "format": "halo-emoji.recipe", "schema": 5, "id": "ai.acting", "meta": { "name": "Acting", "origin": "ai" },
          "characters": [ { "id": "a", "emoji": "\(face)", "at": [0.5, 0.5], "scale": 2, "start": 0, "duration": 3, "enter": { "style": "none" }, "exit": { "style": "none" }\(character) } ],
          "expressions": [ { "character": "a", "start": 0, "duration": 2.5, \(expression) } ] }
        """
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        var stage = EffectStage(seed: 9, size: size)
        try EffectRecipeReader.readV5(json: object).get().compile(into: &stage)
        return try #require(stage.script.characters.first)
    }

    /// Where an overlay is drawn, in points: the renderers' own sum.
    private func place(_ overlay: CharacterOverlayPose, on pose: CharacterPose) -> SIMD2<Double> {
        let side: Double = pose.flipX ? -1 : 1
        let across: Double = overlay.offsetX * 96 * pose.scaleX * side
        let down: Double = overlay.offsetY * 96 * pose.scaleY
        return SIMD2<Double>(pose.x * 390 + across, pose.y * 844 + down)
    }

    @Test("without `acting`, or at 0, an expression plays as it always has")
    func off() throws {
        let plain = try track(#""expression": "expression.sad.crying""#), zero = try track(#""expression": "expression.sad.crying", "acting": 0"#)
        #expect(plain == zero)
        let layer = try #require(plain.expressions.first)
        for child in Mirror(reflecting: layer).children where child.label == "acting" { #expect(PlanHash.isOmitted(label: "acting", value: child.value)) }
        let pose = try #require(plain.pose(at: 1))
        #expect(pose.flex == CharacterFlex() && pose.overlays.count == 1 && pose.overlays[0].part == nil)
    }

    @Test("each of the 26 moves its body in its own way, within bounds, and the same every time")
    func distinct() {
        var seen: [[Double]] = []
        for kind in ExpressionKind.allCases {
            let act = ExpressionActing.of(kind)
            var line: [Double] = []
            for i in 0...50 {
                let age = Double(i) * 0.05, body = act.body(at: age, phase: 1)
                #expect(body == act.body(at: age, phase: 1))
                #expect(abs(body.bend) <= 1.1 && abs(body.bulge) <= 1.1 && abs(body.squash) <= 0.9, "\(kind) at \(age)")
                line += [body.bend, body.bulge, body.squash]
                for cue in act.cues("💧", at: age, fade: 1) {
                    #expect(cue.offsetX.isFinite && cue.offsetY.isFinite)
                    #expect(cue.scale > 0 && cue.part != nil)
                    #expect((0...1).contains(cue.opacity))
                }
            }
            for (i, other) in seen.enumerated() {
                var total: Double = 0
                for (mine, theirs) in zip(line, other) { total += abs(mine - theirs) }
                let apart: Double = total / Double(line.count)
                #expect(apart > 0.03, "\(kind) moves like \(ExpressionKind.allCases[i])")
            }
            seen.append(line)
        }
    }

    @Test("tears well up in the eyes and run down, also on a turned and mirrored face")
    func tears() throws {
        for turned in ["", #", "rotation": 0.6"#, #", "facing": "left""#] {
            let acted = try track(#""expression": "expression.sad.crying", "acting": 1"#, character: turned)
            let pose = try #require(acted.pose(at: 0.2)), later = try #require(acted.pose(at: 0.7))
            #expect(pose.overlays.count == 1 && later.overlays.count == 2)
            let middle = SIMD2<Double>(pose.x * 390, pose.y * 844)
            let eye: SIMD2<Double> = middle + pose.reach(to: .eyeLeft, on: Self.size)
            let tear = place(pose.overlays[0], on: pose)
            let gap: SIMD2<Double> = tear - eye
            #expect(abs(gap.x) < 12, "\(turned): \(tear) from \(eye)")
            #expect(gap.y >= 0 && gap.y <= 30, "\(turned): \(tear) from \(eye)")
            #expect(place(later.overlays[0], on: later).y > tear.y + 30, "it has run down")
        }
    }

    @Test("what circles a head is above it, also when the character lies on its side")
    func crown() throws {
        for (turned, tolerance) in [("", 40.0), (#", "rotation": -1.57"#, 40)] {
            let pose = try #require(try track(#""expression": "expression.pain.stunned", "acting": 1"#, face: "😵", character: turned).pose(at: 1.5))
            #expect(pose.overlays.count == 3)
            var sum = SIMD2<Double>(0, 0)
            for overlay in pose.overlays { sum += place(overlay, on: pose) }
            let centre = SIMD2<Double>(pose.x * 390, pose.y * 844)
            let gap: SIMD2<Double> = sum / 3 - centre
            #expect(abs(gap.x) < tolerance, "\(turned): \(gap)")
            #expect(gap.y < -60, "\(turned): \(gap)")
        }
    }

    @Test("a recipe's own bend stays, the acting is added to it, and together they keep the bounds")
    func adds() throws {
        let keys = #", "keyframes": [ { "t": 0, "bend": 0.9 } ]"#
        let pose = try #require(try track(#""expression": "expression.sad.disappointed", "acting": 1"#, character: keys).pose(at: 1))
        #expect(pose.flex.bend == 1)
        let half = try #require(try track(#""expression": "expression.sad.disappointed", "acting": 0.5"#).pose(at: 1))
        let full = try #require(try track(#""expression": "expression.sad.disappointed", "acting": 1"#).pose(at: 1))
        let off: Double = full.flex.bend - 2 * half.flex.bend
        #expect(abs(off) < 1e-9)
        #expect(full.flex.bend > 0.4)
    }

    @Test("the emoji a cue draws is known before the show")
    func prewarmed() throws {
        #expect(try track(#""expression": "expression.happy.laughing", "acting": 1"#).expressions.first?.cueEmoji == "💧")
        #expect(try track(#""expression": "expression.happy.laughing""#).expressions.first?.cueEmoji == "💦")
        #expect(try track(#""expression": "expression.happy.laughing", "acting": 1, "overlayEmoji": "🌟""#).expressions.first?.cueEmoji == "🌟")
    }
}
