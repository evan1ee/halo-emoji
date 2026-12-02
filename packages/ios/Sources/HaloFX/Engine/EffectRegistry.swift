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
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })

    /// The IDs the engine can play, in registry order.
    public static var ids: [String] { definitions.map(\.id) }

    public static func contains(_ id: String) -> Bool { byID[id] != nil }

    static func definition(_ id: String) -> EffectDefinition? { byID[id] }
}
