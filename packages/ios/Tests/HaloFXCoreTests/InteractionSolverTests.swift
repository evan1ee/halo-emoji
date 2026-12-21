import Foundation
@testable import HaloFXCore
import Testing

@Suite("Halo Emoji Phase 5 Interaction Foundation (Two-Emoji Fight)")
struct InteractionSolverTests {
    @Test("Two-emoji fight compiles deterministically with chained events, impact FX, recoil and synced audio/haptics")
    func twoEmojiFightIntegration() {
        let fight = EffectRecipeV5(
            id: "test.emoji_fight",
            characters: [
                .init(id: "fighter_a", role: "attacker", emoji: "😡", at: [0.24, 0.54], scale: 1.15, zIndex: 2, facing: .right, duration: 3.0),
                .init(id: "fighter_b", role: "defender", emoji: "😤", at: [0.76, 0.54], scale: 1.15, zIndex: 3, facing: .left, duration: 3.0),
            ],
            expressions: [
                .init(character: "fighter_a", expression: ExpressionKind.angryFurious.rawValue, start: 0.1, duration: 1.1),
                .init(character: "fighter_a", expression: ExpressionKind.painStunned.rawValue, start: .event(id: "counter_hit"), duration: 1.2, glyphSwap: "😵", overlayEmoji: "💫"),
                .init(character: "fighter_b", expression: ExpressionKind.confidenceProud.rawValue, start: .event(id: "counter_hit", offset: 0.45), duration: 1.0, glyphSwap: "😎"),
            ],
            actions: [
                .init(id: "face_off", kind: InteractionActionKind.relationFaceEachOther.rawValue, actors: ["fighter_a", "fighter_b"], start: .seconds(0.0), duration: 2.9),
                .init(id: "lunge_1", kind: InteractionActionKind.actionAttack.rawValue, actor: "fighter_a", target: "fighter_b", start: .seconds(0.40), duration: 0.50),
                .init(id: "evade_1", kind: InteractionActionKind.actionDodge.rawValue, actor: "fighter_b", from: "fighter_a", start: .event(id: "lunge_1.peak", offset: -0.08), duration: 0.36),
                .init(id: "counter", kind: InteractionActionKind.actionAttack.rawValue, actor: "fighter_b", target: "fighter_a", start: .event(id: "evade_1.end", offset: 0.04), duration: 0.44, emits: "counter_hit"),
                .init(id: "recoil_a", kind: InteractionActionKind.actionRecoil.rawValue, actor: "fighter_a", from: "fighter_b", start: .event(id: "counter_hit"), duration: 0.65, intensity: 1.0),
                .init(id: "recoil_b", kind: InteractionActionKind.actionRecoil.rawValue, actor: "fighter_b", from: "fighter_a", start: .event(id: "counter_hit"), duration: 0.35, intensity: 0.45),
            ],
            fx: [
                .init(fx: FXKind.impactFlash.rawValue, at: .event(id: "counter_hit", offsetX: 0, offsetY: 0), start: .event(id: "counter_hit"), duration: 0.22),
                .init(fx: FXKind.impactShockwave.rawValue, at: .event(id: "counter_hit", offsetX: 0, offsetY: 0), start: .event(id: "counter_hit"), duration: 0.55),
                .init(fx: FXKind.impactSparks.rawValue, at: .event(id: "counter_hit", offsetX: 0, offsetY: 0), start: .event(id: "counter_hit"), duration: 0.75),
            ],
            audioCues: [
                .init(t: .event(id: "lunge_1.start"), kind: .swoosh, intensity: 0.65),
                .init(t: .event(id: "counter_hit"), kind: .boom, intensity: 1.0),
            ],
            hapticEvents: [
                .init(t: .event("counter_hit", offset: 0), kind: "thud", intensity: .init(1, 1), sharpness: 0.8),
            ]
        )

        #expect(fight.problems.isEmpty)

        var stageA = EffectStage(seed: 2026, size: CGSize(width: 390, height: 844))
        var stageB = EffectStage(seed: 2026, size: CGSize(width: 390, height: 844))
        let eventsA = fight.compile(into: &stageA)
        let eventsB = fight.compile(into: &stageB)

        // Determinism: identical EventTable and poses for the same seed.
        #expect(eventsA == eventsB)
        guard let hit = eventsA["counter_hit"] else {
            Issue.record("Expected counter_hit event to fire")
            return
        }
        #expect(hit.time > 0.9 && hit.time < 1.8)

        // Impact FX, audio boom, and haptic thud all synchronize with counter_hit.time.
        #expect(stageA.script.flashes.contains { abs($0.time - hit.time) < 1e-6 })
        #expect(stageA.script.cues.contains { $0.kind == .boom && abs($0.time - hit.time) < 1e-6 })
        #expect(stageA.script.haptics.contains { $0.kind == .thud && abs($0.time - hit.time) < 1e-6 })

        // Fighter A swaps to stunned 😵 after counter_hit and recoils leftward.
        let trackA = stageA.script.characters.first { $0.id == "fighter_a" }
        let poseAfterHit = trackA?.pose(at: hit.time + 0.15)
        #expect(poseAfterHit?.emoji == "😵")
        #expect((poseAfterHit?.x ?? 1.0) < 0.24)
    }
}
