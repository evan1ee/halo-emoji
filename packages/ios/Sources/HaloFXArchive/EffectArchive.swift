import Foundation
import HaloFXCore
import HaloFXLibrary

/// The archive (ADR-0026, ADR-0027): every effect that left the release catalogue, kept so that apps can still play old
/// messages and so the archived designs stay available as evidence. No playback or compatibility guarantee: an archived
/// effect may change or be removed in any release. Not part of the `HaloFX` product; add `HaloFXArchive` to use it.
///
/// - 128 hand-written choreographies (`Library/`, `EffectStage` extensions), in their registry order.
/// - The archived recipes (`Resources/ArchivedRecipes.json`).
package enum EffectArchive {
    package static let handwritten: [EffectDefinition] = [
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
        // Express effects.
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
        .recipe("mind_blown", from: EffectRecipeBook.book),  // ADR-0027: redefined by the v1.0 catalogue; its release recipe, in its original slot.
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
        // Expanded Express pack 2 (28 effects).
        .init(id: "cheers") { $0.cheers() },
        .init(id: "pinata") { $0.pinata() },
        .init(id: "diwali_lamps") { $0.diwaliLamps() },
        .init(id: "full_moon") { $0.fullMoon() },
        .init(id: "cupid_arrow") { $0.cupidArrow() },
        .init(id: "blush") { $0.blush() },
        .init(id: "red_thread") { $0.redThread() },
        .init(id: "slow_dance") { $0.slowDance() },
        .init(id: "mic_drop") { $0.micDrop() },
        .init(id: "chefs_kiss") { $0.chefsKiss() },
        .init(id: "ninja_vanish") { $0.ninjaVanish() },
        .init(id: "red_alert") { $0.redAlert() },
        .init(id: "music_vibe") { $0.musicVibe() },
        .init(id: "zen_lotus") { $0.zenLotus() },
        .init(id: "recharge") { $0.recharge() },
        .init(id: "sunset_glow") { $0.sunsetGlow() },
        .init(id: "jellyfish") { $0.jellyfish() },
        .init(id: "tropical_bloom") { $0.tropicalBloom() },
        .init(id: "spring_sprout") { $0.springSprout() },
        .init(id: "volcano") { $0.volcano() },
        .init(id: "portal") { $0.portal() },
        .init(id: "phoenix") { $0.phoenix() },
        .init(id: "time_warp") { $0.timeWarp() },
        .init(id: "glitch_rain") { $0.glitchRain() },
        .init(id: "fist_bump") { $0.fistBump() },
        .recipe("rocket_launch", from: EffectRecipeBook.book),  // ADR-0027, as above.
        .init(id: "warm_bowl") { $0.warmBowl() },
        .init(id: "gold_star") { $0.goldStar() },
        // Expanded Express pack 3 (28 effects).
        .init(id: "wedding_bells") { $0.weddingBells() },
        .init(id: "ribbon_cut") { $0.ribbonCut() },
        .init(id: "pizza_party") { $0.pizzaParty() },
        .init(id: "crown_royalty") { $0.crownRoyalty() },
        .init(id: "love_lock") { $0.loveLock() },
        .init(id: "cuddle_bear") { $0.cuddleBear() },
        .init(id: "starry_kiss") { $0.starryKiss() },
        .init(id: "forever_infinity") { $0.foreverInfinity() },
        .init(id: "drumroll") { $0.drumroll() },
        .init(id: "level_up") { $0.levelUp() },
        .init(id: "facepalm") { $0.facepalm() },
        .init(id: "duck_parade") { $0.duckParade() },
        .init(id: "brain_freeze") { $0.brainFreeze() },
        .init(id: "spotlight") { $0.spotlight() },
        .init(id: "bubble_tea") { $0.bubbleTea() },
        .init(id: "campfire") { $0.campfire() },
        .init(id: "solar_eclipse") { $0.solarEclipse() },
        .init(id: "sakura_night") { $0.sakuraNight() },
        .init(id: "coral_reef") { $0.coralReef() },
        .init(id: "alpine_gust") { $0.alpineGust() },
        .init(id: "dragon_flight") { $0.dragonFlight() },
        .init(id: "prism_beam") { $0.prismBeam() },
        .init(id: "spellbook") { $0.spellbook() },
        .init(id: "black_hole") { $0.blackHole() },
        .init(id: "shield_up") { $0.shieldUp() },
        .init(id: "housewarming") { $0.housewarming() },
        .init(id: "first_place") { $0.firstPlace() },
        .init(id: "new_journey") { $0.newJourney() },
        // iOS-first expansion, Wave A (9 effects; after the original 119, which the similarity census relies on).
        .init(id: "blow_candles") { $0.blowCandles() },
        .init(id: "baby_arrival") { $0.babyArrival() },
        .init(id: "paper_cranes") { $0.paperCranes() },
        .init(id: "sun_after_rain") { $0.sunAfterRain() },
        .init(id: "morning_fog") { $0.morningFog() },
        .init(id: "genie_lamp") { $0.genieLamp() },
        .init(id: "lighthouse") { $0.lighthouse() },
        .init(id: "umbrella") { $0.umbrella() },
        .init(id: "puzzle_piece") { $0.puzzlePiece() },
    ]

    /// The archived recipes.
    package static let recipes = RecipeBook(resource: "ArchivedRecipes", in: .module)

    /// The archived effects' variation families (D6), frozen as the id-based guess left them. Not listed: `standard`.
    package static let families = EffectVariationProfile.Family.table([
        .fire: [
            "blow_candles", "campfire", "dragon_flight", "fire_and_smoke", "firecrackers", "fired_up", "fireflies",
            "fireworks", "phoenix", "volcano"
        ],
        .smoke: [
            "cozy_steam", "genie_lamp", "morning_fog", "ninja_vanish", "steam_puff"
        ],
        .cosmic: [
            "aurora", "black_hole", "comet", "full_moon", "gold_star", "moon_phases", "planet_rings", "portal",
            "solar_eclipse", "star_shower", "ufo_beam"
        ],
        .weather: [
            "autumn_leaves", "brain_freeze", "bubble_tea", "glitch_rain", "golden_rain", "lightning", "make_it_rain",
            "ocean_wave", "rain", "rainy_window", "sakura_night", "snow", "stormy", "sun_after_rain", "thunderstorm",
            "wind_gust"
        ],
        .celebration: [
            "balloons", "birthday_cake", "celebration", "champagne", "disco_ball", "pizza_party", "victory"
        ],
        .symbolic: [
            "chefs_kiss", "flying_kisses", "heart", "heart_rain", "heartbeat", "hug", "jar_of_hearts",
            "love_bubbles", "love_letter", "love_lock", "love_potion", "love_song", "lovebirds", "lucky_clovers",
            "rainbow", "ring_sparkle", "rose_petals", "spring_sprout", "starry_kiss"
        ],
    ])

    /// Every recipe id, release and archived, in the order of the single recipe file before the split.
    package static let registryOrder: [String] = {
        struct Order: Decodable { let registryOrder: [String] }
        guard let data = recipes.data else { return [] }
        return (try? JSONDecoder().decode(Order.self, from: data).registryOrder) ?? []
    }()
}

extension EffectArchive {
    /// Every shipped recipe file's bytes: release, then archived.
    package static var recipeFiles: [Data] { [EffectRecipeBook.data, recipes.data].compactMap { $0 } }
    /// Every shipped recipe that plays, release then archived.
    package static var allRecipes: [EffectRecipe] { EffectRecipeBook.recipes + recipes.recipes }
}

extension EffectDefinition {
    /// A slot played from `book`'s recipe of the same id; a recipe with problems plays nothing.
    package static func recipe(_ id: String, from book: RecipeBook) -> EffectDefinition {
        let recipe = book.recipe(id)
        return EffectDefinition(id: id, recipe: recipe) { stage in
            if let recipe { stage.perform(recipe) }
        }
    }
}

extension EffectLibrary {
    /// Every effect, release and archived, in the registry order before the R1 split (hand-written, then recipes), which
    /// the similarity census and the golden plans use. Release effects play identically here and in `.standard`.
    public static let complete: EffectLibrary = {
        let byID = Dictionary(uniqueKeysWithValues: (EffectRecipeBook.recipes + EffectArchive.recipes.recipes).map { ($0.id, $0) })
        let recipes = EffectArchive.registryOrder.compactMap { byID[$0] }.map { EffectDefinition.recipe($0, as: $0.id) }
        return EffectLibrary(definitions: (EffectArchive.handwritten + recipes).map { $0.family(from: EffectArchive.families) })
    }()

    /// What a Halo Emoji app plays messages from: the Halo Emoji v1.0 catalogue in Schema 5 (`haloEmoji`), then every
    /// other effect any Halo version has sent (`complete` minus those ids), so an old message still plays as it was sent.
    public static let haloEmojiWithArchive: EffectLibrary = {
        let current = EffectLibrary.haloEmoji
        return EffectLibrary(definitions: current.definitions + complete.definitions.filter { !current.contains($0.id) })
    }()

    /// The archived effects only.
    public static let archive: EffectLibrary = {
        let release = Set(EffectLibrary.standard.ids)
        return EffectLibrary(definitions: complete.definitions.filter { !release.contains($0.id) })
    }()
}
