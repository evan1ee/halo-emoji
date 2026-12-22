// Experiment: what the core needs from full Foundation, rebuilt for WebAssembly so the build links only
// FoundationEssentials (no ICU). Geometry is Double, as on iOS; Foundation's wasm32 CGFloat is 32 bits.
#if os(WASI)
import FoundationEssentials

public typealias CGFloat = Double

public struct CGPoint: Equatable, Hashable, Sendable {
    public var x: Double, y: Double
    public init() { x = 0; y = 0 }
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public init(x: Int, y: Int) { self.x = Double(x); self.y = Double(y) }
    public static let zero = CGPoint()
}

public struct CGSize: Equatable, Hashable, Sendable {
    public var width: Double, height: Double
    public init() { width = 0; height = 0 }
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    public init(width: Int, height: Int) { self.width = Double(width); self.height = Double(height) }
    public static let zero = CGSize()
}

/// Only what the drawing module asks of a rectangle; widths and heights are never negative there.
public struct CGRect: Equatable, Hashable, Sendable {
    public var origin: CGPoint, size: CGSize
    public init(x: Double, y: Double, width: Double, height: Double) {
        origin = CGPoint(x: x, y: y); size = CGSize(width: width, height: height)
    }
    public var width: Double { size.width }
    public var height: Double { size.height }
    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public func insetBy(dx: Double, dy: Double) -> CGRect {
        CGRect(x: minX + dx, y: minY + dy, width: width - 2 * dx, height: height - 2 * dy)
    }
    public func offsetBy(dx: Double, dy: Double) -> CGRect { CGRect(x: minX + dx, y: minY + dy, width: width, height: height) }
}

public struct CGVector: Equatable, Hashable, Sendable {
    public var dx: Double, dy: Double
    public init() { dx = 0; dy = 0 }
    public init(dx: Double, dy: Double) { self.dx = dx; self.dy = dy }
    public static let zero = CGVector()
}

public protocol NSNumber {
    var doubleValue: Double { get }
    var intValue: Int { get }
}
extension Int: NSNumber { public var doubleValue: Double { Double(self) }; public var intValue: Int { self } }
extension UInt32: NSNumber { public var doubleValue: Double { Double(self) }; public var intValue: Int { Int(truncatingIfNeeded: self) } }
extension UInt64: NSNumber { public var doubleValue: Double { Double(self) }; public var intValue: Int { Int(truncatingIfNeeded: self) } }
extension Double: NSNumber { public var doubleValue: Double { self }; public var intValue: Int { Int(exactly: rounded(.towardZero)) ?? 0 } }

extension String {
    /// Diagnostics only: substitutes each `%.1f` in turn.
    public init(format: String, _ values: Double...) {
        var out = format
        for v in values {
            guard let slot = out.firstRange(of: "%.1f") else { break }
            out.replaceSubrange(slot, with: String((v * 10).rounded() / 10))
        }
        self = out
    }
}

public struct NSNull: Sendable { public init() {} }

public enum CharacterSet { case whitespaces, whitespacesAndNewlines }

extension StringProtocol {
    public func trimmingCharacters(in set: CharacterSet) -> String {
        let drop: (Character) -> Bool = { $0.isWhitespace && (set == .whitespacesAndNewlines || !$0.isNewline) }
        return String(String(self.drop(while: drop)).reversed().drop(while: drop).reversed())
    }
}

/// Resources are files in a preopened `/res` directory: SwiftPM's generated accessor would import full Foundation.
public struct Bundle: Sendable {
    public static let module = Bundle()
    public func url(forResource name: String, withExtension ext: String, subdirectory: String? = nil) -> URL? {
        let url = URL(fileURLWithPath: "/res/" + (subdirectory.map { $0 + "/" } ?? "") + name + "." + ext)
        return (try? Data(contentsOf: url)) == nil ? nil : url
    }
}

public enum JSONSerialization {
    public struct Options: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let sortedKeys = Options(rawValue: 1)
        public static let withoutEscapingSlashes = Options(rawValue: 2)
        public static let fragmentsAllowed = Options(rawValue: 4)
    }

    public struct Failure: Error {}

    public static func jsonObject(with data: Data) throws -> Any {
        var parser = Parser(bytes: Array(data))
        let value = try parser.value(depth: 0)
        parser.space()
        guard parser.at == parser.bytes.count else { throw Failure() }
        return value
    }

    public static func isValidJSONObject(_ value: Any) -> Bool { value is [Any] || value is [String: Any] }

    public static func data(withJSONObject value: Any, options: Options = []) throws -> Data {
        var out = ""
        try write(value, into: &out)
        return Data(out.utf8)
    }

    private static func write(_ value: Any, into out: inout String) throws {
        switch value {
        case let v as Bool: out += v ? "true" : "false"
        case let v as Int: out += String(v)
        case let v as UInt32: out += String(v)
        case let v as UInt64: out += String(v)
        case let v as Double:
            guard v.isFinite else { throw Failure() }
            out += v == v.rounded() && abs(v) < 1e15 ? String(Int64(v)) : String(v)
        case let v as String: quote(v, into: &out)
        case is NSNull: out += "null"
        case let v as [String: Any]:
            out += "{"
            for (i, key) in v.keys.sorted().enumerated() {
                if i > 0 { out += "," }
                quote(key, into: &out); out += ":"
                try write(v[key]!, into: &out)
            }
            out += "}"
        case let v as [Any]:
            out += "["
            for (i, item) in v.enumerated() {
                if i > 0 { out += "," }
                try write(item, into: &out)
            }
            out += "]"
        default: throw Failure()
        }
    }

    private static func quote(_ s: String, into out: inout String) {
        out += "\""
        for c in s.unicodeScalars {
            if c == "\"" || c == "\\" { out += "\\"; out.unicodeScalars.append(c) }
            else if c.value < 0x20 { let h = String(c.value, radix: 16); out += "\\u" + String(repeating: "0", count: 4 - h.count) + h }
            else { out.unicodeScalars.append(c) }
        }
        out += "\""
    }

    private struct Parser {
        let bytes: [UInt8]
        var at = 0

        mutating func space() { while at < bytes.count, [32, 9, 10, 13].contains(bytes[at]) { at += 1 } }

        mutating func eat(_ c: Character) -> Bool {
            space()
            guard at < bytes.count, bytes[at] == c.asciiValue else { return false }
            at += 1
            return true
        }

        mutating func literal(_ word: String) throws {
            guard bytes[at...].starts(with: word.utf8) else { throw Failure() }
            at += word.utf8.count
        }

        mutating func value(depth: Int) throws -> Any {
            space()
            guard depth < 128, at < bytes.count else { throw Failure() }
            switch bytes[at] {
            case UInt8(ascii: "{"):
                at += 1
                var object: [String: Any] = [:]
                if eat("}") { return object }
                repeat {
                    let key = try string()
                    guard eat(":") else { throw Failure() }
                    object[key] = try value(depth: depth + 1)
                } while eat(",")
                guard eat("}") else { throw Failure() }
                return object
            case UInt8(ascii: "["):
                at += 1
                var array: [Any] = []
                if eat("]") { return array }
                repeat { array.append(try value(depth: depth + 1)) } while eat(",")
                guard eat("]") else { throw Failure() }
                return array
            case UInt8(ascii: "\""): return try string()
            case UInt8(ascii: "t"): try literal("true"); return true
            case UInt8(ascii: "f"): try literal("false"); return false
            case UInt8(ascii: "n"): try literal("null"); return NSNull()
            default:
                let start = at
                while at < bytes.count, "+-.eE0123456789".utf8.contains(bytes[at]) { at += 1 }
                let text = String(decoding: bytes[start..<at], as: UTF8.self)
                if let i = Int(text) { return i }
                guard let d = Double(text), d.isFinite else { throw Failure() }
                return d
            }
        }

        mutating func hex4() throws -> UInt32 {
            guard at + 4 <= bytes.count, let v = UInt32(String(decoding: bytes[at..<at + 4], as: UTF8.self), radix: 16) else { throw Failure() }
            at += 4
            return v
        }

        mutating func string() throws -> String {
            guard eat("\"") else { throw Failure() }
            var out: [UInt8] = []
            while at < bytes.count {
                let c = bytes[at]; at += 1
                if c == UInt8(ascii: "\"") { return String(decoding: out, as: UTF8.self) }
                if c != UInt8(ascii: "\\") { out.append(c); continue }
                guard at < bytes.count else { break }
                let e = bytes[at]; at += 1
                switch e {
                case UInt8(ascii: "n"): out.append(10)
                case UInt8(ascii: "t"): out.append(9)
                case UInt8(ascii: "r"): out.append(13)
                case UInt8(ascii: "b"): out.append(8)
                case UInt8(ascii: "f"): out.append(12)
                case UInt8(ascii: "u"):
                    var code = try hex4()
                    if code >= 0xD800, code < 0xDC00 {
                        try literal("\\u")
                        code = 0x10000 + ((code - 0xD800) << 10) + (try hex4() &- 0xDC00)
                    }
                    guard let scalar = Unicode.Scalar(code) else { throw Failure() }
                    out.append(contentsOf: String(Character(scalar)).utf8)
                default: out.append(e)
                }
            }
            throw Failure()
        }
    }
}
#endif
