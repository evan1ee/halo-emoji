import CryptoKit
import Foundation
import Testing
@testable import HaloFXRuntime

/// Cross-language parity with `tools/spec-check/src/integrity.mjs` and Ed25519 attribution verification (ADR-0023).
@Suite("Recipe attribution & Ed25519 signatures (ADR-0023)")
struct RecipeAttributionTests {
    private static func makeOriginal() -> [String: Any] {
        [
            "format": "halo-emoji.recipe",
            "schema": 5,
            "id": "example.minimal_snow",
            "meta": [
                "name": "Minimal Snow",
                "summary": "Soft snowfall behind a native snowflake hero.",
                "category": "nature",
                "revision": 1,
                "origin": "human",
                "author": ["kind": "creator", "id": "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"],
                "sharing": ["permission": "public"],
            ] as [String: Any],
            "requires": [
                "registry": 26,
                "capabilities": ["emoji.character", "shape.flake"],
                "fallback": "none",
            ] as [String: Any],
            "characters": [["id": "hero", "emoji": "❄️", "at": [0.5, 0.5]] as [String: Any]],
            "visual": [
                "layers": [[
                    "shape": "flake",
                    "layer": "front",
                    "count": 24,
                    "colors": ["#ffffff"],
                    "emitter": ["type": "area", "x": [0, 1], "y": [-0.1, 0]] as [String: Any],
                    "velocity": ["x": [-15, 15], "y": [40, 80]] as [String: Any],
                    "timing": ["delay": [0, 1], "life": 2.5] as [String: Any],
                    "size": [6, 12],
                ] as [String: Any]],
            ] as [String: Any],
        ]
    }

    private static func makeRemix() throws -> [String: Any] {
        var orig = makeOriginal()
        let origHash = try RecipeIntegrity.contentHash(recipeJSON: orig)
        var meta = try #require(orig["meta"] as? [String: Any])
        let origAuthor = try #require(meta["author"])
        meta["name"] = "Minimal Snow Remix"
        meta["revision"] = 2
        meta["author"] = ["kind": "creator", "id": "cr_bbbbbbbbbbbbbbbbbbbbbbbbbb"]
        meta["parentHash"] = origHash
        meta["rootHash"] = origHash
        meta["lineage"] = [[
            "id": "example.minimal_snow",
            "revision": 1,
            "hash": origHash,
            "author": origAuthor,
            "relation": "remix",
            "permission": "public",
        ] as [String: Any]]
        orig["id"] = "example.minimal_snow_remix"
        orig["meta"] = meta
        return orig
    }

    @Test("canonical JSON sorts keys, strips whitespace, and distinguishes booleans from numbers")
    func canonicalJSON() throws {
        let obj: [String: Any] = ["b": [1, ["d": 2, "c": "x"] as [String: Any]] as [Any], "a": true, "z": false, "n": NSNull()]
        #expect(try RecipeIntegrity.canonicalJSON(obj) == #"{"a":true,"b":[1,{"c":"x","d":2}],"n":null,"z":false}"#)

        // Round-tripped through JSONSerialization (__NSCFBoolean vs __NSCFNumber).
        let data = try JSONSerialization.data(withJSONObject: obj)
        let decoded = try JSONSerialization.jsonObject(with: data)
        #expect(try RecipeIntegrity.canonicalJSON(decoded) == #"{"a":true,"b":[1,{"c":"x","d":2}],"n":null,"z":false}"#)

        // Forward slash is not escaped, decimals and negative zero match JS JSON.stringify.
        let extras: [String: Any] = ["path": "a/b", "zero": -0.0, "frac": 0.25, "dec": 4.12]
        #expect(try RecipeIntegrity.canonicalJSON(extras) == #"{"dec":4.12,"frac":0.25,"path":"a/b","zero":0}"#)
    }

    @Test("content hash ignores $schema, top-level signature, and matches Node integrity.mjs")
    func contentHashParity() throws {
        var r = try Self.makeRemix()
        let h = try RecipeIntegrity.contentHash(recipeJSON: r)
        #expect(h.hasPrefix("sha256:") && h.count == 71)

        r["$schema"] = "../../spec/recipe/v5/recipe.schema.json"
        r["signature"] = ["alg": "Ed25519", "keyId": "key_" + String(repeating: "a", count: 26), "value": String(repeating: "A", count: 86)]
        #expect(try RecipeIntegrity.contentHash(recipeJSON: r) == h)

        #if os(macOS)
        // Compare against Node's contentHash when available on the host. `Process` does not exist on iOS.
        let node = Process()
        node.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let integrityScript = repoRoot.appendingPathComponent("tools/spec-check/src/integrity.mjs").path
        let payload = String(decoding: try JSONSerialization.data(withJSONObject: Self.makeOriginal()), as: UTF8.self)
        node.arguments = ["node", "-e", "import('\(integrityScript)').then(m => console.log(m.contentHash(\(payload))))"]
        let pipe = Pipe()
        node.standardOutput = pipe
        try node.run()
        node.waitUntilExit()
        if node.terminationStatus == 0 {
            let nodeHash = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            #expect(try RecipeIntegrity.contentHash(recipeJSON: Self.makeOriginal()) == nodeHash)
        }
        #endif
    }

    @Test("Ed25519 manifest signing verifies creator attribution and rejects tampering")
    func attributionVerification() throws {
        let creatorA = Curve25519.Signing.PrivateKey()
        let creatorB = Curve25519.Signing.PrivateKey()
        let pubA = RecipeIntegrity.base64urlEncode(creatorA.publicKey.rawRepresentation)
        let pubB = RecipeIntegrity.base64urlEncode(creatorB.publicKey.rawRepresentation)
        let formatter = ISO8601DateFormatter()
        let cutoff = try #require(formatter.date(from: "2026-06-01T00:00:00Z"))
        let beforeCutoff = try #require(formatter.date(from: "2026-05-31T23:59:59Z"))

        var orig = Self.makeOriginal()
        let creatorAId = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"
        let keyDirectory: [String: RecipeAttribution.CreatorKeyRecord] = [
            "key_a1": .init(creatorId: creatorAId, publicKey: pubA, status: "active"),
            "key_a_retired": .init(creatorId: creatorAId, publicKey: pubA, status: "retired"),
            "key_a_revoked": .init(creatorId: creatorAId, publicKey: pubA, revokedAt: cutoff),
            "key_a_compromised": .init(creatorId: creatorAId, publicKey: pubA, compromisedSince: cutoff),
            "key_b1": .init(creatorId: "cr_bbbbbbbbbbbbbbbbbbbbbbbbbb", publicKey: pubB, status: "active"),
        ]

        let sigA = try RecipeAttribution.signRecipeManifest(recipeJSON: orig, privateKey: creatorA, keyId: "key_a1")
        orig["signature"] = sigA.json
        let valid = try RecipeAttribution.verifyRecipeAttribution(recipeJSON: orig, keyDirectory: keyDirectory)
        #expect(valid.ok)
        #expect(valid.top.status == .verified)
        #expect(valid.top.creatorId == creatorAId)
        #expect(valid.top.claim == "signed by registered creator key")

        // Tampered content fails with bad signature.
        var tamperedContent = orig
        var visual = try #require(tamperedContent["visual"] as? [String: Any])
        var layers = try #require(visual["layers"] as? [[String: Any]])
        layers[0]["count"] = 25
        visual["layers"] = layers
        tamperedContent["visual"] = visual
        #expect(try RecipeAttribution.verifyRecipeAttribution(recipeJSON: tamperedContent, keyDirectory: keyDirectory).top.reason == "bad signature")

        // Tampered author fails with creator mismatch.
        var tamperedAuthor = orig
        var meta = try #require(tamperedAuthor["meta"] as? [String: Any])
        meta["author"] = ["kind": "creator", "id": "cr_bbbbbbbbbbbbbbbbbbbbbbbbbb"]
        tamperedAuthor["meta"] = meta
        #expect(try RecipeAttribution.verifyRecipeAttribution(recipeJSON: tamperedAuthor, keyDirectory: keyDirectory).top.reason == "creator mismatch")

        // Unsigned import is accepted as unverified.
        var unsigned = orig
        unsigned.removeValue(forKey: "signature")
        let unsignedReport = try RecipeAttribution.verifyRecipeAttribution(recipeJSON: unsigned, keyDirectory: keyDirectory)
        #expect(unsignedReport.ok && unsignedReport.top.status == .unsigned)

        // Unknown key is accepted as unverified.
        var unknown = orig
        unknown["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: orig, privateKey: creatorA, keyId: "key_unknown").json
        let unknownReport = try RecipeAttribution.verifyRecipeAttribution(recipeJSON: unknown, keyDirectory: keyDirectory)
        #expect(unknownReport.ok && unknownReport.top.status == .unverified && unknownReport.top.reason == "unknown key")

        // Key rotation: retired key still verifies.
        let manifest = try RecipeIntegrity.signedManifest(recipeJSON: orig)
        let retiredSig = try RecipeAttribution.signRecipeManifest(recipeJSON: orig, privateKey: creatorA, keyId: "key_a_retired")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: retiredSig, keyDirectory: keyDirectory).status == .verified)

        // Revoked key accepts before revokedAt, rejects at/after revokedAt.
        let revokedSig = try RecipeAttribution.signRecipeManifest(recipeJSON: orig, privateKey: creatorA, keyId: "key_a_revoked")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: revokedSig, keyDirectory: keyDirectory, signedAt: beforeCutoff).status == .verified)
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: revokedSig, keyDirectory: keyDirectory, signedAt: cutoff).reason == "key revoked")

        // Compromised key rejects without timestamp or at/after cutoff; accepts strictly earlier.
        let compSig = try RecipeAttribution.signRecipeManifest(recipeJSON: orig, privateKey: creatorA, keyId: "key_a_compromised")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: compSig, keyDirectory: keyDirectory).reason == "key compromised")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: compSig, keyDirectory: keyDirectory, signedAt: cutoff).reason == "key compromised")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: compSig, keyDirectory: keyDirectory, signedAt: beforeCutoff).status == .verified)

        // Malformed algorithm rejected.
        let badAlg = RecipeAttribution.RecipeSignature(alg: "RS256", keyId: "key_a1", value: "abc")
        #expect(RecipeAttribution.verifyManifestSignature(manifest: manifest, signature: badAlg, keyDirectory: keyDirectory).reason == "malformed signature")

        // Multi-hop remix lineage verification.
        var remix = try Self.makeRemix()
        var remixMeta = try #require(remix["meta"] as? [String: Any])
        var lineage = try #require(remixMeta["lineage"] as? [[String: Any]])
        lineage[0]["signature"] = sigA.json
        remixMeta["lineage"] = lineage
        remix["meta"] = remixMeta
        remix["signature"] = try RecipeAttribution.signRecipeManifest(recipeJSON: remix, privateKey: creatorB, keyId: "key_b1").json
        let lineageOk = try RecipeAttribution.verifyRecipeAttribution(recipeJSON: remix, keyDirectory: keyDirectory)
        #expect(lineageOk.ok && lineageOk.top.status == .verified && lineageOk.lineage.count == 1 && lineageOk.lineage[0].status == .verified)

        lineage[0]["revision"] = 99
        remixMeta["lineage"] = lineage
        remix["meta"] = remixMeta
        let lineageBad = try RecipeAttribution.verifyRecipeAttribution(recipeJSON: remix, keyDirectory: keyDirectory)
        #expect(!lineageBad.ok && lineageBad.lineage[0].status == .invalid && lineageBad.lineage[0].reason == "bad signature")
    }

    @Test("blocklist signature verification enforces pinned key and revision monotonicity")
    func blocklistVerification() throws {
        let tns = Curve25519.Signing.PrivateKey()
        let other = Curve25519.Signing.PrivateKey()
        let trusted = ["tns-1": RecipeIntegrity.base64urlEncode(tns.publicKey.rawRepresentation)]

        var doc: [String: Any] = [
            "format": "halo-fx.blocklist",
            "revision": 7,
            "entries": [["hash": "sha256:" + String(repeating: "a", count: 64), "scope": "content", "reason": "abuse"]],
        ]
        let bytes = try RecipeIntegrity.blocklistSigningBytes(doc)
        doc["signature"] = ["alg": "Ed25519", "keyId": "tns-1", "value": RecipeIntegrity.base64urlEncode(try tns.signature(for: bytes))]

        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: doc, trustedKeys: trusted, currentRevision: 6).ok)
        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: doc, trustedKeys: trusted, currentRevision: 7).reason == "rollback")

        var tampered = doc
        tampered["entries"] = []
        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: tampered, trustedKeys: trusted, currentRevision: 0).reason == "bad signature")

        var wrongKey = doc
        wrongKey["signature"] = ["alg": "Ed25519", "keyId": "tns-1", "value": RecipeIntegrity.base64urlEncode(try other.signature(for: bytes))]
        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: wrongKey, trustedKeys: trusted, currentRevision: 0).reason == "bad signature")

        var untrusted = doc
        untrusted["signature"] = ["alg": "Ed25519", "keyId": "evil", "value": RecipeIntegrity.base64urlEncode(try other.signature(for: bytes))]
        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: untrusted, trustedKeys: trusted, currentRevision: 0).reason == "untrusted key")

        var unsigned = doc
        unsigned.removeValue(forKey: "signature")
        #expect(RecipeAttribution.verifyBlocklist(blocklistJSON: unsigned, trustedKeys: trusted, currentRevision: 0).reason == "unsigned")
    }
}
