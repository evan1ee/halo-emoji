import Foundation

/// A versioned snapshot of Creator Directory public keys held offline by a client (ADR-0023, ADR-0024).
/// Valid signatures bind a Creator ID to a manifest only; they never prove authorship, originality, or rights.
public struct CreatorDirectorySnapshot: Codable, Sendable, Equatable {
    public var revision: Int
    public var updatedAt: Date
    public var etag: String?
    public var keys: [String: RecipeAttribution.CreatorKeyRecord]

    public init(
        revision: Int,
        updatedAt: Date = Date(),
        etag: String? = nil,
        keys: [String: RecipeAttribution.CreatorKeyRecord] = [:]
    ) {
        self.revision = revision
        self.updatedAt = updatedAt
        self.etag = etag
        self.keys = keys
    }

    public static let empty = CreatorDirectorySnapshot(revision: 0, updatedAt: .distantPast, etag: nil, keys: [:])
}

/// Offline cache for Creator Directory Ed25519 public keys with atomic disk persistence and rollback protection.
public actor CreatorDirectoryCache {
    public enum CacheError: Error, Sendable, Equatable {
        case revisionRollback(current: Int, incoming: Int)
    }

    private let storageURL: URL?
    private var state: CreatorDirectorySnapshot

    public init(storageURL: URL? = nil, initial: CreatorDirectorySnapshot? = nil) {
        self.storageURL = storageURL
        if let initial {
            self.state = initial
        } else if let storageURL, let data = try? Data(contentsOf: storageURL),
                  let decoded = try? Self.makeDecoder().decode(CreatorDirectorySnapshot.self, from: data) {
            self.state = decoded
        } else {
            self.state = .empty
        }
    }

    public func snapshot() -> CreatorDirectorySnapshot { state }

    public func record(for keyId: String) -> RecipeAttribution.CreatorKeyRecord? { state.keys[keyId] }

    public func keyDirectory() -> [String: RecipeAttribution.CreatorKeyRecord] { state.keys }

    public func isStale(maxAge: TimeInterval = 6 * 3600, now: Date = Date()) -> Bool {
        now.timeIntervalSince(state.updatedAt) >= maxAge
    }

    /// Replace the cached snapshot, refusing older revisions unless `allowRollback` is explicitly true.
    public func replace(with snapshot: CreatorDirectorySnapshot, allowRollback: Bool = false) throws {
        if !allowRollback, snapshot.revision < state.revision {
            throw CacheError.revisionRollback(current: state.revision, incoming: snapshot.revision)
        }
        try persist(snapshot)
        state = snapshot
    }

    /// Merge updated or newly registered key records into the cache, enforcing a non-decreasing revision.
    public func merge(
        keys: [String: RecipeAttribution.CreatorKeyRecord],
        revision: Int,
        updatedAt: Date = Date(),
        etag: String? = nil
    ) throws {
        if revision < state.revision {
            throw CacheError.revisionRollback(current: state.revision, incoming: revision)
        }
        var merged = state.keys
        for (keyId, record) in keys { merged[keyId] = record }
        let updated = CreatorDirectorySnapshot(revision: revision, updatedAt: updatedAt, etag: etag ?? state.etag, keys: merged)
        try persist(updated)
        state = updated
    }

    private func persist(_ snapshot: CreatorDirectorySnapshot) throws {
        guard let storageURL else { return }
        let dir = storageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try Self.makeEncoder().encode(snapshot)
        try data.write(to: storageURL, options: .atomic)
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// One prohibited recipe hash published by Halo Trust & Safety (`spec/moderation/blocklist.schema.json`).
public struct RecipeBlocklistEntry: Codable, Sendable, Equatable {
    public enum Scope: String, Codable, Sendable, Equatable {
        case content
        case lineage
    }

    public var hash: String
    public var scope: Scope
    public var reason: String

    public init(hash: String, scope: Scope, reason: String) {
        self.hash = hash
        self.scope = scope
        self.reason = reason
    }
}

/// A signed Trust & Safety blocklist document (`spec/moderation/blocklist.schema.json`).
public struct RecipeBlocklist: Codable, Sendable, Equatable {
    public var format: String
    public var revision: Int
    public var entries: [RecipeBlocklistEntry]
    public var signature: RecipeAttribution.RecipeSignature?

    public init(
        format: String = "halo-fx.blocklist",
        revision: Int,
        entries: [RecipeBlocklistEntry],
        signature: RecipeAttribution.RecipeSignature? = nil
    ) {
        self.format = format
        self.revision = revision
        self.entries = entries
        self.signature = signature
    }

    /// Match a recipe's content hash and lineage hashes against this blocklist, matching `tools/spec-check/src/integrity.mjs`.
    public func match(recipeJSON: [String: Any]) throws -> RecipeBlocklistEntry? {
        let contentHash = try RecipeIntegrity.contentHash(recipeJSON: recipeJSON)
        let meta = recipeJSON["meta"] as? [String: Any]
        var ancestorHashes = Set<String>()
        if let parent = meta?["parentHash"] as? String { ancestorHashes.insert(parent) }
        if let root = meta?["rootHash"] as? String { ancestorHashes.insert(root) }
        if let lineage = meta?["lineage"] as? [[String: Any]] {
            for entry in lineage {
                // An ancestor's own parent and root count too: they may name a recipe the lineage no longer lists.
                for field in ["hash", "parentHash", "rootHash"] {
                    if let hash = entry[field] as? String { ancestorHashes.insert(hash) }
                }
            }
        }
        return entries.first { entry in
            if entry.hash == contentHash { return true }
            return entry.scope == .lineage && ancestorHashes.contains(entry.hash)
        }
    }
}

/// Verifies and persists signed Trust & Safety blocklist updates with strict rollback protection (ADR-0024).
public actor RecipeBlocklistStore {
    public enum StoreError: Error, Sendable, Equatable {
        case invalidJSON
    }

    private let trustedKeys: [String: String]
    private let storageURL: URL?
    private var state: RecipeBlocklist?

    public init(
        trustedKeys: [String: String],
        storageURL: URL? = nil,
        initial: RecipeBlocklist? = nil
    ) {
        self.trustedKeys = trustedKeys
        self.storageURL = storageURL
        if let initial {
            self.state = initial
        } else if let storageURL, let data = try? Data(contentsOf: storageURL),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  RecipeAttribution.verifyBlocklist(blocklistJSON: json, trustedKeys: trustedKeys, currentRevision: 0).ok,
                  let decoded = try? JSONDecoder().decode(RecipeBlocklist.self, from: data) {
            self.state = decoded
        } else {
            self.state = nil
        }
    }

    public func current() -> RecipeBlocklist? { state }

    /// Apply an update only if signed by a pinned Trust & Safety key with a strictly higher revision.
    /// On failure, the update is discarded and the last verified blocklist remains in force.
    public func applySignedUpdate(data: Data) throws -> (ok: Bool, reason: String?) {
        guard let json = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw StoreError.invalidJSON
        }
        let check = RecipeAttribution.verifyBlocklist(
            blocklistJSON: json,
            trustedKeys: trustedKeys,
            currentRevision: state?.revision ?? 0
        )
        guard check.ok else { return check }
        let decoded = try JSONDecoder().decode(RecipeBlocklist.self, from: data)
        if let storageURL {
            let dir = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: storageURL, options: .atomic)
        }
        state = decoded
        return (true, nil)
    }

    public func match(recipeJSON: [String: Any]) throws -> RecipeBlocklistEntry? {
        try state?.match(recipeJSON: recipeJSON)
    }
}

/// Combined outcome of content hashing, attribution verification, and blocklist screening on import.
/// Hashes and signatures verify bytes and creator-key binding only; they never prove authorship, originality, or rights.
public struct RecipeImportVerification: Sendable, Equatable {
    public var allowed: Bool
    public var contentHash: String
    public var attribution: RecipeAttribution.AttributionReport
    public var blockedBy: RecipeBlocklistEntry?

    public init(
        allowed: Bool,
        contentHash: String,
        attribution: RecipeAttribution.AttributionReport,
        blockedBy: RecipeBlocklistEntry? = nil
    ) {
        self.allowed = allowed
        self.contentHash = contentHash
        self.attribution = attribution
        self.blockedBy = blockedBy
    }
}

/// Public facade for Halo app hosts verifying imported recipes against a cached Creator Directory and signed blocklist.
/// Unsigned or unknown-key recipes remain allowed (`attribution.ok == true`); invalid signatures and blocklist hits are refused.
/// Hashes and signatures never prove authorship, originality, or copyright ownership (ADR-0022, ADR-0023).
public enum HaloFXAttribution {
    public enum VerificationError: Error, Sendable, Equatable {
        case invalidJSONObject
    }

    public static func verifyImport(
        data: Data,
        directory: CreatorDirectoryCache,
        blocklist: RecipeBlocklistStore? = nil,
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) async throws -> RecipeImportVerification {
        guard let recipeJSON = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw VerificationError.invalidJSONObject
        }
        let keys = await directory.keyDirectory()
        let activeBlocklist = await blocklist?.current()
        return try verifyImport(
            recipeJSON: recipeJSON,
            directory: keys,
            blocklist: activeBlocklist,
            signedAt: signedAt,
            ancestorSignedAt: ancestorSignedAt
        )
    }

    public static func verifyImport(
        recipeJSON: [String: Any],
        directory: [String: RecipeAttribution.CreatorKeyRecord],
        blocklist: RecipeBlocklist? = nil,
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) throws -> RecipeImportVerification {
        let contentHash = try RecipeIntegrity.contentHash(recipeJSON: recipeJSON)
        let attribution = try RecipeAttribution.verifyRecipeAttribution(
            recipeJSON: recipeJSON,
            keyDirectory: directory,
            signedAt: signedAt,
            ancestorSignedAt: ancestorSignedAt
        )
        let blockedBy = try blocklist?.match(recipeJSON: recipeJSON)
        let allowed = blockedBy == nil && attribution.ok
        return RecipeImportVerification(
            allowed: allowed,
            contentHash: contentHash,
            attribution: attribution,
            blockedBy: blockedBy
        )
    }
}
