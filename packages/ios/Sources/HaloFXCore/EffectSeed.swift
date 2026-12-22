#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// One send = one seed = one performance (ADR-0031).
//
// The sender draws a fresh seed once, when the message is created, and puts it in the message's effect data. Every device,
// on every replay, derives the whole show from that seed and the variation version named beside it, so no device ever draws
// its own randomness and no server is involved. This file is the deterministic half: the wire form and the codec. The
// fresh draw takes the caller's generator (`HaloFXEngine.newSend` passes the system's), so the portable core never touches
// entropy.

/// One send's seed. Shows derive from 64 bits; a new send draws 32 (`fresh`): the width every Halo client's
/// `express.effect` decoder accepts (iOS `EffectModule.Root.seed: UInt32`, Web `0 … 0xFFFFFFFF`), and a JSON number every
/// parser holds exactly.
public struct EffectSeed: Sendable, Hashable, Codable, CustomStringConvertible {
    public let value: UInt64

    public init(_ value: UInt64) { self.value = value }

    public var description: String { String(value) }

    /// The largest seed on the wire: Halo's `express.effect` v1 `seed` is a 32-bit unsigned JSON number, and every Halo
    /// client treats anything else as no seed.
    public static let maximumWire: UInt64 = 0xFFFF_FFFF

    /// A fresh seed for a new send: 32 bits from `generator` (the system generator in the app; a fixed one in tests).
    public static func fresh(using generator: inout some RandomNumberGenerator) -> EffectSeed {
        EffectSeed(generator.next() >> 32)
    }

    /// The seed of a message whose effect data carries none (roots from before seeds, or an unreadable one): FNV-1a 64 of
    /// its Matrix event id, exactly Halo's `EffectModule.seed(of:eventID:)` and Web `fnv1a64`. Every device sees the same
    /// event id, so the show still matches everywhere without any server help.
    public static func derived(fromEventID eventID: String) -> EffectSeed {
        EffectSeed(eventID.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 })
    }

    /// A seed from a decoded JSON value: an integral number from 0 to 2^32 − 1, as every Halo client reads it. Anything
    /// else is nil, and the event id supplies the seed.
    package static func read(_ value: Any?) -> EffectSeed? {
        guard let number = jsonNumber(value), number >= 0, number <= Double(maximumWire),
              number.rounded(.towardZero) == number else { return nil }
        return EffectSeed(UInt64(number))
    }

    public init(from decoder: any Decoder) throws {
        value = try decoder.singleValueContainer().decode(UInt64.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// A JSON number as a Double; nil for anything else, booleans included. `JSONSerialization` gives `NSNumber`s, booleans
/// as type `c` (on Apple platforms and Linux alike); content built in code holds Swift numbers, which on Linux don't cast to
/// `NSNumber`, so those are read directly.
private func jsonNumber(_ value: Any?) -> Double? {
    switch value {
    #if !os(WASI)
    case let number as NSNumber: String(cString: number.objCType) == "c" ? nil : number.doubleValue
    #endif
    case let v as Int: Double(v)
    case let v as UInt32: Double(v)
    case let v as UInt64: Double(v)
    case let v as Double: v
    default: nil
    }
}

/// A Halo Emoji message's effect data: the `data` of Halo's `express.effect` envelope (version 1), which the Halo app puts
/// in the Matrix event (ADR-0013, ADR-0031). This is the part every client must read the same way to play the same show.
///
/// Wire form (keys beyond these, such as ADR-0013's `recipe`, belong to the app and are left as they are by `write(into:)`):
///
///     { "effect": "heart_explosion", "seed": 2718281828, "variation": 2, "intensity": 3, "text": "…" }
///
/// `seed`: the send's seed (absent in roots from before seeds: the event id supplies it). `variation`: the variation
/// derivation the sender built with (absent: 1, every message from before it). `intensity`: 1 subtle, 2 normal (left
/// out), 3 epic.
public struct HaloEmojiMessageEffect: Sendable, Equatable {
    /// The variation version a new send names: this runtime's newest.
    public static let currentVariation = EffectVariation.currentVersion

    /// The effect's id (with a custom recipe, the id it plays as).
    public var effect: String
    public var seed: EffectSeed
    /// The variation derivation the show is built with. A message replays with exactly this version, so a later runtime
    /// that adds a version never changes how an old message plays.
    public var variation: Int
    public var intensity: EffectIntensity
    /// The message text the effect forms, if any.
    public var text: String?

    public init(effect: String, seed: EffectSeed, variation: Int = currentVariation, intensity: EffectIntensity = .normal,
                text: String? = nil) {
        self.effect = effect
        self.seed = seed
        self.variation = variation
        self.intensity = intensity
        self.text = text
    }

    /// A new send of `effect`: a fresh seed from `generator`, and this runtime's variation version.
    public static func send(_ effect: String, intensity: EffectIntensity = .normal, text: String? = nil,
                            using generator: inout some RandomNumberGenerator) -> Self {
        Self(effect: effect, seed: .fresh(using: &generator), intensity: intensity, text: text)
    }

    // MARK: Wire

    /// Halo's wire intensity: 1 subtle, 2 normal, 3 epic.
    public static func wireIntensity(_ intensity: EffectIntensity) -> Int {
        switch intensity {
        case .subtle: 1
        case .normal: 2
        case .epic: 3
        }
    }

    /// The intensity of a wire value, clamped to 1…3 like Halo's `EffectIntensity(wire:)`; absent is normal.
    public static func intensity(wire value: Int?) -> EffectIntensity {
        guard let value else { return .normal }
        switch min(max(value, 1), 3) {
        case 1: return .subtle
        case 3: return .epic
        default: return .normal
        }
    }

    /// The effect data as a JSON object.
    public var content: [String: Any] {
        var out: [String: Any] = [:]
        write(into: &out)
        return out
    }

    /// Writes the effect data into `content`, leaving every other key as it is. A seed beyond 32 bits can't be read by
    /// existing Halo clients, so only its low 32 bits would mean anything: build messages with `send` or a 32-bit seed.
    public func write(into content: inout [String: Any]) {
        precondition(seed.value <= EffectSeed.maximumWire, "express.effect seeds are 32-bit")
        content["effect"] = effect
        content["seed"] = seed.value
        content["variation"] = variation
        if intensity == .normal { content.removeValue(forKey: "intensity") } else { content["intensity"] = Self.wireIntensity(intensity) }
        if let text { content["text"] = text } else { content.removeValue(forKey: "text") }
    }

    /// Canonical JSON (sorted keys): the bytes of `content`.
    public func jsonData() -> Data {
        (try? JSONSerialization.data(withJSONObject: content, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }

    /// Reads effect data. `eventID` (the Matrix event id) supplies the seed when the data carries none or an unreadable one,
    /// so every device still agrees. Nil without an effect id, or without either a seed or an event id.
    public init?(content: [String: Any], eventID: String? = nil) {
        guard let effect = content["effect"] as? String, !effect.isEmpty else { return nil }
        guard let seed = EffectSeed.read(content["seed"]) ?? eventID.map(EffectSeed.derived(fromEventID:)) else { return nil }
        self.effect = effect
        self.seed = seed
        // No `variation`: the message predates version 2, so it plays as it always did.
        if let number = jsonNumber(content["variation"]), number.rounded(.towardZero) == number, number >= 1, number <= 1_000_000 {
            variation = Int(number)
        } else {
            variation = 1
        }
        let level = jsonNumber(content["intensity"]).flatMap { $0.rounded(.towardZero) == $0 && abs($0) < 1e9 ? Int($0) : nil }
        intensity = Self.intensity(wire: level)
        text = content["text"] as? String
    }

    public init?(json: Data, eventID: String? = nil) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { return nil }
        self.init(content: object, eventID: eventID)
    }
}
