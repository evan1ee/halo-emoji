import Foundation

/// Async HTTP transport closure used by `CreatorDirectorySyncClient` and `BlocklistSyncClient` (injectable for tests).
public typealias IntegrityHTTPTransport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

public enum IntegrityHTTPTransports {
    /// Default transport backed by `URLSession.shared`.
    public static let urlSession: IntegrityHTTPTransport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

/// Outcome of refreshing a Creator Directory snapshot or Trust & Safety blocklist (ADR-0024).
public struct IntegrityRefreshResult: Sendable, Equatable {
    public enum Outcome: String, Sendable, Equatable {
        case updated
        case notModified
        case rejected
    }

    public var outcome: Outcome
    public var revision: Int?
    public var reason: String?

    public init(outcome: Outcome, revision: Int? = nil, reason: String? = nil) {
        self.outcome = outcome
        self.revision = revision
        self.reason = reason
    }
}

/// Fetches Creator Directory snapshots with ETag / `If-None-Match` support and 6-hour cadence (ADR-0024).
public actor CreatorDirectorySyncClient {
    public let endpoint: URL
    public let cache: CreatorDirectoryCache
    public let maxAge: TimeInterval
    private let transport: IntegrityHTTPTransport

    public init(
        endpoint: URL,
        cache: CreatorDirectoryCache,
        maxAge: TimeInterval = 6 * 3600,
        transport: @escaping IntegrityHTTPTransport = IntegrityHTTPTransports.urlSession
    ) {
        self.endpoint = endpoint
        self.cache = cache
        self.maxAge = maxAge
        self.transport = transport
    }

    public func refreshIfNeeded(force: Bool = false, now: Date = Date()) async throws -> IntegrityRefreshResult {
        let current = await cache.snapshot()
        if !force, !(await cache.isStale(maxAge: maxAge, now: now)) {
            return IntegrityRefreshResult(outcome: .notModified, revision: current.revision, reason: "fresh")
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        if let etag = current.etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await transport(request)
        if response.statusCode == 304 {
            var refreshed = current
            refreshed.updatedAt = now
            try await cache.replace(with: refreshed, allowRollback: true)
            return IntegrityRefreshResult(outcome: .notModified, revision: current.revision, reason: "not-modified")
        }
        guard response.statusCode == 200 else {
            return IntegrityRefreshResult(outcome: .rejected, revision: current.revision, reason: "http-\(response.statusCode)")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var incoming: CreatorDirectorySnapshot
        do {
            incoming = try decoder.decode(CreatorDirectorySnapshot.self, from: data)
        } catch {
            return IntegrityRefreshResult(outcome: .rejected, revision: current.revision, reason: "invalid-json")
        }
        if incoming.etag == nil {
            incoming.etag = response.value(forHTTPHeaderField: "ETag")
        }
        incoming.updatedAt = now

        do {
            try await cache.replace(with: incoming)
        } catch CreatorDirectoryCache.CacheError.revisionRollback {
            return IntegrityRefreshResult(outcome: .rejected, revision: current.revision, reason: "rollback")
        }
        return IntegrityRefreshResult(outcome: .updated, revision: incoming.revision, reason: nil)
    }
}

/// Fetches signed Trust & Safety recipe blocklists with ETag / `If-None-Match` support, 6-hour cadence,
/// and `force: true` for critical-update notifications (which carry no entries and are not trusted) (ADR-0024).
public actor BlocklistSyncClient {
    public let endpoint: URL
    public let store: RecipeBlocklistStore
    public let maxAge: TimeInterval
    private let transport: IntegrityHTTPTransport
    private var lastCheckedAt: Date?
    private var lastETag: String?

    public init(
        endpoint: URL,
        store: RecipeBlocklistStore,
        maxAge: TimeInterval = 6 * 3600,
        transport: @escaping IntegrityHTTPTransport = IntegrityHTTPTransports.urlSession
    ) {
        self.endpoint = endpoint
        self.store = store
        self.maxAge = maxAge
        self.transport = transport
    }

    public func isStale(now: Date = Date()) -> Bool {
        guard let lastCheckedAt else { return true }
        return now.timeIntervalSince(lastCheckedAt) >= maxAge
    }

    public func refreshIfNeeded(force: Bool = false, now: Date = Date()) async throws -> IntegrityRefreshResult {
        let currentRevision = await store.current()?.revision
        if !force, !isStale(now: now) {
            return IntegrityRefreshResult(outcome: .notModified, revision: currentRevision, reason: "fresh")
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        if let lastETag {
            request.setValue(lastETag, forHTTPHeaderField: "If-None-Match")
        }

        let (data, response) = try await transport(request)
        if response.statusCode == 304 {
            lastCheckedAt = now
            return IntegrityRefreshResult(outcome: .notModified, revision: currentRevision, reason: "not-modified")
        }
        guard response.statusCode == 200 else {
            return IntegrityRefreshResult(outcome: .rejected, revision: currentRevision, reason: "http-\(response.statusCode)")
        }

        let applied = try await store.applySignedUpdate(data: data)
        guard applied.ok else {
            return IntegrityRefreshResult(outcome: .rejected, revision: await store.current()?.revision, reason: applied.reason)
        }
        lastCheckedAt = now
        lastETag = response.value(forHTTPHeaderField: "ETag")
        return IntegrityRefreshResult(outcome: .updated, revision: await store.current()?.revision, reason: nil)
    }
}
