import CoreGraphics
import Foundation
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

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

    /// Wave B (recipes from EffectRecipes.json), seed 7, normal intensity, 390×844.
    static let waveB: [String: String] = [
        "kite_festival": "cbcde2884301f0b",
        "promotion": "35a9407abe72cfc6",
        "retirement": "ffe38fff4d6f5a03",
        "cheer_squad": "6b61904f1f589311",
        "first_day": "cc7767a248cb01a7",
        "golden_ticket": "81627e350ae819f3",
        "miss_you": "3115afe11bbdc753",
        "lovebirds": "99e644e61dd6724f",
        "love_potion": "758611b5cd3142f1",
        "love_song": "e5d2daa180020402",
        "chocolate_box": "82d7f3f698d93845",
        "jar_of_hearts": "21046846988629cf",
        "honey_drip": "bbfc2e9246d45288",
        "plot_twist": "d197f99a9cfb9f5f",
        "paper_planes": "691856302aae6725",
        "dino_stomp": "41041bdcf80723ee",
        "bullseye": "2816e08068cf3dd2",
        "peekaboo": "695bed66ec65fe7b",
        "banana_slip": "5effe4e39f0ceaa4",
        "frog_hop": "898b53386ac84f93",
        "jackpot": "e8a61cd4c93d494a",
        "rainy_window": "e792d70dbb4c9c01",
        "night_owl": "e802ab41b09b1f33",
        "stormy": "acae907cf4820394",
        "daydream": "5296ae2b93de755f",
        "in_the_zone": "14b563e041057eae",
        "slow_sunday": "65846ee2383b160",
        "brew_calm": "2652c1f2a337dec5",
        "thunderstorm": "5a1c02f9d5919759",
        "golden_fields": "84e6bb5ed87ae011",
        "glow_forest": "5a8ec03349eb7429",
        "bee_buzz": "4e3888d22e8fdb44",
        "whale_song": "d3b86b4c3931f194",
        "desert_heat": "3c66e46e939360ad",
        "waterfall": "c726e6298886a5ca",
        "fairy_dust": "af02e8fbced06f87",
        "constellation": "6f35ff914c00ff6",
        "planet_rings": "61483522ddf00dc5",
        "unicorn_dash": "94fad66e88b99636",
        "magic_mirror": "14a70d8cd4a20189",
        "levitation": "29c8f20cfc574b74",
        "moon_phases": "c7dd6d647f4b4368",
        "proud_of_you": "50c12b7fe667dc58",
        "care_package": "ba7b3e7be71dfc22",
        "finish_line": "d09579e8f9039e60",
        "study_buddy": "b6e3ccc22aa8a093",
        "summit": "64ea900b10188953",
    ]

    /// Effects that promise calm: no flash and no shake.
    static let calm: Set<String> = [
        "morning_fog", "lighthouse", "sun_after_rain", "paper_cranes", "rainy_window", "night_owl", "daydream", "in_the_zone",
        "slow_sunday", "brew_calm", "whale_song", "levitation", "moon_phases", "miss_you", "golden_fields", "glow_forest",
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
        // Optional and struct payloads print module-qualified type names. The pins were taken in Halo, where the engine's
        // module was `HaloDesignSystem`, so the plan types' module (`HaloFXCore` since the M1 split) is spelled back to keep
        // comparing behaviour, not names.
        let shapes = (script.back + script.light + script.front).map { "\($0.motion)|\(String(describing: $0.material))" }
            .joined(separator: ";").replacingOccurrences(of: "HaloFXCore.", with: "HaloDesignSystem.")
        return String(shapes.utf8.reduce(numbers) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }, radix: 16)
    }

    @Test("every Wave A effect is registered and keeps its pinned show", arguments: waveA.keys.sorted())
    func waveAGolden(effect: String) {
        #expect(EffectLibrary.complete.contains(effect))
        let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
        #expect(Self.hash(script) == Self.waveA[effect], "\(effect) golden: now \(Self.hash(script))")
    }

    @Test("Wave A effects come after the original 119 in the registry (the similarity census relies on it)")
    func waveAOrder() {
        let ids = EffectLibrary.complete.ids
        #expect(ids.count >= 119 + Self.waveA.count)
        #expect(Set(ids.dropFirst(119).prefix(Self.waveA.count)) == Set(Self.waveA.keys))
    }

    @Test("every Wave B recipe is registered and keeps its pinned show", arguments: waveB.keys.sorted())
    func waveBGolden(effect: String) {
        #expect(EffectLibrary.complete.contains(effect))
        let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
        #expect(Self.hash(script) == Self.waveB[effect], "\(effect) golden: now \(Self.hash(script))")
    }

    @Test("Wave B recipes follow Wave A in the registry (the similarity census relies on it)")
    func waveBOrder() {
        let ids = EffectLibrary.complete.ids
        let start = 119 + Self.waveA.count
        #expect(ids.count >= start + Self.waveB.count)
        #expect(Set(ids.dropFirst(start).prefix(Self.waveB.count)) == Set(Self.waveB.keys))
    }

    @Test("calm expansion effects never flash or shake, and nothing in the expansion flashes harder than 0.2")
    func expansionSensory() {
        for effect in Array(Self.waveA.keys) + Array(Self.waveB.keys) {
            let script = EffectScript(effect: effect, seed: 7, size: Self.phone)
            #expect(script.flashes.allSatisfy { $0.strength <= 0.2 }, "\(effect) flash strength")
            if Self.calm.contains(effect) {
                #expect(script.flashes.isEmpty, "\(effect) is calm")
                #expect(script.shakes.isEmpty, "\(effect) is calm")
            }
        }
    }
}
