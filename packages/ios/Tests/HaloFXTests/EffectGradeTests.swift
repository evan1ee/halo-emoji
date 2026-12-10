#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFXCore
@testable import HaloFXVisual

/// Capability C7, `pass.grade`: each pixel keeps its luminance and moves toward the tint's hue by `strength`.
@Suite("Colour grade pass")
@MainActor
struct EffectGradeTests {
    static func pass(tint: SIMD4<Float>, strength: Double) -> EffectPass {
        var pass = EffectPass(kind: .grade, center: .zero, radius: .constant(0), strength: .constant(strength), start: 0, end: 10)
        pass.colorA = tint
        return pass
    }

    /// The 8×8 rendering of `color` through `pass`, as one premultiplied RGBA pixel (0…255).
    static func render(_ color: Color, through pass: EffectPass) async throws -> SIMD4<Double> {
        await EffectShaders.precompile([pass], size: CGSize(width: 8, height: 8))
        let view = EffectPassLayer(passes: [pass], time: 1, size: CGSize(width: 8, height: 8)) { Rectangle().fill(color) }
            .frame(width: 8, height: 8)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        var bytes = [UInt8](repeating: 0, count: 8 * 8 * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(data: raw.baseAddress, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                                 space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        let i = (4 * 8 + 4) * 4
        return SIMD4(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2]), Double(bytes[i + 3]))
    }

    static func luma(_ p: SIMD4<Double>) -> Double { 0.2126 * p.x + 0.7152 * p.y + 0.0722 * p.z }

    @Test("a white grade at full strength drains colour to grey and keeps the luminance")
    func drain() async throws {
        let orange = Color(red: 0.95, green: 0.45, blue: 0.1)
        let before = try await Self.render(orange, through: Self.pass(tint: [1, 1, 1, 1], strength: 0))
        let after = try await Self.render(orange, through: Self.pass(tint: [1, 1, 1, 1], strength: 1))
        #expect(abs(after.x - after.y) <= 2 && abs(after.y - after.z) <= 2, "grey: \(after)")
        #expect(abs(Self.luma(after) - Self.luma(before)) <= 3, "luminance kept: \(before) → \(after)")
        #expect(after.w == 255)
    }

    @Test("a blue grade at half strength cools the picture and keeps the luminance")
    func cool() async throws {
        let orange = Color(red: 0.95, green: 0.45, blue: 0.1)
        let before = try await Self.render(orange, through: Self.pass(tint: [0.3, 0.5, 1, 1], strength: 0))
        let after = try await Self.render(orange, through: Self.pass(tint: [0.3, 0.5, 1, 1], strength: 0.5))
        #expect(after.z > before.z + 20 && after.x < before.x - 20, "cooler: \(before) → \(after)")
        #expect(abs(Self.luma(after) - Self.luma(before)) <= 4, "luminance kept: \(before) → \(after)")
    }
}
#endif
