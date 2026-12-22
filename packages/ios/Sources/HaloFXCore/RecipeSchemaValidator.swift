#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// Structural validation of a schema 5 Halo Emoji recipe against the embedded JSON Schema (`Resources/recipe.v5.schema.json`,
/// a copy of `spec/recipe/v5/recipe.schema.json` that `npm run check` keeps identical). It implements the draft 2020-12
/// keywords that schema uses (type as string or array, $ref, properties, additionalProperties, required, minProperties,
/// maxProperties, items, prefixItems, minItems, maxItems, uniqueItems, enum, const, pattern, minimum, maximum,
/// exclusiveMinimum, exclusiveMaximum, minLength, maxLength, oneOf, propertyNames), so a runtime refuses exactly what
/// the reference validator (`tools/spec-check`, Ajv) refuses. Rule V2 ([RECIPE_VALIDATION](docs/recipes/RECIPE_VALIDATION.md)).
/// Values are `JSONSerialization` objects.
package struct RecipeSchemaValidator: @unchecked Sendable {
    package struct Problem: Sendable, Equatable, CustomStringConvertible {
        /// JSON Pointer to the offending value.
        package let path: String
        package let message: String
        package var description: String { "\(path.isEmpty ? "/" : path): \(message)" }
    }

    let root: [String: Any]
    let defs: [String: Any]

    package init(schema: [String: Any]) {
        root = schema
        defs = schema["$defs"] as? [String: Any] ?? [:]
    }

    /// The embedded schema 5 (Halo Emoji) validator.
    package static let v5: RecipeSchemaValidator = loadEmbedded(resource: "recipe.v5.schema")

    private static func loadEmbedded(resource: String) -> RecipeSchemaValidator {
        guard let url = Bundle.module.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let schema = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            // A missing schema refuses every recipe rather than accepting unchecked ones.
            return RecipeSchemaValidator(schema: ["not": [:] as [String: Any]])
        }
        return RecipeSchemaValidator(schema: schema)
    }

    /// Every structural problem in `value` (empty when it is valid).
    package func problems(_ value: Any) -> [Problem] {
        var out: [Problem] = []
        check(value, against: root, at: "", into: &out)
        return out
    }

    private func resolve(_ schema: [String: Any]) -> [String: Any] {
        guard let ref = schema["$ref"] as? String, ref.hasPrefix("#/$defs/") else { return schema }
        // A JSON Pointer into `$defs`, which may go deeper than a definition's name. One that leads nowhere refuses the value.
        let target = ref.dropFirst("#/$defs/".count).split(separator: "/").reduce(defs as Any?) { ($0 as? [String: Any])?[String($1)] }
        guard let found = target as? [String: Any] else { return ["not": [:] as [String: Any]] }
        var resolved = resolve(found)
        for (key, value) in schema where key != "$ref" { resolved[key] = value }
        return resolved
    }

    private func check(_ value: Any, against raw: [String: Any], at path: String, into out: inout [Problem]) {
        let schema = resolve(raw)
        if schema["not"] != nil { out.append(.init(path: path, message: "the recipe schema is unavailable")); return }
        if let type = schema["type"] as? String {
            if !Self.matches(value, type: type) {
                out.append(.init(path: path, message: "must be \(type)"))
                return
            }
        } else if let types = schema["type"] as? [String], !types.contains(where: { Self.matches(value, type: $0) }) {
            out.append(.init(path: path, message: "must be one of \(types.joined(separator: ", "))"))
            return
        }
        if let constant = schema["const"], !Self.equal(value, constant) {
            out.append(.init(path: path, message: "must be \(constant)"))
        }
        if let options = schema["enum"] as? [Any], !options.contains(where: { Self.equal(value, $0) }) {
            out.append(.init(path: path, message: "must be one of \(options.map { "\($0)" }.joined(separator: ", "))"))
        }
        if let branches = schema["oneOf"] as? [[String: Any]] {
            var passing = 0
            var firstFailure: [Problem] = []
            for branch in branches {
                var found: [Problem] = []
                check(value, against: branch, at: path, into: &found)
                if found.isEmpty { passing += 1 } else if firstFailure.isEmpty || found.count < firstFailure.count { firstFailure = found }
            }
            if passing != 1 {
                out.append(.init(path: path, message: passing == 0 ? "matches none of the allowed forms" : "matches more than one form"))
                if passing == 0 { out += firstFailure }
            }
        }
        if let number = Self.number(value) {
            if let minimum = (schema["minimum"] as? NSNumber)?.doubleValue, number < minimum {
                out.append(.init(path: path, message: "must be ≥ \(minimum)"))
            }
            if let maximum = (schema["maximum"] as? NSNumber)?.doubleValue, number > maximum {
                out.append(.init(path: path, message: "must be ≤ \(maximum)"))
            }
            if let bound = (schema["exclusiveMinimum"] as? NSNumber)?.doubleValue, number <= bound {
                out.append(.init(path: path, message: "must be > \(bound)"))
            }
            if let bound = (schema["exclusiveMaximum"] as? NSNumber)?.doubleValue, number >= bound {
                out.append(.init(path: path, message: "must be < \(bound)"))
            }
        }
        if let text = value as? String {
            let length = text.count
            if let min = schema["minLength"] as? Int, length < min { out.append(.init(path: path, message: "is shorter than \(min)")) }
            if let max = schema["maxLength"] as? Int, length > max { out.append(.init(path: path, message: "is longer than \(max)")) }
            if let pattern = schema["pattern"] as? String, !Self.matches(text, pattern: pattern) {
                out.append(.init(path: path, message: "must match \(pattern)"))
            }
        }
        if let array = value as? [Any] {
            if let min = schema["minItems"] as? Int, array.count < min { out.append(.init(path: path, message: "needs at least \(min) items")) }
            if let max = schema["maxItems"] as? Int, array.count > max { out.append(.init(path: path, message: "has more than \(max) items")) }
            if schema["uniqueItems"] as? Bool == true {
                for (i, item) in array.enumerated() where array[..<i].contains(where: { Self.equal($0, item) }) {
                    out.append(.init(path: "\(path)/\(i)", message: "repeats an earlier item"))
                }
            }
            let prefix = schema["prefixItems"] as? [[String: Any]] ?? []
            for (i, item) in array.enumerated() {
                if i < prefix.count { check(item, against: prefix[i], at: "\(path)/\(i)", into: &out) }
                else if let items = schema["items"] as? [String: Any] { check(item, against: items, at: "\(path)/\(i)", into: &out) }
            }
        }
        if let object = value as? [String: Any] {
            if let min = schema["minProperties"] as? Int, object.count < min {
                out.append(.init(path: path, message: "needs at least \(min) properties"))
            }
            if let max = schema["maxProperties"] as? Int, object.count > max {
                out.append(.init(path: path, message: "has more than \(max) properties"))
            }
            let properties = schema["properties"] as? [String: Any] ?? [:]
            for key in schema["required"] as? [String] ?? [] where object[key] == nil {
                out.append(.init(path: "\(path)/\(key)", message: "is required"))
            }
            for key in object.keys.sorted() {
                let child = "\(path)/\(key)"
                if let names = schema["propertyNames"] as? [String: Any] { check(key, against: names, at: child, into: &out) }
                if let sub = properties[key] as? [String: Any] {
                    check(object[key]!, against: sub, at: child, into: &out)
                } else if let additional = schema["additionalProperties"] {
                    if Self.isBool(additional), (additional as? Bool) == false {
                        out.append(.init(path: child, message: "is not allowed here"))
                    } else if let sub = additional as? [String: Any] {
                        check(object[key]!, against: sub, at: child, into: &out)
                    }
                }
            }
        }
    }

    // MARK: JSON value helpers (Foundation represents booleans as NSNumber on Apple platforms).

    static func isBool(_ value: Any) -> Bool {
        #if os(WASI)
        return value is Bool
        #elseif canImport(Darwin)
        if let number = value as? NSNumber { return CFGetTypeID(number) == CFBooleanGetTypeID() }
        return false
        #else
        // swift-corelibs-foundation: `1 is Bool` is true for any NSNumber 0 or 1; a JSON boolean is the one with `objCType` "c".
        if let number = value as? NSNumber { return String(cString: number.objCType) == "c" }
        return value is Bool
        #endif
    }

    static func number(_ value: Any) -> Double? {
        if isBool(value) { return nil }
        if let n = value as? NSNumber { return n.doubleValue }
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        return nil
    }

    static func matches(_ value: Any, type: String) -> Bool {
        switch type {
        case "object": value is [String: Any]
        case "array": value is [Any]
        case "string": value is String
        case "boolean": isBool(value)
        case "number": number(value) != nil
        case "integer": number(value).map { $0.rounded() == $0 } ?? false
        case "null": value is NSNull
        default: true
        }
    }

    static func equal(_ a: Any, _ b: Any) -> Bool {
        if isBool(a) || isBool(b) { return isBool(a) && isBool(b) && (a as? Bool) == (b as? Bool) }
        if let x = number(a), let y = number(b) { return x == y }
        if let x = a as? String, let y = b as? String { return x == y }
        if let x = a as? [Any], let y = b as? [Any] { return x.count == y.count && zip(x, y).allSatisfy { equal($0, $1) } }
        if let x = a as? [String: Any], let y = b as? [String: Any] {
            return Set(x.keys) == Set(y.keys) && x.allSatisfy { key, value in y[key].map { equal(value, $0) } ?? false }
        }
        return a is NSNull && b is NSNull
    }

    #if os(WASI)
    static func matches(_ text: String, pattern: String) -> Bool {
        guard let regex = try? Regex(pattern) else { return false }
        return text.firstMatch(of: regex) != nil
    }
    #else
    nonisolated(unsafe) private static var patterns: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func matches(_ text: String, pattern: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let regex: NSRegularExpression
        if let cached = patterns[pattern] { regex = cached } else {
            guard let made = try? NSRegularExpression(pattern: pattern) else { return false }
            patterns[pattern] = made
            regex = made
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }
    #endif
}
