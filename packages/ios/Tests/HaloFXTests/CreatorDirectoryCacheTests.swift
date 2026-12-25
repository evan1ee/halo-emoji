import CryptoKit
import Foundation
import HaloFXRuntime
import Testing

@Suite("CreatorDirectoryCache & HaloFXAttribution")
struct CreatorDirectoryCacheTests {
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

    private func makeTempFile(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("halofx-dir-tests-\(UUID().uuidString)", isDirectory: true)
        return dir.appendingPathComponent(name)
    }

    @Test("cache persists, merges, rejects rollbacks, and tracks staleness")
    func cachePersistenceAndRollback() async throws {
        let url = makeTempFile("directory.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let key = Curve25519.Signing.PrivateKey()
        let keyB64 = RecipeIntegrity.base64urlEncode(key.publicKey.rawRepresentation)
        let t0 = Date(timeIntervalSince1970: 1_760_000_000)

        let cache = CreatorDirectoryCache(storageURL: url)
        #expect(await cache.isStale(now: t0))

        let record1 = RecipeAttribution.CreatorKeyRecord(creatorId: "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa", publicKey: keyB64)
        try await cache.merge(keys: ["k1": record1], revision: 3, updatedAt: t0, etag: "\"v3\"")
        #expect(await cache.snapshot().revision == 3)
        #expect(await cache.isStale(maxAge: 3600, now: t0.addingTimeInterval(1800)) == false)
        #expect(await cache.isStale(maxAge: 3600, now: t0.addingTimeInterval(3601)) == true)

        // Rollback refused.
        let older = CreatorDirectorySnapshot(revision: 2, updatedAt: t0, keys: [:])
        do {
            try await cache.replace(with: older)
            Issue.record("expected rollback rejection")
        } catch let error as CreatorDirectoryCache.CacheError {
            #expect(error == .revisionRollback(current: 3, incoming: 2))
        }

        // Reload from disk.
        let reloaded = CreatorDirectoryCache(storageURL: url)
        #expect(await reloaded.snapshot().revision == 3)
        #expect(await reloaded.snapshot().etag == "\"v3\"")
        #expect(await reloaded.record(for: "k1") == record1)
    }

    @Test("blocklist store verifies signed updates, keeps prior list on failure, and matches content vs lineage")
    func blocklistVerificationAndMatching() async throws {
        let url = makeTempFile("blocklist.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let tsKey = Curve25519.Signing.PrivateKey()
        let foreignKey = Curve25519.Signing.PrivateKey()
        let trusted = ["ts-1": RecipeIntegrity.base64urlEncode(tsKey.publicKey.rawRepresentation)]

        let badHash = "sha256:" + String(repeating: "a", count: 64)
        let rootHash = "sha256:" + String(repeating: "b", count: 64)

        let store = RecipeBlocklistStore(trustedKeys: trusted, storageURL: url)
        let v2 = try makeSignedBlocklistData(
            revision: 2,
            entries: [
                ["hash": badHash, "scope": "content", "reason": "abuse"],
                ["hash": rootHash, "scope": "lineage", "reason": "rights"],
            ],
            key: tsKey,
            keyId: "ts-1"
        )
        let res2 = try await store.applySignedUpdate(data: v2)
        #expect(res2.ok)
        #expect(await store.current()?.revision == 2)

        // Rollback rejected, keeps v2.
        let v1 = try makeSignedBlocklistData(revision: 1, entries: [], key: tsKey, keyId: "ts-1")
        let res1 = try await store.applySignedUpdate(data: v1)
        #expect(!res1.ok && res1.reason == "rollback")
        #expect(await store.current()?.revision == 2)

        // Foreign key rejected, keeps v2.
        let foreign = try makeSignedBlocklistData(revision: 3, entries: [], key: foreignKey, keyId: "ts-1")
        let resForeign = try await store.applySignedUpdate(data: foreign)
        #expect(!resForeign.ok && resForeign.reason == "bad signature")
        #expect(await store.current()?.revision == 2)

        // Reload from disk.
        let reloaded = RecipeBlocklistStore(trustedKeys: trusted, storageURL: url)
        #expect(await reloaded.current()?.revision == 2)
    }

    @Test("HaloFXAttribution.verifyImport handles signed, unsigned, unknown-key, tampered, and lineage-blocked recipes")
    func verifyImportEndToEnd() async throws {
        let creatorKey = Curve25519.Signing.PrivateKey()
        let tsKey = Curve25519.Signing.PrivateKey()
        let creatorId = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"
        let keyB64 = RecipeIntegrity.base64urlEncode(creatorKey.publicKey.rawRepresentation)

        let cache = CreatorDirectoryCache(initial: CreatorDirectorySnapshot(
            revision: 1,
            updatedAt: Date(),
            keys: ["creator-k1": .init(creatorId: creatorId, publicKey: keyB64)]
        ))

        var recipe: [String: Any] = [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": "test.import_verification",
            "meta": [
                "name": "Import Test",
                "summary": "Verify import facade.",
                "revision": 1,
                "author": ["kind": "creator", "id": creatorId],
            ],
        ]

        // Unsigned is allowed with status .unsigned.
        let unsignedData = try JSONSerialization.data(withJSONObject: recipe)
        let unsignedReport = try await HaloFXAttribution.verifyImport(data: unsignedData, directory: cache)
        #expect(unsignedReport.allowed)
        #expect(unsignedReport.attribution.top.status == .unsigned)

        // Signed with registered key is allowed and .verified.
        let sig = try RecipeAttribution.signRecipeManifest(recipeJSON: recipe, privateKey: creatorKey, keyId: "creator-k1")
        recipe["signature"] = sig.json
        let signedData = try JSONSerialization.data(withJSONObject: recipe)
        let signedReport = try await HaloFXAttribution.verifyImport(data: signedData, directory: cache)
        #expect(signedReport.allowed)
        #expect(signedReport.attribution.top.status == .verified)
        #expect(signedReport.attribution.top.creatorId == creatorId)

        // Unknown key is allowed with status .unverified.
        let emptyCache = CreatorDirectoryCache()
        let unknownReport = try await HaloFXAttribution.verifyImport(data: signedData, directory: emptyCache)
        #expect(unknownReport.allowed)
        #expect(unknownReport.attribution.top.status == .unverified)

        // Tampered body invalidates signature and disallows import.
        var tampered = recipe
        tampered["id"] = "test.tampered"
        let tamperedData = try JSONSerialization.data(withJSONObject: tampered)
        let tamperedReport = try await HaloFXAttribution.verifyImport(data: tamperedData, directory: cache)
        #expect(!tamperedReport.allowed)
        #expect(tamperedReport.attribution.top.status == .invalid)

        // Lineage-scoped blocklist blocks a remix referencing the prohibited rootHash.
        let bannedRoot = "sha256:" + String(repeating: "c", count: 64)
        let blockStore = RecipeBlocklistStore(trustedKeys: ["ts-1": RecipeIntegrity.base64urlEncode(tsKey.publicKey.rawRepresentation)])
        let listData = try makeSignedBlocklistData(
            revision: 1,
            entries: [["hash": bannedRoot, "scope": "lineage", "reason": "rights"]],
            key: tsKey,
            keyId: "ts-1"
        )
        #expect(try await blockStore.applySignedUpdate(data: listData).ok)

        var remix = recipe
        var meta = remix["meta"] as! [String: Any]
        meta["parentHash"] = bannedRoot
        meta["rootHash"] = bannedRoot
        meta["lineage"] = [["id": "orig", "hash": bannedRoot, "revision": 1, "author": ["kind": "anonymous"]]]
        remix["meta"] = meta
        remix["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: remix, privateKey: creatorKey, keyId: "creator-k1").json
        let remixData = try JSONSerialization.data(withJSONObject: remix)
        let blockedReport = try await HaloFXAttribution.verifyImport(data: remixData, directory: cache, blocklist: blockStore)
        #expect(!blockedReport.allowed)
        #expect(blockedReport.attribution.top.status == .verified)
        #expect(blockedReport.blockedBy?.hash == bannedRoot)
        #expect(blockedReport.blockedBy?.scope == .lineage)
    }
}
