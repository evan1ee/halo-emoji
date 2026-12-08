import CoreGraphics
import Testing
@testable import HaloDesignSystem

/// Goldens for the iOS-first expansion (docs/effects/expansion/HALO_EFFECTS_EXPANSION_PLAN.md). Each new effect's show at
/// seed 7 is pinned by a hash of every particle (with its motion and material), cue, flash and the backdrop, so a change to its choreography or to its random draw
/// order is caught here, and the web port can be checked against the same numbers.
@Suite("Effects expansion goldens")
struct EffectExpansionTests {
    static let phone = CGSize(width: 390, height: 844)

    /// Wave A, seed 7, normal intensity, 390×844.
    static let waveA: [String: String] = [
        "blow_candles": "96b7bcd1af80cd27",
        "baby_arrival": "e4ccdace10fd47f2",
        "paper_cranes": "8ca0566447788722",
        "sun_after_rain": "9583e003cce25d76",
        "morning_fog": "f92663c52d6f123f",
        "genie_lamp": "6872578c9112af64",
        "lighthouse": "4e46c06ac4bd6f7e",
        "umbrella": "95205cefa9198f36",
        "puzzle_piece": "2ebc198e85f2ed11",
    ]

    static func hash(_ script: EffectScript) -> String {
        let particles: [Double] = (script.back + script.light + script.front).flatMap {
            [$0.origin.x, $0.origin.y, $0.velocity.dx, $0.velocity.dy, $0.delay, $0.life, $0.size, $0.trail, $0.phase]
        }
        let cues: [Double] = script.cues.flatMap { [$0.time, $0.intensity, $0.pan, $0.pitch] }
        let flashes: [Double] = script.flashes.map(\.time)
        let values: [Double] = particles + cues + flashes + [script.duration, Double(script.particleCount), script.backdrop]
        let numbers = values.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ $1.bitPattern) &* 0x0000_0100_0000_01B3 }
        // Motions and materials as text (enum descriptions with shortest-form numbers are stable across runs).
        let shapes = (script.back + script.light + script.front).map { "\($0.motion)|\(String(describing: $0.material))" }.joined(separator: ";")
        return String(shapes.utf8.reduce(numbers) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }, radix: 16)
    }

    @Test("every Wave A effect is registered and keeps its pinned show", arguments: waveA.keys.sorted())
    func waveAGolden(effect: String) {
        #expect(EffectRegistry.contains(effect))
        let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
        #expect(Self.hash(script) == Self.waveA[effect], "\(effect) golden: now \(Self.hash(script))")
    }

    @Test("Wave A effects come after the original 119 in the registry (the similarity census relies on it)")
    func waveAOrder() {
        let ids = EffectRegistry.ids
        #expect(ids.count >= 119 + Self.waveA.count)
        #expect(Set(ids.dropFirst(119).prefix(Self.waveA.count)) == Set(Self.waveA.keys))
    }

    @Test("calm Wave A effects never flash, and nothing in Wave A flashes harder than 0.2")
    func waveASensory() {
        for effect in Self.waveA.keys {
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
            #expect(script.flashes.allSatisfy { $0.strength <= 0.2 }, "\(effect) flash strength")
            if ["morning_fog", "lighthouse", "sun_after_rain", "paper_cranes"].contains(effect) {
                #expect(script.flashes.isEmpty, "\(effect) is calm")
                #expect(script.shakes.isEmpty, "\(effect) is calm")
            }
        }
    }
}
