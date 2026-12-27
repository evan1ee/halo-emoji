import Foundation
import HaloFXCore
import HaloFXLibrary
import HaloFXRuntime
import Observation
import SwiftUI

/// A recipe as data: the JSON bytes of a schema 5 recipe. It is never trusted because of where it came from: every use
/// validates it on this device (AGENTS.md rule 5).
public struct HaloFXRecipe: Sendable, Equatable {
    public let data: Data
    public init(data: Data) { self.data = data }
    public init(json: String) { self.data = Data(json.utf8) }
}

/// What to preview: a preset or registered id, or an inline recipe.
public enum RecipeSource: Sendable, Equatable {
    case id(String)
    case recipe(HaloFXRecipe)
}

/// Why a recipe cannot be registered or played: every problem found, and the fallback the recipe declares, if any.
public struct RecipeProblems: Error, Sendable, Equatable, CustomStringConvertible {
    public let problems: [String]
    public let fallback: String?
    public var description: String { problems.joined(separator: "; ") }
}

/// The result of `HaloFXEngine.validate`: whether this device would play the recipe, and if not why.
public struct ValidationReport: Sendable, Equatable {
    /// The recipe's id, when it could be read far enough to have one.
    public let id: String?
    public let problems: [String]
    /// `requires.fallback`: what plays instead when the recipe cannot.
    public let fallback: String?
    public var isPlayable: Bool { problems.isEmpty }
}

public struct PlayOptions: Sendable, Equatable {
    /// nil: drawn from the system generator and recorded in the handle, so the show can be replayed exactly.
    public var seed: UInt64?
    /// The variation version (`HaloEmojiMessageEffect.variation`); nil plays this runtime's newest.
    public var variation: Int?
    public var intensity: EffectIntensity
    /// At most `EffectTextFormation` characters (200); forms the text from the effect's elements.
    public var message: String?
    /// The reader's settings: sound, haptics, volume, visual level. Passed in, never persisted.
    public var preferences: EffectSensoryPreferences
    /// Let gestures reach recipes that declare interactions; otherwise touches pass through.
    public var interactive: Bool

    public init(seed: UInt64? = nil, variation: Int? = nil, intensity: EffectIntensity = .normal, message: String? = nil,
                preferences: EffectSensoryPreferences = .init(), interactive: Bool = false) {
        self.seed = seed
        self.variation = variation
        self.intensity = intensity
        self.message = message
        self.preferences = preferences
        self.interactive = interactive
    }
}

/// A preview never makes a sound or a buzz, whatever the reader's settings (Studio, pickers).
public struct PreviewOptions: Sendable, Equatable {
    public var seed: UInt64?
    public var intensity: EffectIntensity
    public var message: String?
    /// Plays again, with the same seed, each time the show ends, until stopped.
    public var loops: Bool
    /// The reader's visual level and Reduce Motion still apply; sound and haptics are forced off.
    public var visual: EffectSensoryPreferences.VisualLevel

    public init(seed: UInt64? = nil, intensity: EffectIntensity = .normal, message: String? = nil, loops: Bool = false,
                visual: EffectSensoryPreferences.VisualLevel = .full) {
        self.seed = seed
        self.intensity = intensity
        self.message = message
        self.loops = loops
        self.visual = visual
    }
}

/// One play: its seed and where it is. Thread-safe; `finished()` can be awaited from anywhere.
public final class EffectHandle: Sendable, Identifiable, CustomStringConvertible {
    public enum Phase: Sendable, Equatable {
        /// On the surface, before its show has started drawing.
        case preparing
        case playing
        case finished
        case cancelled
        /// Nothing played: the recipe was invalid or unplayable here and declared no playable fallback.
        case refused(String)

        public var isOver: Bool {
            switch self {
            case .preparing, .playing: false
            case .finished, .cancelled, .refused: true
            }
        }
    }

    public let id = UUID()
    public let seed: UInt64
    /// The effect that plays: the requested one, or the fallback that replaced it (see `fellBack`).
    public let effect: String
    /// Why the requested recipe did not play, when its declared fallback played instead.
    public let fellBack: RecipeProblems?
    private let state: Locked<(phase: Phase, waiters: [CheckedContinuation<Void, Never>])>

    init(seed: UInt64, effect: String, phase: Phase, fellBack: RecipeProblems? = nil) {
        self.seed = seed
        self.effect = effect
        self.fellBack = fellBack
        self.state = Locked((phase, []))
    }

    public var phase: Phase { state.withLock { $0.phase } }

    public var description: String { "EffectHandle(\(effect), seed \(seed), \(phase))" }

    /// Returns once the play is over: finished, cancelled or refused.
    public func finished() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { value -> Bool in
                if value.phase.isOver { return true }
                value.waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    /// Moves to `next` unless the play is already over (a finish after a stop stays cancelled).
    func advance(to next: Phase) {
        let waiters = state.withLock { value -> [CheckedContinuation<Void, Never>] in
            guard !value.phase.isOver else { return [] }
            value.phase = next
            guard next.isOver else { return [] }
            defer { value.waiters = [] }
            return value.waiters
        }
        for waiter in waiters { waiter.resume() }
    }
}

/// Where an engine draws: put a `HaloFXSurfaceView(surface)` over the content (full-screen, a card, a preview) and pass the
/// surface to `play`. Plays stack in start order and leave when they end.
@MainActor
@Observable
public final class HaloFXSurface {
    struct Play: Identifiable {
        let handle: EffectHandle
        let variation: Int
        let intensity: EffectIntensity
        let message: String?
        let preferences: EffectSensoryPreferences
        let interactive: Bool
        let loops: Bool
        let library: EffectLibrary
        let configuration: HaloFXConfiguration
        let governor: HaloFXQualityGovernor
        /// Bumped on each loop so the player restarts.
        var round = 0
        var id: UUID { handle.id }
    }

    private(set) var plays: [Play] = []

    public init() {}

    /// The handles playing here, oldest first.
    public var handles: [EffectHandle] { plays.map(\.handle) }

    func add(_ play: Play) { plays.append(play) }

    func ended(_ handle: EffectHandle) {
        guard let index = plays.firstIndex(where: { $0.handle === handle }) else { return }
        if plays[index].loops, !handle.phase.isOver {
            plays[index].round += 1
            return
        }
        plays.remove(at: index)
        handle.advance(to: .finished)
    }

    func remove(_ handle: EffectHandle) {
        plays.removeAll { $0.handle === handle }
        handle.advance(to: .cancelled)
    }

    func removeAll() {
        let all = plays
        plays = []
        for play in all { play.handle.advance(to: .cancelled) }
    }
}

/// Draws a surface's plays. Never hit-testable unless a play is interactive and its recipe declares interactions.
public struct HaloFXSurfaceView: View {
    private let surface: HaloFXSurface

    public init(_ surface: HaloFXSurface) { self.surface = surface }

    public var body: some View {
        ZStack {
            ForEach(surface.plays) { play in
                EffectPlayer(effect: play.handle.effect, seed: play.handle.seed, variation: play.variation,
                             intensity: play.intensity, message: play.message,
                             preferences: play.preferences, interactive: play.interactive, library: play.library,
                             configuration: play.configuration, governor: play.governor) {
                    surface.ended(play.handle)
                }
                .id("\(play.id)-\(play.round)")
                .onAppear { play.handle.advance(to: .playing) }
            }
        }
    }
}

/// The public engine ([IOS_INTEGRATION](docs/integration/IOS_INTEGRATION.md)). An instance, not global state (D2): an app
/// usually keeps one. The app owns when an effect plays; the engine owns how.
@MainActor
public final class HaloFXEngine {
    public let configuration: HaloFXConfiguration
    /// The presets plus every recipe registered on this engine.
    public private(set) var library: EffectLibrary
    /// This engine's quality governor (ADR-0020); its state spans every show the engine plays.
    public let governor: HaloFXQualityGovernor
    /// Optional attribution and blocklist verification policy (ADR-0022, ADR-0023, ADR-0024).
    public let integrity: HaloFXIntegrityPolicy?

    /// `library` is what `play(_:)` looks ids up in: the release presets unless the app passes its own.
    public init(
        configuration: HaloFXConfiguration = .default,
        library: EffectLibrary = .standard,
        integrity: HaloFXIntegrityPolicy? = nil
    ) {
        self.configuration = configuration
        self.library = library
        self.integrity = integrity
        governor = HaloFXQualityGovernor(highFrameRate: configuration.highFrameRate)
    }

    /// A new Halo Emoji send of `effect`: a fresh seed from the system generator and this runtime's variation version. Put
    /// `content` in the message's `express.effect` and play the message with `play(_:in:)`, on this device and every other.
    public static func newSend(_ effect: String, intensity: EffectIntensity = .normal, text: String? = nil) -> HaloEmojiMessageEffect {
        var generator = SystemRandomNumberGenerator()
        return .send(effect, intensity: intensity, text: text, using: &generator)
    }

    /// Plays a message's effect: its own seed, variation version, intensity and text, so every device and every replay
    /// shows the same performance (ADR-0031). `options` supplies the rest (the reader's preferences, interactivity).
    @discardableResult
    public func play(_ message: HaloEmojiMessageEffect, options: PlayOptions = .init(), in surface: HaloFXSurface) -> EffectHandle {
        var options = options
        options.seed = message.seed.value
        options.variation = message.variation
        options.intensity = message.intensity
        options.message = message.text
        return play(message.effect, options: options, in: surface)
    }

    /// Plays a preset or registered recipe by id. An unknown id is refused (nothing plays).
    @discardableResult
    public func play(_ id: String, options: PlayOptions = .init(), in surface: HaloFXSurface) -> EffectHandle {
        let seed = options.seed ?? Self.newSeed()
        guard library.contains(id) else {
            return EffectHandle(seed: seed, effect: id, phase: .refused("no effect \(id) in this engine's library"))
        }
        return start(id, seed: seed, library: library, options: options, loops: false, in: surface)
    }

    /// Validates and plays an inline recipe. An invalid or unplayable one plays its `requires.fallback` when this engine
    /// has it (the handle's `fellBack` says why), otherwise nothing (`refused`): never half a recipe.
    @discardableResult
    public func playRecipe(_ recipe: HaloFXRecipe, options: PlayOptions = .init(), in surface: HaloFXSurface) -> EffectHandle {
        let seed = options.seed ?? Self.newSeed()
        switch readable(recipe) {
        case let .success((recipe, library)):
            return start(recipe.id, seed: seed, library: library, options: options, loops: false, in: surface)
        case let .failure(problems):
            return fallback(for: problems, seed: seed, options: options, loops: false, in: surface)
        }
    }

    /// Validates and stores a recipe (schema 5) under `id` (its own when nil) for later `play(_:)`. Throws `RecipeProblems` when the
    /// recipe is invalid, unplayable here, or the id is taken; the library is then unchanged.
    public func register(_ recipe: HaloFXRecipe, as id: String? = nil) throws(RecipeProblems) {
        switch EffectRecipeReader.readAny(recipe.data) {
        case let .success(definition):
            do { try library.register(definition, as: id) } catch { throw RecipeProblems(problems: error.problems, fallback: nil) }
        case let .failure(refusal):
            throw RecipeProblems(problems: refusal.problems, fallback: refusal.fallback)
        }
    }

    /// Plays without sound or haptics, optionally looping, for the Studio and pickers. An inline recipe that cannot play
    /// shows its fallback, like `playRecipe`.
    @discardableResult
    public func preview(_ source: RecipeSource, options: PreviewOptions = .init(), in surface: HaloFXSurface) -> EffectHandle {
        let seed = options.seed ?? Self.newSeed()
        let play = PlayOptions(seed: seed, intensity: options.intensity, message: options.message,
                               preferences: EffectSensoryPreferences(sound: false, haptics: false, visual: options.visual))
        switch source {
        case let .id(id):
            guard library.contains(id) else {
                return EffectHandle(seed: seed, effect: id, phase: .refused("no effect \(id) in this engine's library"))
            }
            return start(id, seed: seed, library: library, options: play, loops: options.loops, in: surface)
        case let .recipe(recipe):
            switch readable(recipe) {
            case let .success((recipe, library)):
                return start(recipe.id, seed: seed, library: library, options: play, loops: options.loops, in: surface)
            case let .failure(problems):
                return fallback(for: problems, seed: seed, options: play, loops: options.loops, in: surface)
            }
        }
    }

    /// Stops one play, or every play this engine started on any surface when `handle` is nil.
    public func stop(_ handle: EffectHandle? = nil) {
        if let handle {
            for surface in surfaces.allObjects { surface.remove(handle) }
            handle.advance(to: .cancelled)
        } else {
            for surface in surfaces.allObjects { surface.removeAll() }
        }
    }

    /// Validates without playing: size, JSON, version (schema 5 only), structure, requirements and semantics, on
    /// this device.
    public func validate(_ data: Data) -> ValidationReport {
        let id = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["id"] as? String
        switch EffectRecipeReader.readAny(data) {
        case .success: return ValidationReport(id: id, problems: [], fallback: nil)
        case let .failure(refusal): return ValidationReport(id: id, problems: refusal.problems, fallback: refusal.fallback)
        }
    }

    /// Synchronous validation combined with attribution and blocklist checks against explicit snapshots.
    public func validate(
        _ data: Data,
        directory: [String: RecipeAttribution.CreatorKeyRecord],
        blocklist: RecipeBlocklist? = nil,
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) -> (validation: ValidationReport, verification: RecipeImportVerification?) {
        let report = validate(data)
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (report, nil)
        }
        let verification = try? HaloFXAttribution.verifyImport(
            recipeJSON: json,
            directory: directory,
            blocklist: blocklist,
            signedAt: signedAt,
            ancestorSignedAt: ancestorSignedAt
        )
        return (report, verification)
    }

    /// Verifies content hash, Ed25519 manifest attribution, and blocklist status using this engine's `integrity` policy.
    public func verifyIntegrity(
        _ data: Data,
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) async throws -> RecipeImportVerification {
        guard let recipeJSON = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw HaloFXAttribution.VerificationError.invalidJSONObject
        }
        let keys = await integrity?.directory?.keyDirectory() ?? [:]
        let activeBlocklist = await integrity?.blocklist?.current()
        return try HaloFXAttribution.verifyImport(
            recipeJSON: recipeJSON,
            directory: keys,
            blocklist: activeBlocklist,
            signedAt: signedAt,
            ancestorSignedAt: ancestorSignedAt
        )
    }

    /// Verifies attribution and blocklist before registering an inline recipe.
    /// Blocked or invalidly signed recipes are always refused without mutating the library.
    public func registerVerified(
        _ recipe: HaloFXRecipe,
        as id: String? = nil,
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) async throws(RecipeProblems) -> RecipeImportVerification {
        let verification: RecipeImportVerification
        do {
            verification = try await verifyIntegrity(recipe.data, signedAt: signedAt, ancestorSignedAt: ancestorSignedAt)
        } catch {
            throw RecipeProblems(problems: ["invalid recipe JSON for integrity verification"], fallback: nil)
        }
        if let reason = integrityRefusalReason(verification) {
            throw RecipeProblems(problems: [reason], fallback: nil)
        }
        try register(recipe, as: id)
        return verification
    }

    /// Verifies attribution and blocklist before playing an inline recipe.
    /// Blocked or invalidly signed recipes are refused immediately and NEVER play a fallback.
    @discardableResult
    public func playVerifiedRecipe(
        _ recipe: HaloFXRecipe,
        options: PlayOptions = .init(),
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:],
        in surface: HaloFXSurface
    ) async -> (handle: EffectHandle, verification: RecipeImportVerification?) {
        let seed = options.seed ?? Self.newSeed()
        guard integrity != nil else {
            return (playRecipe(recipe, options: options, in: surface), nil)
        }
        let verification: RecipeImportVerification
        do {
            verification = try await verifyIntegrity(recipe.data, signedAt: signedAt, ancestorSignedAt: ancestorSignedAt)
        } catch {
            return (EffectHandle(seed: seed, effect: "", phase: .refused("invalid recipe JSON for integrity verification")), nil)
        }
        if let reason = integrityRefusalReason(verification) {
            return (EffectHandle(seed: seed, effect: "", phase: .refused(reason)), verification)
        }
        return (playRecipe(recipe, options: options, in: surface), verification)
    }

    private func integrityRefusalReason(_ verification: RecipeImportVerification) -> String? {
        if let blocked = verification.blockedBy {
            return "blocked by Trust & Safety blocklist (\(blocked.scope.rawValue): \(blocked.reason))"
        }
        if !verification.attribution.ok {
            let reason = verification.attribution.top.reason ?? "invalid signature"
            return "attribution verification failed (\(reason))"
        }
        if integrity?.requireVerifiedSignature == true, verification.attribution.top.status != .verified {
            return "verified creator signature required (status: \(verification.attribution.top.status.rawValue))"
        }
        return nil
    }

    // MARK: Internals

    private let surfaces = NSHashTable<HaloFXSurface>.weakObjects()

    private static func newSeed() -> UInt64 {
        var generator = SystemRandomNumberGenerator()
        return EffectSeed.fresh(using: &generator).value
    }

    /// The recipe read and validated, and a library it plays from: this engine's, plus the recipe when it is not already
    /// there under its id (an inline recipe never replaces a registered one).
    private func readable(_ recipe: HaloFXRecipe) -> Result<(EffectDefinition, EffectLibrary), RecipeProblems> {
        switch EffectRecipeReader.readAny(recipe.data) {
        case let .failure(refusal):
            return .failure(RecipeProblems(problems: refusal.problems, fallback: refusal.fallback))
        case let .success(definition):
            var playing = EffectLibrary(definitions: [])
            do { try playing.register(definition) } catch {
                return .failure(RecipeProblems(problems: error.problems, fallback: nil))
            }
            // The fallback travels with it, for a device below the recipe's `quality.minimumTier`.
            if let fallback = definition.fallback.flatMap(library.definition), !playing.contains(fallback.id) { try? playing.register(fallback) }
            return .success((definition, playing))
        }
    }

    private func fallback(for problems: RecipeProblems, seed: UInt64, options: PlayOptions, loops: Bool,
                          in surface: HaloFXSurface) -> EffectHandle {
        guard let fallback = problems.fallback, library.contains(fallback) else {
            return EffectHandle(seed: seed, effect: problems.fallback ?? "", phase: .refused(problems.description))
        }
        return start(fallback, seed: seed, library: library, options: options, loops: loops, in: surface, fellBack: problems)
    }

    private func start(_ id: String, seed: UInt64, library: EffectLibrary, options: PlayOptions, loops: Bool,
                       in surface: HaloFXSurface, fellBack: RecipeProblems? = nil) -> EffectHandle {
        let handle = EffectHandle(seed: seed, effect: id, phase: .preparing, fellBack: fellBack)
        surfaces.add(surface)
        surface.add(.init(handle: handle, variation: options.variation ?? HaloEmojiMessageEffect.currentVariation,
                          intensity: options.intensity, message: options.message,
                          preferences: options.preferences, interactive: options.interactive, loops: loops,
                          library: library, configuration: configuration, governor: governor))
        return handle
    }
}

/// A value behind a lock (`Mutex` needs iOS 18 at runtime; this is the portable equivalent).
final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()
    init(_ value: Value) { self.value = value }
    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}
