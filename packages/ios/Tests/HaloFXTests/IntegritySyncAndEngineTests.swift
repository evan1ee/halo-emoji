import CryptoKit
import Foundation
import HaloFX
import HaloFXRuntime
import HaloFXUI
import Testing

@Suite("Integrity sync clients & HaloFXEngine policy")
struct IntegritySyncAndEngineTests {
    private func makeSignedBlocklistData(
        revision: Int,
        entries: [[String: String]],
        key: Curve25519.Signing.PrivateKey,
        keyId: String
    ) throws -> Data {
        var payload: [String: Any] = [
            "format": "halo-fx.blocklist",
            "revision": revision,
            "entries": entries,
        ]
        let bytes = try RecipeIntegrity.blocklistSigningBytes(payload)
        let sig = try key.signature(for: bytes)
        payload["signature"] = [
            "alg": "Ed25519",
            "keyId": keyId,
            "value": RecipeIntegrity.base64urlEncode(sig),
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func makeHTTP(_ url: URL, status: Int, etag: String? = nil) -> HTTPURLResponse {
        var headers: [String: String] = [:]
        if let etag { headers["ETag"] = etag }
        return HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    private func minimalRecipeJSON(
        id: String = "test.engine_integrity",
        creatorId: String? = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa",
        fallback: String? = nil,
        parentHash: String? = nil,
        rootHash: String? = nil
    ) -> [String: Any] {
        var meta: [String: Any] = [
            "name": "Engine Integrity Test",
            "summary": "Minimal valid recipe for integrity testing.",
            "revision": 1,
            "category": "joy",
            "tags": ["test"],
            "origin": "human",
        ]
        if let creatorId {
            meta["author"] = ["kind": "creator", "id": creatorId]
        }
        if let parentHash { meta["parentHash"] = parentHash }
        if let rootHash { meta["rootHash"] = rootHash }
        if parentHash != nil || rootHash != nil {
            meta["lineage"] = [[
                "id": "parent",
                "hash": parentHash ?? rootHash ?? "",
                "revision": 1,
                "author": ["kind": "anonymous"],
            ]]
        }
        return [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": id,
            "meta": meta,
            "requires": [
                "registry": 14,
                "capabilities": ["emoji.character"],
                "audio": "optional",
                "haptics": "optional",
                "fallback": fallback ?? "none",
            ],
            "characters": [[
                "id": "hero",
                "role": "hero",
                "emoji": "😀",
                "at": [0.5, 0.5],
                "scale": 1.0,
                "start": 0.0,
                "duration": 1.0,
            ]],
        ]
    }

    @Test("CreatorDirectorySyncClient handles 200 update, fresh skip, 304 ETag, and rollback rejection")
    func directorySyncFlow() async throws {
        let endpoint = URL(string: "https://example.invalid/directory.json")!
        let cache = CreatorDirectoryCache()
        let key = Curve25519.Signing.PrivateKey()
        let keyB64 = RecipeIntegrity.base64urlEncode(key.publicKey.rawRepresentation)
        let t0 = Date(timeIntervalSince1970: 1_760_000_000)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let snapV2 = CreatorDirectorySnapshot(
            revision: 2,
            updatedAt: t0,
            etag: nil,
            keys: ["k2": .init(creatorId: "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa", publicKey: keyB64)]
        )
        let snapV1 = CreatorDirectorySnapshot(revision: 1, updatedAt: t0, keys: [:])
        let v2Data = try encoder.encode(snapV2)
        let v1Data = try encoder.encode(snapV1)

        final class Counter: @unchecked Sendable {
            var count = 0
            var lastIfNoneMatch: String?
            var nextStatus = 200
            var nextData = Data()
            var nextETag: String?
        }
        let state = Counter()
        state.nextData = v2Data
        state.nextETag = "\"dir-v2\""

        let client = CreatorDirectorySyncClient(endpoint: endpoint, cache: cache, maxAge: 3600) { request in
            state.count += 1
            state.lastIfNoneMatch = request.value(forHTTPHeaderField: "If-None-Match")
            return (state.nextData, makeHTTP(endpoint, status: state.nextStatus, etag: state.nextETag))
        }

        // First call fetches v2 and stores ETag.
        let r1 = try await client.refreshIfNeeded(now: t0)
        #expect(r1 == .init(outcome: .updated, revision: 2, reason: nil))
        #expect(await cache.snapshot().etag == "\"dir-v2\"")
        #expect(state.count == 1)

        // Fresh call skips network.
        let r2 = try await client.refreshIfNeeded(now: t0.addingTimeInterval(100))
        #expect(r2 == .init(outcome: .notModified, revision: 2, reason: "fresh"))
        #expect(state.count == 1)

        // Stale call sends If-None-Match and handles 304.
        state.nextStatus = 304
        state.nextData = Data()
        let t1 = t0.addingTimeInterval(4000)
        let r3 = try await client.refreshIfNeeded(now: t1)
        #expect(r3 == .init(outcome: .notModified, revision: 2, reason: "not-modified"))
        #expect(state.lastIfNoneMatch == "\"dir-v2\"")
        #expect(await cache.snapshot().updatedAt == t1)

        // Rollback rejected while keeping v2.
        state.nextStatus = 200
        state.nextData = v1Data
        state.nextETag = "\"dir-v1\""
        let r4 = try await client.refreshIfNeeded(force: true, now: t1.addingTimeInterval(10))
        #expect(r4 == .init(outcome: .rejected, revision: 2, reason: "rollback"))
        #expect(await cache.record(for: "k2")?.publicKey == keyB64)
    }

    @Test("BlocklistSyncClient handles signed updates, 304 ETag, forced critical refresh, and rejects bad/rollback payloads")
    func blocklistSyncFlow() async throws {
        let endpoint = URL(string: "https://example.invalid/blocklist.json")!
        let tsKey = Curve25519.Signing.PrivateKey()
        let rogueKey = Curve25519.Signing.PrivateKey()
        let trusted = ["ts-1": RecipeIntegrity.base64urlEncode(tsKey.publicKey.rawRepresentation)]
        let store = RecipeBlocklistStore(trustedKeys: trusted)
        let t0 = Date(timeIntervalSince1970: 1_760_000_000)

        let v2Data = try makeSignedBlocklistData(revision: 2, entries: [], key: tsKey, keyId: "ts-1")
        let v1Data = try makeSignedBlocklistData(revision: 1, entries: [], key: tsKey, keyId: "ts-1")
        let badSigData = try makeSignedBlocklistData(revision: 3, entries: [], key: rogueKey, keyId: "ts-1")

        final class Mock: @unchecked Sendable {
            var count = 0
            var lastIfNoneMatch: String?
            var status = 200
            var data = Data()
            var etag: String?
        }
        let mock = Mock()
        mock.data = v2Data
        mock.etag = "\"bl-v2\""

        let client = BlocklistSyncClient(endpoint: endpoint, store: store, maxAge: 3600) { request in
            mock.count += 1
            mock.lastIfNoneMatch = request.value(forHTTPHeaderField: "If-None-Match")
            return (mock.data, makeHTTP(endpoint, status: mock.status, etag: mock.etag))
        }

        let r1 = try await client.refreshIfNeeded(now: t0)
        #expect(r1 == .init(outcome: .updated, revision: 2, reason: nil))

        // Fresh skips network.
        let r2 = try await client.refreshIfNeeded(now: t0.addingTimeInterval(60))
        #expect(r2 == .init(outcome: .notModified, revision: 2, reason: "fresh"))
        #expect(mock.count == 1)

        // Forced critical refresh hits network with If-None-Match and accepts 304.
        mock.status = 304
        mock.data = Data()
        let r3 = try await client.refreshIfNeeded(force: true, now: t0.addingTimeInterval(120))
        #expect(r3 == .init(outcome: .notModified, revision: 2, reason: "not-modified"))
        #expect(mock.lastIfNoneMatch == "\"bl-v2\"")

        // Tampered / foreign key rejected; keeps v2.
        mock.status = 200
        mock.data = badSigData
        let r4 = try await client.refreshIfNeeded(force: true, now: t0.addingTimeInterval(180))
        #expect(r4 == .init(outcome: .rejected, revision: 2, reason: "bad signature"))
        #expect(await store.current()?.revision == 2)

        // Rollback rejected; keeps v2.
        mock.data = v1Data
        let r5 = try await client.refreshIfNeeded(force: true, now: t0.addingTimeInterval(240))
        #expect(r5 == .init(outcome: .rejected, revision: 2, reason: "rollback"))
        #expect(await store.current()?.revision == 2)
    }

    @MainActor
    @Test("HaloFXEngine enforces integrity policy on registerVerified and playVerifiedRecipe without falling back")
    func engineIntegrityEnforcement() async throws {
        let creatorKey = Curve25519.Signing.PrivateKey()
        let tsKey = Curve25519.Signing.PrivateKey()
        let creatorId = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"
        let creatorKeyId = "key_00000000000000000000000001"
        let dirCache = CreatorDirectoryCache(initial: CreatorDirectorySnapshot(
            revision: 1,
            updatedAt: Date(),
            keys: [creatorKeyId: .init(creatorId: creatorId, publicKey: RecipeIntegrity.base64urlEncode(creatorKey.publicKey.rawRepresentation))]
        ))
        let blockStore = RecipeBlocklistStore(trustedKeys: ["ts-1": RecipeIntegrity.base64urlEncode(tsKey.publicKey.rawRepresentation)])

        var signedRecipe = minimalRecipeJSON(id: "test.signed_ok", creatorId: creatorId)
        signedRecipe["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: signedRecipe, privateKey: creatorKey, keyId: creatorKeyId).json
        let signedData = try JSONSerialization.data(withJSONObject: signedRecipe)

        let unsignedRecipe = minimalRecipeJSON(id: "test.unsigned_ok", creatorId: nil)
        let unsignedData = try JSONSerialization.data(withJSONObject: unsignedRecipe)

        var tamperedRecipe = minimalRecipeJSON(id: "test.tampered", creatorId: creatorId, fallback: "lightning_strike")
        tamperedRecipe["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: tamperedRecipe, privateKey: creatorKey, keyId: creatorKeyId).json
        tamperedRecipe["id"] = "test.tampered_edited"
        let tamperedData = try JSONSerialization.data(withJSONObject: tamperedRecipe)

        let blockedRoot = "sha256:" + String(repeating: "d", count: 64)
        let blData = try makeSignedBlocklistData(
            revision: 1,
            entries: [["hash": blockedRoot, "scope": "lineage", "reason": "abuse"]],
            key: tsKey,
            keyId: "ts-1"
        )
        #expect(try await blockStore.applySignedUpdate(data: blData).ok)

        var lineageBlockedRecipe = minimalRecipeJSON(
            id: "test.lineage_blocked",
            creatorId: creatorId,
            fallback: "lightning_strike",
            parentHash: blockedRoot,
            rootHash: blockedRoot
        )
        lineageBlockedRecipe["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: lineageBlockedRecipe, privateKey: creatorKey, keyId: creatorKeyId).json
        let lineageBlockedData = try JSONSerialization.data(withJSONObject: lineageBlockedRecipe)

        // Permissive policy (unsigned allowed, invalid/blocked refused).
        let engine = HaloFXEngine(integrity: HaloFXIntegrityPolicy(directory: dirCache, blocklist: blockStore))
        let surface = HaloFXSurface()

        let signedVer = try await engine.registerVerified(HaloFXRecipe(data: signedData))
        #expect(signedVer.attribution.top.status == .verified)

        let unsignedVer = try await engine.registerVerified(HaloFXRecipe(data: unsignedData))
        #expect(unsignedVer.attribution.top.status == .unsigned)

        // Tampered refused with NO fallback even though fallback is declared.
        let tamperedPlay = await engine.playVerifiedRecipe(HaloFXRecipe(data: tamperedData), in: surface)
        if case .refused = tamperedPlay.handle.phase {} else {
            Issue.record("expected tampered recipe to be refused, got \(tamperedPlay.handle.phase)")
        }
        #expect(tamperedPlay.handle.fellBack == nil)

        // Lineage-blocked refused with NO fallback even though signature is valid and fallback is declared.
        let blockedPlay = await engine.playVerifiedRecipe(HaloFXRecipe(data: lineageBlockedData), in: surface)
        if case .refused = blockedPlay.handle.phase {} else {
            Issue.record("expected lineage-blocked recipe to be refused, got \(blockedPlay.handle.phase)")
        }
        #expect(blockedPlay.verification?.blockedBy?.scope == .lineage)
        #expect(blockedPlay.handle.fellBack == nil)

        // Strict policy rejects unsigned recipes.
        let strictEngine = HaloFXEngine(integrity: HaloFXIntegrityPolicy(directory: dirCache, blocklist: blockStore, requireVerifiedSignature: true))
        let strictPlay = await strictEngine.playVerifiedRecipe(HaloFXRecipe(data: unsignedData), in: surface)
        if case .refused = strictPlay.handle.phase {} else {
            Issue.record("expected unsigned recipe to be refused under requireVerifiedSignature")
        }
    }
}
