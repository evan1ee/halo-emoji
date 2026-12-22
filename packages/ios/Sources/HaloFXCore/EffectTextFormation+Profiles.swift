#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// The per-effect element profiles: which native elements, motion and colours spell a message for each hand-written
// effect. Recipes borrow one through `text`; an effect without one uses `defaultProfile`.
extension EffectTextFormation {

    package static let defaultProfile = Profile(
        shape: .confetti, spawn: .popIn, hold: .gentleBob, disperse: .flutterDown, additive: false,
        colors: [.init(red: 1, green: 0.38, blue: 0.48), .init(red: 0.98, green: 0.80, blue: 0.12),
                 .init(red: 0.28, green: 0.76, blue: 0.98), .init(red: 0.66, green: 0.54, blue: 0.98)],
        minBackdrop: 0.50, backdropColor: EffectColor(red: 0.05, green: 0.06, blue: 0.11)
    )

    package static func profile(for effect: String, in library: EffectLibrary) -> Profile {
        explicitProfile(for: effect, in: library) ?? defaultProfile
    }

    /// A recipe effect borrows the profile of the hand-written effect it names in `text`.
    package static func explicitProfile(for effect: String, in library: EffectLibrary) -> Profile? {
        if let recipe = library.recipe(effect) {
            return library.recipe(recipe.text) == nil ? handwrittenProfile(for: recipe.text) : nil
        }
        return handwrittenProfile(for: effect)
    }

    private static func handwrittenProfile(for effect: String) -> Profile? {
        switch effect {
        // Fireworks & celestial bursts
        case "fireworks", "comet":
            return Profile(
                shape: .spark, spawn: .burst, hold: .shimmer, disperse: .gravity, additive: true,
                colors: [.init(red: 1, green: 0.82, blue: 0.4), .init(red: 1, green: 0.36, blue: 0.56),
                         .init(red: 0.36, green: 0.88, blue: 0.9), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 1, green: 0.95, blue: 0.69)],
                minBackdrop: 0.62, backdropColor: EffectColor(red: 0.02, green: 0.03, blue: 0.1)
            )
        case "firecrackers":
            return Profile(
                shape: .spark, spawn: .burst, hold: .glitchJitter, disperse: .crackle, additive: true,
                colors: [.init(red: 0.96, green: 0.25, blue: 0.22), .init(red: 0.99, green: 0.52, blue: 0.12),
                         .init(red: 0.98, green: 0.80, blue: 0.08), .init(red: 1, green: 0.94, blue: 0.58)],
                minBackdrop: 0.58, backdropColor: EffectColor(red: 0.10, green: 0.02, blue: 0.02)
            )
        // Festive coins, cash & champagne
        case "red_envelopes":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.92, green: 0.18, blue: 0.18), .init(red: 1, green: 0.82, blue: 0.24),
                         .init(red: 1, green: 0.50, blue: 0.18), .init(red: 1, green: 0.93, blue: 0.58)],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.12, green: 0.02, blue: 0.02)
            )
        case "make_it_rain":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.16, green: 0.78, blue: 0.38), .init(red: 0.38, green: 0.90, blue: 0.52),
                         .init(red: 1, green: 0.84, blue: 0.26), .init(red: 0.12, green: 0.64, blue: 0.30)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.03, green: 0.09, blue: 0.05)
            )
        case "golden_rain":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .gravity, additive: false,
                colors: [.init(red: 1, green: 0.86, blue: 0.34), .init(red: 0.98, green: 0.72, blue: 0.16),
                         .init(red: 1, green: 0.95, blue: 0.68), .white],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.08, green: 0.05, blue: 0.02)
            )
        case "champagne", "cheers":
            return Profile(
                shape: .coin, spawn: .fountain, hold: .shimmer, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.86, blue: 0.40), .init(red: 0.98, green: 0.74, blue: 0.20),
                         .init(red: 1, green: 0.95, blue: 0.74), .white],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.08, green: 0.05, blue: 0.02)
            )
        case "victory", "first_place", "gold_star", "standing_ovation":
            return Profile(
                shape: .coin, spawn: .corners, hold: .shimmer, disperse: .gravity, additive: false,
                colors: [.init(red: 1, green: 0.84, blue: 0.28), .init(red: 1, green: 0.94, blue: 0.62),
                         .init(red: 0.96, green: 0.66, blue: 0.14), .white],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.07, green: 0.05, blue: 0.02)
            )
        // Confetti, party & comic pop
        case "celebration", "graduation_caps":
            return Profile(
                shape: .confetti, spawn: .corners, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 1, green: 0.30, blue: 0.43), .init(red: 0.98, green: 0.80, blue: 0.08),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.20, green: 0.83, blue: 0.60),
                         .init(red: 0.65, green: 0.55, blue: 0.98), .init(red: 0.98, green: 0.57, blue: 0.24)],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.05, green: 0.06, blue: 0.11)
            )
        case "birthday_cake":
            return Profile(
                shape: .ember, spawn: .fountain, hold: .heatRise, disperse: .popBurst, additive: true,
                colors: [.init(red: 1, green: 0.85, blue: 0.35), .init(red: 1, green: 0.52, blue: 0.28),
                         .init(red: 1, green: 0.45, blue: 0.68), .init(red: 0.42, green: 0.86, blue: 1)],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.08, green: 0.04, blue: 0.12)
            )
        case "popcorn_pop", "pizza_party":
            return Profile(
                shape: .confetti, spawn: .fountain, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.88, blue: 0.36), .init(red: 0.98, green: 0.42, blue: 0.22),
                         .init(red: 1, green: 0.96, blue: 0.76), .init(red: 0.96, green: 0.64, blue: 0.18)],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.09, green: 0.05, blue: 0.03)
            )
        case "lol", "silly_honk", "facepalm", "drumroll", "pinata", "chefs_kiss":
            return Profile(
                shape: .confetti, spawn: .popIn, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.36, blue: 0.48), .init(red: 1, green: 0.82, blue: 0.16),
                         .init(red: 0.24, green: 0.78, blue: 0.98), .init(red: 0.68, green: 0.48, blue: 0.98)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.05, green: 0.06, blue: 0.12)
            )
        case "balloons", "baby_arrival":
            return Profile(
                shape: .balloon, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.36, blue: 0.56), .init(red: 1, green: 0.62, blue: 0.11),
                         .init(red: 0.18, green: 0.77, blue: 0.71), .init(red: 0.61, green: 0.36, blue: 0.90),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.98, green: 0.80, blue: 0.08)],
                minBackdrop: 0.44, backdropColor: EffectColor(red: 0.05, green: 0.06, blue: 0.13)
            )
        // Love & warmth
        case "heart", "heart_rain", "heartbeat", "blush":
            return Profile(
                shape: .heart, spawn: .swirl, hold: .heartbeat, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.18, blue: 0.39), .init(red: 1, green: 0.42, blue: 0.62),
                         .init(red: 1, green: 0.62, blue: 0.73), .init(red: 0.96, green: 0.25, blue: 0.37)],
                minBackdrop: 0.52, backdropColor: EffectColor(red: 0.11, green: 0.03, blue: 0.07)
            )
        case "hug", "love_lock", "cuddle_bear":
            return Profile(
                shape: .heart, spawn: .sidesMeet, hold: .heartbeat, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.42, blue: 0.52), .init(red: 1, green: 0.68, blue: 0.42),
                         .init(red: 1, green: 0.76, blue: 0.80), .init(red: 0.96, green: 0.34, blue: 0.46)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.11, green: 0.04, blue: 0.06)
            )
        case "flying_kisses", "love_letter", "starry_kiss", "forever_infinity":
            return Profile(
                shape: .heart, spawn: .swirl, hold: .shimmer, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.26, blue: 0.52), .init(red: 1, green: 0.58, blue: 0.76),
                         .init(red: 1, green: 0.84, blue: 0.46), .white],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.10, green: 0.03, blue: 0.08)
            )
        case "cupid_arrow", "red_thread":
            return Profile(
                shape: .heart, spawn: .sidesMeet, hold: .wave, disperse: .wander, additive: false,
                colors: [.init(red: 0.96, green: 0.14, blue: 0.30), .init(red: 1, green: 0.42, blue: 0.56),
                         .init(red: 1, green: 0.76, blue: 0.82), .init(red: 1, green: 0.84, blue: 0.40)],
                minBackdrop: 0.52, backdropColor: EffectColor(red: 0.11, green: 0.02, blue: 0.05)
            )
        // Petals & botanicals
        case "cherry_blossom", "sakura_night", "paper_cranes":
            return Profile(
                shape: .petal, spawn: .windLeft, hold: .gentleBob, disperse: .windRight, additive: false,
                colors: [.init(red: 1, green: 0.72, blue: 0.84), .init(red: 1, green: 0.56, blue: 0.72),
                         .init(red: 1, green: 0.84, blue: 0.91), .init(red: 1, green: 0.94, blue: 0.96)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.09, green: 0.04, blue: 0.09)
            )
        case "flower_bouquet", "tropical_bloom", "zen_lotus", "wedding_bells", "housewarming":
            return Profile(
                shape: .petal, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.62, blue: 0.78), .init(red: 1, green: 0.84, blue: 0.42),
                         .init(red: 0.62, green: 0.90, blue: 0.74), .init(red: 1, green: 0.94, blue: 0.96)],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.08, green: 0.05, blue: 0.08)
            )
        case "rose_petals":
            return Profile(
                shape: .petal, spawn: .top, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.86, green: 0.11, blue: 0.25), .init(red: 0.95, green: 0.24, blue: 0.37),
                         .init(red: 0.72, green: 0.08, blue: 0.20), .init(red: 1, green: 0.45, blue: 0.55)],
                minBackdrop: 0.52, backdropColor: EffectColor(red: 0.10, green: 0.02, blue: 0.05)
            )
        case "autumn_leaves":
            return Profile(
                shape: .leaf, spawn: .windLeft, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.92, green: 0.42, blue: 0.12), .init(red: 0.84, green: 0.24, blue: 0.14),
                         .init(red: 0.96, green: 0.68, blue: 0.14), .init(red: 0.76, green: 0.32, blue: 0.10)],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.09, green: 0.05, blue: 0.03)
            )
        case "lucky_clovers", "spring_sprout":
            return Profile(
                shape: .leaf, spawn: .top, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.16, green: 0.78, blue: 0.38), .init(red: 0.38, green: 0.90, blue: 0.52),
                         .init(red: 0.72, green: 0.96, blue: 0.48), .init(red: 0.10, green: 0.62, blue: 0.28)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.03, green: 0.09, blue: 0.05)
            )
        // Snow, ice & crystals
        case "snow", "alpine_gust":
            return Profile(
                shape: .flake, spawn: .top, hold: .freezeLock, disperse: .waveWash, additive: false,
                colors: [.white, .init(red: 0.88, green: 0.95, blue: 1), .init(red: 0.73, green: 0.90, blue: 0.99)],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.04, green: 0.08, blue: 0.16)
            )
        case "freeze", "brain_freeze":
            return Profile(
                shape: .crystal, spawn: .edgeFreeze, hold: .freezeLock, disperse: .shatter, additive: false,
                colors: [.init(red: 0.68, green: 0.94, blue: 1), .init(red: 0.42, green: 0.82, blue: 1),
                         .white, .init(red: 0.82, green: 0.96, blue: 1)],
                minBackdrop: 0.58, backdropColor: EffectColor(red: 0.03, green: 0.08, blue: 0.18)
            )
        case "shield_up":
            return Profile(
                shape: .crystal, spawn: .edgeFreeze, hold: .freezeLock, disperse: .shatter, additive: true,
                colors: [.init(red: 0.28, green: 0.78, blue: 1), .init(red: 0.46, green: 0.92, blue: 1),
                         .init(red: 0.36, green: 0.56, blue: 1), .white],
                minBackdrop: 0.60, backdropColor: EffectColor(red: 0.02, green: 0.06, blue: 0.14)
            )
        case "crown_royalty", "ring_sparkle":
            return Profile(
                shape: .crystal, spawn: .beamDown, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.white, .init(red: 1, green: 0.88, blue: 0.44),
                         .init(red: 0.80, green: 0.94, blue: 1), .init(red: 1, green: 0.78, blue: 0.88)],
                minBackdrop: 0.60, backdropColor: EffectColor(red: 0.04, green: 0.04, blue: 0.12)
            )
        case "crystal_aura", "prism_beam", "magic_wand", "spellbook", "genie_lamp":
            return Profile(
                shape: .crystal, spawn: .vortexIn, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 0.68, green: 0.46, blue: 1), .init(red: 0.36, green: 0.88, blue: 1),
                         .init(red: 1, green: 0.48, blue: 0.86), .white],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.04, green: 0.03, blue: 0.12)
            )
        // Water, bubbles & waves
        case "love_bubbles", "bubble_tea":
            return Profile(
                shape: .bubble, spawn: .bottom, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.64, blue: 0.82), .init(red: 0.74, green: 0.92, blue: 1),
                         .init(red: 0.92, green: 0.78, blue: 0.58), .white],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.06, green: 0.06, blue: 0.12)
            )
        case "ocean_wave", "jellyfish", "coral_reef":
            return Profile(
                shape: .bubble, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.init(red: 0.24, green: 0.84, blue: 0.98), .init(red: 0.48, green: 0.96, blue: 0.92),
                         .init(red: 0.66, green: 0.62, blue: 1), .white],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.02, green: 0.07, blue: 0.15)
            )
        case "rain", "umbrella":
            return Profile(
                shape: .drop, spawn: .matrixDrop, hold: .wave, disperse: .gravity, additive: false,
                colors: [.init(red: 0.68, green: 0.85, blue: 0.98), .init(red: 0.52, green: 0.74, blue: 0.95), .white],
                minBackdrop: 0.54, backdropColor: EffectColor(red: 0.04, green: 0.07, blue: 0.13)
            )
        // Winged creatures & flight
        case "butterflies":
            return Profile(
                shape: .butterfly, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 0.98, green: 0.68, blue: 0.24), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 0.22, green: 0.78, blue: 0.94), .init(red: 0.98, green: 0.46, blue: 0.72)],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.04, green: 0.07, blue: 0.10)
            )
        case "spooky_bats":
            return Profile(
                shape: .wing, spawn: .edgeFreeze, hold: .vortexHum, disperse: .wander, additive: false,
                colors: [.init(red: 0.68, green: 0.42, blue: 0.98), .init(red: 0.96, green: 0.54, blue: 0.18),
                         .init(red: 0.46, green: 0.28, blue: 0.78), .init(red: 0.86, green: 0.78, blue: 1)],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.05, green: 0.02, blue: 0.09)
            )
        case "duck_parade":
            return Profile(
                shape: .wing, spawn: .popIn, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.init(red: 1, green: 0.84, blue: 0.22), .init(red: 1, green: 0.62, blue: 0.18),
                         .init(red: 0.42, green: 0.84, blue: 0.98), .white],
                minBackdrop: 0.48, backdropColor: EffectColor(red: 0.04, green: 0.09, blue: 0.14)
            )
        // Stars, night & warm encouragement
        case "star_shower", "sparkles", "good_night", "full_moon":
            return Profile(
                shape: .star, spawn: .swirl, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 1, green: 0.90, blue: 0.48), .init(red: 1, green: 0.78, blue: 0.22),
                         .white, .init(red: 0.76, green: 0.88, blue: 1)],
                minBackdrop: 0.62, backdropColor: EffectColor(red: 0.03, green: 0.04, blue: 0.12)
            )
        case "thank_you", "you_got_this", "new_journey", "slow_dance", "get_well_soon", "puzzle_piece":
            return Profile(
                shape: .star, spawn: .swirl, hold: .gentleBob, disperse: .floatUp, additive: true,
                colors: [.init(red: 1, green: 0.86, blue: 0.48), .init(red: 0.56, green: 0.90, blue: 0.82),
                         .init(red: 1, green: 0.68, blue: 0.78), .white],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.04, green: 0.05, blue: 0.11)
            )
        case "sunshine", "spotlight", "sun_after_rain", "lighthouse":
            return Profile(
                shape: .spark, spawn: .beamDown, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 1, green: 0.88, blue: 0.36), .init(red: 1, green: 0.74, blue: 0.18),
                         .init(red: 1, green: 0.96, blue: 0.76), .white],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.08, green: 0.06, blue: 0.02)
            )
        // Fireflies & warm lanterns
        case "fireflies", "holiday_lights", "sunset_glow":
            return Profile(
                shape: .firefly, spawn: .random, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 0.99, green: 0.94, blue: 0.54), .init(red: 0.98, green: 0.76, blue: 0.24),
                         .init(red: 1, green: 0.48, blue: 0.30), .init(red: 0.75, green: 0.95, blue: 0.46)],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.03, green: 0.05, blue: 0.08)
            )
        case "sky_lanterns", "diwali_lamps", "blow_candles":
            return Profile(
                shape: .ember, spawn: .bottom, hold: .heatRise, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.76, blue: 0.26), .init(red: 1, green: 0.52, blue: 0.18),
                         .init(red: 1, green: 0.90, blue: 0.54), .white],
                minBackdrop: 0.62, backdropColor: EffectColor(red: 0.05, green: 0.04, blue: 0.10)
            )
        // Fire, embers & volcanic eruption
        case "fired_up", "campfire", "volcano", "phoenix", "rocket_launch":
            return Profile(
                shape: .ember, spawn: .fountain, hold: .heatRise, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.34, blue: 0.14), .init(red: 1, green: 0.62, blue: 0.12),
                         .init(red: 1, green: 0.88, blue: 0.34), .white],
                minBackdrop: 0.60, backdropColor: EffectColor(red: 0.10, green: 0.03, blue: 0.02)
            )
        case "dragon_flight":
            return Profile(
                shape: .ember, spawn: .vortexIn, hold: .vortexHum, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.26, blue: 0.18), .init(red: 1, green: 0.76, blue: 0.20),
                         .init(red: 1, green: 0.92, blue: 0.50), .white],
                minBackdrop: 0.62, backdropColor: EffectColor(red: 0.09, green: 0.02, blue: 0.03)
            )
        // Steam, mist & breeze
        case "cozy_steam", "warm_bowl", "steam_puff", "sleepy_zzz", "morning_fog":
            return Profile(
                shape: .wisp, spawn: .bottom, hold: .heatRise, disperse: .steamDissipate, additive: false,
                colors: [.init(red: 1, green: 0.94, blue: 0.86), .init(red: 0.96, green: 0.84, blue: 0.70),
                         .init(red: 0.88, green: 0.84, blue: 0.96), .white],
                minBackdrop: 0.52, backdropColor: EffectColor(red: 0.07, green: 0.05, blue: 0.06)
            )
        case "dandelion_wishes", "wind_gust":
            return Profile(
                shape: .wisp, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.white, .init(red: 0.86, green: 0.95, blue: 1),
                         .init(red: 0.95, green: 0.98, blue: 0.86)],
                minBackdrop: 0.50, backdropColor: EffectColor(red: 0.04, green: 0.08, blue: 0.12)
            )
        case "ghost_boo", "ninja_vanish":
            return Profile(
                shape: .wisp, spawn: .edgeFreeze, hold: .vortexHum, disperse: .steamDissipate, additive: false,
                colors: [.init(red: 0.82, green: 0.86, blue: 1), .init(red: 0.62, green: 0.54, blue: 0.96),
                         .white, .init(red: 0.46, green: 0.86, blue: 0.92)],
                minBackdrop: 0.62, backdropColor: EffectColor(red: 0.04, green: 0.03, blue: 0.09)
            )
        // Impacts & collisions
        case "boom", "mind_blown", "mic_drop":
            return Profile(
                shape: .spark, spawn: .burst, hold: .glitchJitter, disperse: .shatter, additive: true,
                colors: [.init(red: 1, green: 0.42, blue: 0.16), .init(red: 1, green: 0.84, blue: 0.24),
                         .init(red: 1, green: 0.26, blue: 0.42), .white],
                minBackdrop: 0.60, backdropColor: EffectColor(red: 0.09, green: 0.03, blue: 0.04)
            )
        case "slap", "high_five", "fist_bump", "ribbon_cut":
            return Profile(
                shape: .spark, spawn: .sidesMeet, hold: .shimmer, disperse: .shatter, additive: true,
                colors: [.init(red: 1, green: 0.82, blue: 0.28), .init(red: 1, green: 0.44, blue: 0.34),
                         .init(red: 0.42, green: 0.86, blue: 1), .white],
                minBackdrop: 0.56, backdropColor: EffectColor(red: 0.07, green: 0.04, blue: 0.08)
            )
        // Electric, digital & neon
        case "lightning":
            return Profile(
                shape: .spark, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.56, green: 0.86, blue: 1), .init(red: 0.72, green: 0.54, blue: 1), .white],
                minBackdrop: 0.66, backdropColor: EffectColor(red: 0.02, green: 0.04, blue: 0.12)
            )
        case "red_alert":
            return Profile(
                shape: .pixel, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 1, green: 0.18, blue: 0.22), .init(red: 1, green: 0.48, blue: 0.16),
                         .init(red: 1, green: 0.84, blue: 0.26), .white],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.14, green: 0.02, blue: 0.02)
            )
        case "glitch_rain", "level_up":
            return Profile(
                shape: .pixel, spawn: .matrixDrop, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.16, green: 0.96, blue: 0.56), .init(red: 0.28, green: 0.86, blue: 1),
                         .init(red: 0.96, green: 0.32, blue: 0.84), .white],
                minBackdrop: 0.66, backdropColor: EffectColor(red: 0.02, green: 0.06, blue: 0.05)
            )
        case "ufo_beam":
            return Profile(
                shape: .pixel, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.24, green: 0.98, blue: 0.68), .init(red: 0.42, green: 0.92, blue: 1),
                         .init(red: 0.76, green: 1, blue: 0.52), .white],
                minBackdrop: 0.66, backdropColor: EffectColor(red: 0.02, green: 0.07, blue: 0.08)
            )
        case "disco_ball", "music_vibe":
            return Profile(
                shape: .pixel, spawn: .burst, hold: .wave, disperse: .glitchOut, additive: true,
                colors: [.init(red: 1, green: 0.28, blue: 0.76), .init(red: 0.24, green: 0.88, blue: 1),
                         .init(red: 1, green: 0.86, blue: 0.24), .init(red: 0.68, green: 0.40, blue: 1)],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.04, green: 0.02, blue: 0.12)
            )
        // Cosmic vortices & singularities
        case "black_hole", "portal", "time_warp", "solar_eclipse":
            return Profile(
                shape: .spark, spawn: .vortexIn, hold: .vortexHum, disperse: .implode, additive: true,
                colors: [.init(red: 0.68, green: 0.36, blue: 1), .init(red: 0.28, green: 0.84, blue: 1),
                         .init(red: 1, green: 0.64, blue: 0.26), .white],
                minBackdrop: 0.68, backdropColor: EffectColor(red: 0.02, green: 0.01, blue: 0.07)
            )
        // Aurora, rainbow & energy waves
        case "aurora", "rainbow", "recharge":
            return Profile(
                shape: .firefly, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: true,
                colors: [.init(red: 0.20, green: 0.92, blue: 0.72), .init(red: 0.34, green: 0.78, blue: 0.98),
                         .init(red: 0.68, green: 0.48, blue: 0.98), .init(red: 0.98, green: 0.84, blue: 0.32)],
                minBackdrop: 0.64, backdropColor: EffectColor(red: 0.02, green: 0.05, blue: 0.10)
            )
        default:
            return nil
        }
    }
}
