import CryptoKit
import Foundation
import HaloFXCore

/// Canonical serialisation, SHA-256 content hashes, and signed manifest payloads matching
/// `tools/spec-check/src/integrity.mjs` (ADR-0022, ADR-0023).
/// These detect changed bytes and support moderation; they do not prove authorship, originality, or rights.
public enum RecipeIntegrity {
    public enum IntegrityError: Error, Sendable, Equatable {
        case nonFiniteNumber
        case unsupportedValue
        case invalidUTF8
        case invalidBase64URL
    }

    /// RFC 8785 canonical JSON for recipe values: UTF-16 sorted keys, no whitespace, ECMAScript-compatible numbers.
    public static func canonicalJSON(_ value: Any) throws -> String {
        if value is NSNull { return "null" }
        if type(of: value) == Bool.self, let b = value as? Bool {
            return b ? "true" : "false"
        }
        // Check NSNumber/CFBoolean BEFORE Int/Double casts: on Apple platforms `__NSCFBoolean as? Int` succeeds as 1/0.
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue ? "true" : "false"
            }
            let objCType = String(cString: number.objCType)
            switch objCType {
            // JSON numbers are doubles (RFC 8785), so an integer past 2^53 is written as the double it stands for.
            case "c", "i", "s", "l", "q":
                let integer = number.int64Value
                return integer.magnitude <= 1 << 53 ? String(integer) : try formatNumber(Double(integer))
            case "C", "I", "S", "L", "Q":
                let integer = number.uint64Value
                return integer <= 1 << 53 ? String(integer) : try formatNumber(Double(integer))
            default:
                return try formatNumber(exactDouble(number))
            }
        }
        if let intVal = value as? Int { return String(intVal) }
        if let int64Val = value as? Int64 { return String(int64Val) }
        if let uint64Val = value as? UInt64 { return String(uint64Val) }
        if let doubleVal = value as? Double { return try formatNumber(doubleVal) }
        if let floatVal = value as? Float { return try formatNumber(Double(floatVal)) }
        if let string = value as? String { return escapeString(string) }
        if let array = value as? [Any] {
            let parts = try array.map { try canonicalJSON($0) }
            return "[" + parts.joined(separator: ",") + "]"
        }
        if let dict = value as? [String: Any] {
            let sortedKeys = dict.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            let pairs = try sortedKeys.map { key -> String in
                guard let entry = dict[key] else { return "" }
                return "\(escapeString(key)):\(try canonicalJSON(entry))"
            }
            return "{" + pairs.joined(separator: ",") + "}"
        }
        throw IntegrityError.unsupportedValue
    }

    /// SHA-256 content hash of canonical recipe JSON without `$schema` and top-level `signature`.
    public static func contentHash(recipeJSON: [String: Any]) throws -> String {
        var content = recipeJSON
        content.removeValue(forKey: "$schema")
        content.removeValue(forKey: "signature")
        let canonical = try canonicalJSON(content)
        guard let data = canonical.data(using: .utf8) else { throw IntegrityError.invalidUTF8 }
        return sha256Hex(data)
    }

    /// The canonical manifest an Ed25519 signature covers (ADR-0023). Null fields stay explicit.
    public static func signedManifest(recipeJSON: [String: Any]) throws -> [String: Any] {
        let meta = recipeJSON["meta"] as? [String: Any]
        let author = meta?["author"] as? [String: Any]
        let creatorId: Any = (author?["kind"] as? String == "creator") ? (author?["id"] ?? NSNull()) : NSNull()
        let revision: Any = meta?["revision"] ?? 1
        return [
            "format": "halo-fx.recipe-manifest",
            "version": 1,
            "recipeId": recipeJSON["id"] ?? NSNull(),
            "creatorId": creatorId,
            "revision": revision,
            "contentHash": try contentHash(recipeJSON: recipeJSON),
            "parentHash": meta?["parentHash"] ?? NSNull(),
            "rootHash": meta?["rootHash"] ?? NSNull(),
        ]
    }

    /// Rebuilds a lineage ancestor's manifest from its entry so its copied signature can be verified.
    public static func ancestorManifest(entry: [String: Any]) -> [String: Any] {
        let author = entry["author"] as? [String: Any]
        let creatorId: Any = (author?["kind"] as? String == "creator") ? (author?["id"] ?? NSNull()) : NSNull()
        return [
            "format": "halo-fx.recipe-manifest",
            "version": 1,
            "recipeId": entry["id"] ?? NSNull(),
            "creatorId": creatorId,
            "revision": entry["revision"] ?? NSNull(),
            "contentHash": entry["hash"] ?? NSNull(),
            "parentHash": entry["parentHash"] ?? NSNull(),
            "rootHash": entry["rootHash"] ?? NSNull(),
        ]
    }

    /// Canonical UTF-8 bytes a creator's Ed25519 signature covers.
    public static func manifestSigningBytes(_ manifest: [String: Any]) throws -> Data {
        let canonical = try canonicalJSON(manifest)
        guard let data = canonical.data(using: .utf8) else { throw IntegrityError.invalidUTF8 }
        return data
    }

    /// Canonical UTF-8 bytes a Trust & Safety blocklist signature covers (without `$schema` and `signature`).
    public static func blocklistSigningBytes(_ blocklist: [String: Any]) throws -> Data {
        var signed = blocklist
        signed.removeValue(forKey: "$schema")
        signed.removeValue(forKey: "signature")
        let canonical = try canonicalJSON(signed)
        guard let data = canonical.data(using: .utf8) else { throw IntegrityError.invalidUTF8 }
        return data
    }

    public static func base64urlEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func base64urlDecode(_ text: String) throws -> Data {
        var padded = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = padded.count % 4
        if remainder > 0 { padded += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: padded) else { throw IntegrityError.invalidBase64URL }
        return data
    }

    private static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return "sha256:" + digest.map { String(format: "%02x", $0) }.joined()
    }

    /// The double nearest the number as written. `JSONSerialization` keeps long decimals as `NSDecimalNumber`, whose
    /// `doubleValue` can miss the nearest double (-0.019799999999999998 becomes -0.0198); its digits are exact.
    private static func exactDouble(_ number: NSNumber) -> Double {
        guard number is NSDecimalNumber else { return number.doubleValue }
        return Double(number.stringValue) ?? number.doubleValue
    }

    /// ECMAScript `Number::toString`, as RFC 8785 asks: the shortest digits that read back as `value`, plain from 1e-6 up
    /// to 1e21 and with an exponent outside that.
    private static func formatNumber(_ value: Double) throws -> String {
        guard value.isFinite else { throw IntegrityError.nonFiniteNumber }
        if value == 0 { return "0" }
        // Swift's description has the same shortest digits; only their layout differs.
        let parts = "\(value.magnitude)".split(separator: "e")
        let mantissa = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        let whole = mantissa[0], fraction = mantissa.count > 1 ? mantissa[1] : ""
        var digits = String(whole + fraction)
        // The value is 0.digits × 10^point.
        var point = whole.count + (parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
        while digits.hasPrefix("0") { digits.removeFirst(); point -= 1 }
        while digits.hasSuffix("0") { digits.removeLast() }

        // In steps: the CI compiler gives up on long string expressions.
        let count = digits.count
        var text = value < 0 ? "-" : ""
        if count <= point, point <= 21 {
            text += digits
            text += String(repeating: "0", count: point - count)
        } else if point > 0, point <= 21 {
            text += digits.prefix(point)
            text += "."
            text += digits.dropFirst(point)
        } else if point > -6, point <= 0 {
            text += "0."
            text += String(repeating: "0", count: -point)
            text += digits
        } else {
            let exponent = point - 1
            text += digits.prefix(1)
            if count > 1 {
                text += "."
                text += digits.dropFirst()
            }
            text += exponent < 0 ? "e-" : "e+"
            text += String(exponent.magnitude)
        }
        return text
    }

    private static func escapeString(_ string: String) -> String {
        var out = "\""
        out.reserveCapacity(string.count + 2)
        for scalar in string.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00..<0x20: out += String(format: "\\u%04x", scalar.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
        return out
    }
}

/// Ed25519 manifest attribution signing and verification matching `tools/spec-check/src/integrity.mjs` (ADR-0023).
/// A valid signature confirms signing by the registered creator key only; it never proves originality or rights.
public enum RecipeAttribution {
    public struct CreatorKeyRecord: Codable, Sendable, Equatable {
        public var creatorId: String?
        /// Raw 32-byte Ed25519 public key encoded as base64url without padding.
        public var publicKey: String
        public var status: String?
        public var revokedAt: Date?
        public var compromisedSince: Date?

        public init(
            creatorId: String? = nil,
            publicKey: String,
            status: String? = nil,
            revokedAt: Date? = nil,
            compromisedSince: Date? = nil
        ) {
            self.creatorId = creatorId
            self.publicKey = publicKey
            self.status = status
            self.revokedAt = revokedAt
            self.compromisedSince = compromisedSince
        }
    }

    public struct RecipeSignature: Codable, Sendable, Equatable {
        public var alg: String
        public var keyId: String
        public var value: String

        public init(alg: String = "Ed25519", keyId: String, value: String) {
            self.alg = alg
            self.keyId = keyId
            self.value = value
        }

        public init?(json: [String: Any]) {
            guard let alg = json["alg"] as? String,
                  let keyId = json["keyId"] as? String,
                  let value = json["value"] as? String
            else { return nil }
            self.alg = alg
            self.keyId = keyId
            self.value = value
        }

        public var json: [String: Any] {
            ["alg": alg, "keyId": keyId, "value": value]
        }
    }

    public enum AttributionStatus: String, Sendable, Equatable {
        case unsigned
        case unverified
        case verified
        case invalid
    }

    public struct VerificationResult: Sendable, Equatable {
        public var status: AttributionStatus
        public var reason: String?
        public var creatorId: String?
        public var keyId: String?
        public var claim: String?

        public init(
            status: AttributionStatus,
            reason: String? = nil,
            creatorId: String? = nil,
            keyId: String? = nil,
            claim: String? = nil
        ) {
            self.status = status
            self.reason = reason
            self.creatorId = creatorId
            self.keyId = keyId
            self.claim = claim
        }
    }

    public struct AttributionReport: Sendable, Equatable {
        public var ok: Bool
        public var top: VerificationResult
        public var lineage: [VerificationResult]

        public init(ok: Bool, top: VerificationResult, lineage: [VerificationResult]) {
            self.ok = ok
            self.top = top
            self.lineage = lineage
        }
    }

    /// Sign a recipe's attribution manifest with an Ed25519 private key.
    public static func signRecipeManifest(
        recipeJSON: [String: Any],
        privateKey: Curve25519.Signing.PrivateKey,
        keyId: String
    ) throws -> RecipeSignature {
        let message = try RecipeIntegrity.manifestSigningBytes(RecipeIntegrity.signedManifest(recipeJSON: recipeJSON))
        let signatureBytes = try privateKey.signature(for: message)
        return RecipeSignature(alg: "Ed25519", keyId: keyId, value: RecipeIntegrity.base64urlEncode(signatureBytes))
    }

    /// Verify a manifest's Ed25519 signature against a Creator Directory snapshot.
    public static func verifyManifestSignature(
        manifest: [String: Any],
        signature: RecipeSignature?,
        keyDirectory: [String: CreatorKeyRecord],
        signedAt: Date? = nil
    ) -> VerificationResult {
        let manifestCreatorId = manifest["creatorId"] as? String
        guard let signature else {
            return VerificationResult(status: .unsigned, creatorId: manifestCreatorId)
        }
        guard signature.alg == "Ed25519", !signature.keyId.isEmpty, !signature.value.isEmpty else {
            return VerificationResult(status: .invalid, reason: "malformed signature")
        }
        guard let entry = keyDirectory[signature.keyId] else {
            return VerificationResult(status: .unverified, reason: "unknown key", creatorId: manifestCreatorId, keyId: signature.keyId)
        }
        if let keyCreator = entry.creatorId, let manifestCreatorId, keyCreator != manifestCreatorId {
            return VerificationResult(status: .invalid, reason: "creator mismatch", keyId: signature.keyId)
        }
        if let compromisedSince = entry.compromisedSince {
            guard let signedAt, signedAt < compromisedSince else {
                return VerificationResult(status: .invalid, reason: "key compromised", keyId: signature.keyId)
            }
        }
        if let revokedAt = entry.revokedAt, let signedAt, signedAt >= revokedAt {
            return VerificationResult(status: .invalid, reason: "key revoked", keyId: signature.keyId)
        }
        do {
            let publicKeyData = try RecipeIntegrity.base64urlDecode(entry.publicKey)
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
            let signatureBytes = try RecipeIntegrity.base64urlDecode(signature.value)
            let message = try RecipeIntegrity.manifestSigningBytes(manifest)
            guard publicKey.isValidSignature(signatureBytes, for: message) else {
                return VerificationResult(status: .invalid, reason: "bad signature", keyId: signature.keyId)
            }
        } catch {
            return VerificationResult(status: .invalid, reason: "bad signature", keyId: signature.keyId)
        }
        return VerificationResult(
            status: .verified,
            creatorId: entry.creatorId ?? manifestCreatorId,
            keyId: signature.keyId,
            claim: "signed by registered creator key"
        )
    }

    /// Verify a recipe's top-level signature and every copied ancestor signature in `meta.lineage`.
    /// `signedAt` and `ancestorSignedAt` (by ancestor id) must come from a source the caller trusts, such as Halo's records.
    /// A date inside the recipe is never used: no ancestor's signature covers it, so whoever holds a stolen key could backdate it.
    public static func verifyRecipeAttribution(
        recipeJSON: [String: Any],
        keyDirectory: [String: CreatorKeyRecord],
        signedAt: Date? = nil,
        ancestorSignedAt: [String: Date] = [:]
    ) throws -> AttributionReport {
        let topSig: RecipeSignature?
        if let rawSig = recipeJSON["signature"] {
            topSig = (rawSig as? [String: Any]).flatMap(RecipeSignature.init(json:))
                ?? RecipeSignature(alg: "", keyId: "", value: "")
        } else {
            topSig = nil
        }
        let top = verifyManifestSignature(
            manifest: try RecipeIntegrity.signedManifest(recipeJSON: recipeJSON),
            signature: topSig,
            keyDirectory: keyDirectory,
            signedAt: signedAt
        )
        let meta = recipeJSON["meta"] as? [String: Any]
        let entries = meta?["lineage"] as? [[String: Any]] ?? []
        let lineageResults = entries.map { entry -> VerificationResult in
            let sig: RecipeSignature?
            if let rawSig = entry["signature"] {
                sig = (rawSig as? [String: Any]).flatMap(RecipeSignature.init(json:))
                    ?? RecipeSignature(alg: "", keyId: "", value: "")
            } else {
                sig = nil
            }
            return verifyManifestSignature(
                manifest: RecipeIntegrity.ancestorManifest(entry: entry),
                signature: sig,
                keyDirectory: keyDirectory,
                signedAt: (entry["id"] as? String).flatMap { ancestorSignedAt[$0] }
            )
        }
        let ok = top.status != .invalid && lineageResults.allSatisfy { $0.status != .invalid }
        return AttributionReport(ok: ok, top: top, lineage: lineageResults)
    }

    /// Accept a blocklist update only if it is signed by a pinned Trust & Safety key and newer than `currentRevision`.
    public static func verifyBlocklist(
        blocklistJSON: [String: Any],
        trustedKeys: [String: String],
        currentRevision: Int = 0
    ) -> (ok: Bool, reason: String?) {
        guard let rawSig = blocklistJSON["signature"] as? [String: Any],
              let sig = RecipeSignature(json: rawSig),
              sig.alg == "Ed25519"
        else { return (false, "unsigned") }
        guard let keyBase64 = trustedKeys[sig.keyId] else {
            return (false, "untrusted key")
        }
        do {
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: try RecipeIntegrity.base64urlDecode(keyBase64))
            let signatureBytes = try RecipeIntegrity.base64urlDecode(sig.value)
            let bytes = try RecipeIntegrity.blocklistSigningBytes(blocklistJSON)
            guard publicKey.isValidSignature(signatureBytes, for: bytes) else {
                return (false, "bad signature")
            }
        } catch {
            return (false, "bad signature")
        }
        let revision = (blocklistJSON["revision"] as? Int) ?? (blocklistJSON["revision"] as? NSNumber)?.intValue ?? 0
        guard revision > currentRevision else {
            return (false, "rollback")
        }
        return (true, nil)
    }
}
