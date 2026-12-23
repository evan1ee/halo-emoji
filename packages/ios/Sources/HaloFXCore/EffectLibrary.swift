#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// The effects one engine instance can play, by id: presets (hand-written choreographies and shipped recipes) plus recipes
/// registered at run time. A value, not a global (D2): an app keeps one, a test builds its own, and registering in one never
/// changes another. Registry order is play order for tools and tests; it never affects a show.
public struct EffectLibrary: Sendable {
    /// Why a recipe was refused: the problems `EffectRecipe.problems` found, or an id that would replace another effect.
    public struct RegistrationError: Error, Sendable, Equatable, CustomStringConvertible {
        public let id: String
        public let problems: [String]
        public var description: String { "recipe \(id): \(problems.joined(separator: "; "))" }
    }

    /// One effect, read the first time it is asked for and kept. Shared by every copy of a library, so it is read once.
    ///
    /// `@unchecked Sendable` justification: `read` is the only mutable state, and only `definition` touches it, under `lock`
    /// (WebAssembly has one thread and no lock).
    private final class Entry: @unchecked Sendable {
        let id: String
        private let load: @Sendable () -> EffectDefinition?
        /// Nil until read; then what reading gave, nil included, so a refused recipe is not read again.
        private var read: EffectDefinition??
        #if !os(WASI)
        private let lock = NSLock()
        #endif

        init(_ definition: EffectDefinition) {
            id = definition.id
            load = { definition }
            read = .some(definition)
        }

        init(id: String, load: @escaping @Sendable () -> EffectDefinition?) {
            self.id = id
            self.load = load
        }

        var definition: EffectDefinition? {
            #if !os(WASI)
            lock.lock()
            defer { lock.unlock() }
            #endif
            if let read { return read }
            let loaded = load()
            read = .some(loaded)
            return loaded
        }
    }

    private var entries: [Entry] = []
    private var index: [String: Int] = [:]

    /// `definitions` in registry order; a later definition with an id already present is ignored, as in the registry.
    package init(definitions: [EffectDefinition]) {
        for definition in definitions where index[definition.id] == nil { add(Entry(definition)) }
    }

    /// `ids` in registry order, each read by `load` when first asked for, not before: reading validates, which costs
    /// milliseconds per recipe. An id whose recipe is refused, or names another id, is listed but plays nothing.
    package init(ids: [String], load: @escaping @Sendable (String) -> EffectDefinition?) {
        for id in ids where index[id] == nil {
            add(Entry(id: id) { load(id).flatMap { $0.id == id ? $0 : nil } })
        }
    }

    private mutating func add(_ entry: Entry) {
        index[entry.id] = entries.count
        entries.append(entry)
    }

    /// A library with nothing in it (test recipe books compose their own scripts).
    public static let empty = EffectLibrary(definitions: [])

    /// The ids this library can play, in registry order.
    public var ids: [String] { entries.map(\.id) }

    public func contains(_ id: String) -> Bool { index[id] != nil }

    package func definition(_ id: String) -> EffectDefinition? { index[id].flatMap { entries[$0].definition } }

    /// What plays for `id` at `tier`: the effect itself, its fallback when it needs a higher tier (`quality.minimumTier`), or
    /// nil when this library has nothing that may play.
    package func playable(_ id: String, at tier: EffectTier) -> EffectDefinition? {
        guard let wanted = definition(id) else { return nil }
        if tier >= wanted.minimumTier ?? .mobile { return wanted }
        guard let fallback = wanted.fallback.flatMap(definition), tier >= fallback.minimumTier ?? .mobile else { return nil }
        return fallback
    }

    /// The recipe behind `id`, when that effect plays a recipe.
    package func recipe(_ id: String) -> EffectRecipe? { definition(id)?.recipe }

    /// Adds `recipe` under `id` (its own id when nil). A recipe is checked here whatever its origin (AGENTS.md §5): one with
    /// problems, or one whose id is already taken, is refused and nothing changes — never half a recipe (§4).
    package mutating func register(_ recipe: EffectRecipe, as id: String? = nil) throws(RegistrationError) {
        let id = id ?? recipe.id
        var problems = recipe.problems
        if contains(id) { problems.append("id \(id) is already in this library") }
        guard problems.isEmpty else { throw RegistrationError(id: id, problems: problems) }
        add(Entry(.recipe(recipe, as: id)))
    }

    /// Adds a validated `EffectDefinition` (schema 1–5) under `id` (its own id when nil).
    package mutating func register(_ definition: EffectDefinition, as id: String? = nil) throws(RegistrationError) {
        let targetId = id ?? definition.id
        if contains(targetId) { throw RegistrationError(id: targetId, problems: ["id \(targetId) is already in this library"]) }
        let stored = targetId == definition.id ? definition : definition.named(targetId)
        add(Entry(stored))
    }
}
