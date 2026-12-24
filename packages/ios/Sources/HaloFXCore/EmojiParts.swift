#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// A place on an emoji's own artwork (`emoji.parts`, registry revision 29, ADR-0047). Left and right are the reader's, on the glyph as
/// the font draws it: a mirrored character's `eyeLeft` is on the right.
package enum EmojiPart: String, CaseIterable, Sendable, Equatable {
    case eyes, eyeLeft, eyeRight, mouth, top, feet, left, right, middle
}

/// Where an emoji has its features, in its square (0, 0 top left … 1, 1 bottom right). Measured on Apple Color Emoji, so another
/// emoji font is only roughly right.
package struct EmojiLandmarks: Sendable, Equatable {
    package var eyeLeft, eyeRight, mouth: SIMD2<Double>
    /// The edges of the artwork.
    package var left, top, right, bottom: Double

    package func point(_ part: EmojiPart) -> SIMD2<Double> {
        switch part {
        case .eyes: (eyeLeft + eyeRight) / 2
        case .eyeLeft: eyeLeft
        case .eyeRight: eyeRight
        case .mouth: mouth
        case .top: SIMD2((left + right) / 2, top)
        case .feet: SIMD2((left + right) / 2, bottom)
        case .left: SIMD2(left, (top + bottom) / 2)
        case .right: SIMD2(right, (top + bottom) / 2)
        case .middle: SIMD2(left + right, top + bottom) / 2
        }
    }

    /// The emoji's own, whatever its skin tone. One that is not in the table has the common outline; one without a face in it has an
    /// average face's features, fitted to its outline.
    package static func of(_ emoji: String) -> Self {
        let name = Self.name(emoji), o = outlines[name] ?? [13, 10, 88, 86]
        func at(_ x: Double, _ y: Double) -> SIMD2<Double> { SIMD2(x, y) / 100 }
        func within(_ x: Double, _ y: Double) -> SIMD2<Double> { at(o[0] + (o[2] - o[0]) * x, o[1] + (o[3] - o[1]) * y) }
        let f = faces[name]
        return Self(eyeLeft: f.map { at($0[0], $0[1]) } ?? within(0.36, 0.41), eyeRight: f.map { at($0[2], $0[3]) } ?? within(0.64, 0.41),
                    mouth: f.map { at($0[4], $0[5]) } ?? within(0.5, 0.7),
                    left: o[0] / 100, top: o[1] / 100, right: o[2] / 100, bottom: o[3] / 100)
    }

    private static let faces = table(faceRows), outlines = table(outlineRows)

    /// Rows of `numbers|emoji emoji …`.
    private static func table(_ rows: String) -> [String: [Double]] {
        var out: [String: [Double]] = [:]
        for row in rows.split(separator: "\n") {
            let halves = row.split(separator: "|", maxSplits: 1)
            guard halves.count == 2 else { continue }
            let numbers = halves[0].split(separator: " ").compactMap { Double(String($0)) }
            for emoji in halves[1].split(separator: " ") { out[name(String(emoji))] = numbers }
        }
        return out
    }

    /// Without skin tones and variation selectors.
    private static func name(_ emoji: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in emoji.unicodeScalars where scalar.value != 0xFE0F && !(0x1F3FB...0x1F3FF).contains(scalar.value) { out.append(scalar) }
        return String(out)
    }
}

extension CharacterFlex {
    /// Where a point of the unbent glyph has gone, in its square: `unflexed` in EffectCompositor.metal, the other way round.
    package func moved(_ p: SIMD2<Double>) -> SIMD2<Double> {
        let x = (p.x - 0.5) * width(at: p.y), up = Self.foot - p.y, turn = curl * up
        guard abs(curl) > 0.002 else { return SIMD2(0.5 + x, p.y) }
        return SIMD2(0.5 + (1 - cos(turn)) / curl + x * cos(turn), Self.foot - sin(turn) / curl + x * sin(turn))
    }
}

extension CharacterPose {
    /// A character of scale 1 on the 390-point design stage, in points: the side of its glyph's square.
    package static let designSide = 96.0

    package static func side(on size: CGSize) -> Double { designSide * min(size.width, size.height) / EffectLimits.designWidth }

    /// From where the pose puts the character (its anchor) to a part of its artwork, in stage points: turned, scaled, sheared and bent
    /// as the glyph is.
    package func reach(to part: EmojiPart, on size: CGSize) -> SIMD2<Double> {
        var at = EmojiLandmarks.of(emoji).point(part)
        if let blendFrom, blend < 1 { at = EmojiLandmarks.of(blendFrom).point(part) * (1 - blend) + at * blend }
        at = flex.moved(at) - SIMD2(0.5, 0.5)
        at = SIMD2(at.x + look.skewX * at.y, at.y + look.skewY * at.x) + SIMD2(0.5 - anchorX, 0.5 - anchorY)
        at *= SIMD2(scaleX * (flipX ? -1 : 1), scaleY) * Self.side(on: size)
        let c = cos(rotation), s = sin(rotation)
        return SIMD2(at.x * c - at.y * s, at.x * s + at.y * c)
    }
}
