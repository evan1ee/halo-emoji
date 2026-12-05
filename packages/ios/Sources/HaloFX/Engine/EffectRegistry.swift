import Foundation

/// One effect the engine can play: its wire ID (`EffectID` in HaloDomain) and the choreography that composes its show.
struct EffectDefinition: Sendable {
    let id: String
    let compose: @Sendable (inout EffectStage) -> Void
}

/// Every effect the engine can play, by ID (Halo Effects Engine, D158). The protocol side (emoji, fallback sentence,
/// category, inline or full-screen) is `HaloDomain.EffectCatalog`; a test keeps the two lists the same.
///
/// Adding an effect: write a choreography in `Library/` (an `EffectStage` extension), add one line here and a descriptor in
/// the catalog. Playback, timing, sound, haptics, Low Power thinning and cleanup come from the engine.
public enum EffectRegistry {
    static let definitions: [EffectDefinition] = [
        .init(id: "fireworks") { $0.fireworks() },
        .init(id: "firecrackers") { $0.firecrackers() },
        .init(id: "celebration") { $0.celebration() },
        .init(id: "balloons") { $0.balloons() },
        .init(id: "sparkles") { $0.sparkles() },
        .init(id: "heart") { $0.hearts() },
        .init(id: "heart_rain") { $0.heartRain() },
        .init(id: "hug") { $0.hug() },
        .init(id: "star_shower") { $0.starShower() },
        .init(id: "cherry_blossom") { $0.cherryBlossom() },
        .init(id: "snow") { $0.snow() },
        // Express (D159).
        .init(id: "champagne") { $0.champagne() },
        .init(id: "golden_rain") { $0.goldenRain() },
        .init(id: "victory") { $0.victory() },
        .init(id: "heartbeat") { $0.heartbeat() },
        .init(id: "rose_petals") { $0.rosePetals() },
        .init(id: "love_bubbles") { $0.loveBubbles() },
        .init(id: "lol") { $0.lol() },
        .init(id: "boom") { $0.boom() },
        .init(id: "slap") { $0.slap() },
        .init(id: "sunshine") { $0.sunshine() },
        .init(id: "rain") { $0.rainyMood() },
        .init(id: "good_night") { $0.goodNight() },
        .init(id: "fired_up") { $0.firedUp() },
        .init(id: "mind_blown") { $0.mindBlown() },
        .init(id: "autumn_leaves") { $0.autumnLeaves() },
        .init(id: "butterflies") { $0.butterflies() },
        .init(id: "fireflies") { $0.fireflies() },
        .init(id: "lightning") { $0.lightning() },
        .init(id: "aurora") { $0.aurora() },
        .init(id: "high_five") { $0.highFive() },
        .init(id: "thank_you") { $0.thankYou() },
        .init(id: "you_got_this") { $0.youGotThis() },
        // Expanded Express pack (30 effects).
        .init(id: "birthday_cake") { $0.birthdayCake() },
        .init(id: "sky_lanterns") { $0.skyLanterns() },
        .init(id: "red_envelopes") { $0.redEnvelopes() },
        .init(id: "disco_ball") { $0.discoBall() },
        .init(id: "flying_kisses") { $0.flyingKisses() },
        .init(id: "love_letter") { $0.loveLetter() },
        .init(id: "ring_sparkle") { $0.ringSparkle() },
        .init(id: "ghost_boo") { $0.ghostBoo() },
        .init(id: "popcorn_pop") { $0.popcornPop() },
        .init(id: "make_it_rain") { $0.makeItRain() },
        .init(id: "silly_honk") { $0.sillyHonk() },
        .init(id: "freeze") { $0.freeze() },
        .init(id: "wind_gust") { $0.windGust() },
        .init(id: "rainbow") { $0.rainbow() },
        .init(id: "cozy_steam") { $0.cozySteam() },
        .init(id: "sleepy_zzz") { $0.sleepyZzz() },
        .init(id: "steam_puff") { $0.steamPuff() },
        .init(id: "ocean_wave") { $0.oceanWave() },
        .init(id: "dandelion_wishes") { $0.dandelionWishes() },
        .init(id: "lucky_clovers") { $0.luckyClovers() },
        .init(id: "spooky_bats") { $0.spookyBats() },
        .init(id: "holiday_lights") { $0.holidayLights() },
        .init(id: "crystal_aura") { $0.crystalAura() },
        .init(id: "magic_wand") { $0.magicWand() },
        .init(id: "ufo_beam") { $0.ufoBeam() },
        .init(id: "comet") { $0.comet() },
        .init(id: "standing_ovation") { $0.standingOvation() },
        .init(id: "flower_bouquet") { $0.flowerBouquet() },
        .init(id: "get_well_soon") { $0.getWellSoon() },
        .init(id: "graduation_caps") { $0.graduationCaps() },
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })

    /// The IDs the engine can play, in registry order.
    public static var ids: [String] { definitions.map(\.id) }

    public static func contains(_ id: String) -> Bool { byID[id] != nil }

    static func definition(_ id: String) -> EffectDefinition? { byID[id] }
}
