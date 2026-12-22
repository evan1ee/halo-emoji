#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

/// A plan colour (D1): sRGB components as written, plus a name for system colours. Portable: the plan never asks a
/// platform to resolve a colour, so every runtime computes the same plan ([ADR-0015](docs/decisions/ADR-0015-platform-independent-core.md)).
///
/// A system colour (`.orange`, `.blue`, …) keeps its name, so each runtime draws its own platform's colour (which can vary
/// with appearance); its components are the iOS 26 light-appearance sRGB values, for plan decisions only
/// (`spec/conformance/apple_color_resolution.json`).
public struct EffectColor: Sendable, Hashable {
    /// The named colours plans use.
    public enum System: String, Sendable, CaseIterable {
        case black, blue, brown, clear, cyan, gray, green, indigo, mint, orange, pink, purple, red, teal, white, yellow
    }

    public var red: Double
    public var green: Double
    public var blue: Double
    public var opacity: Double
    /// Set for a system colour; `nil` for a literal.
    public var system: System?

    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.opacity = opacity
    }

    public init(white: Double, opacity: Double = 1) {
        self.init(red: white, green: white, blue: white, opacity: opacity)
    }

    private init(_ system: System, _ r: Double, _ g: Double, _ b: Double, opacity: Double = 1) {
        self.init(red: r / 255, green: g / 255, blue: b / 255, opacity: opacity)
        self.system = system
    }

    /// This colour with its opacity multiplied by `amount` (as SwiftUI's `opacity(_:)`).
    public func opacity(_ amount: Double) -> EffectColor {
        var copy = self
        copy.opacity *= amount
        return copy
    }

    public static let black = EffectColor(.black, 0, 0, 0)
    public static let blue = EffectColor(.blue, 0, 136, 255)
    public static let brown = EffectColor(.brown, 172, 127, 94)
    public static let clear = EffectColor(.clear, 0, 0, 0, opacity: 0)
    public static let cyan = EffectColor(.cyan, 0, 192, 232)
    public static let gray = EffectColor(.gray, 142, 142, 147)
    public static let green = EffectColor(.green, 52, 199, 89)
    public static let indigo = EffectColor(.indigo, 97, 85, 245)
    public static let mint = EffectColor(.mint, 0, 200, 179)
    public static let orange = EffectColor(.orange, 255, 141, 40)
    public static let pink = EffectColor(.pink, 255, 45, 85)
    public static let purple = EffectColor(.purple, 203, 48, 224)
    public static let red = EffectColor(.red, 255, 56, 60)
    public static let teal = EffectColor(.teal, 0, 195, 208)
    public static let white = EffectColor(.white, 255, 255, 255)
    public static let yellow = EffectColor(.yellow, 255, 204, 0)
}

extension EffectColor {
    /// The system colour with this name.
    public static func named(_ system: System) -> EffectColor? {
        all.first { $0.system == system }
    }

    private static let all: [EffectColor] = [
        black, blue, brown, clear, cyan, gray, green, indigo, mint, orange, pink, purple, red, teal, white, yellow,
    ]
}
