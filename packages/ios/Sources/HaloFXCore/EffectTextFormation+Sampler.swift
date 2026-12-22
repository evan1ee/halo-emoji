#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif

// The glyph sampler: thread-safe, off the main actor. Rasterising is the injected `GlyphRasterizer`'s (ADR-0015).
extension EffectTextFormation {

    /// Rasterizes `message` with `glyphs` into a compact alpha bitmap and returns screen-space points along the glyph strokes.
    package static func samplePoints(message: String, canvasSize: CGSize, shape: Shape, seed: UInt64,
                             intensity: EffectIntensity, density: Double, glyphs: any GlyphRasterizer,
                             anchorY: Double = 0.43) -> [CGPoint] {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let isCompactPreview = canvasSize.height < 360
        let bitmapWidth = 360
        let bitmapHeight = isCompactPreview ? 190 : 240
        let bytesPerRow = bitmapWidth
        guard let pixels = glyphs.rasterize(trimmed, width: bitmapWidth, height: bitmapHeight,
                                            maxLines: isCompactPreview ? 2 : 3),
              pixels.count == bitmapWidth * bitmapHeight
        else { return [] }

        let intensityMultiplier: Double = switch intensity {
        case .subtle: 0.80
        case .normal: 1.0
        case .epic: 1.20
        }
        let baseCap: Int = switch shape {
        case .balloon: 320
        case .butterfly, .wing: 240
        case .heart, .petal, .leaf, .bubble, .wisp, .coin: 460
        case .confetti, .crystal: 520
        default: 640
        }
        let cap = max(60, Int(Double(baseCap) * intensityMultiplier * max(0.45, min(1, density))))

        // Count lit pixels first, then pick a uniform grid stride so every letter is evenly traced without bald spots.
        var litCount = 0
        for value in pixels where value > 130 { litCount += 1 }
        guard litCount > 0 else { return [] }

        let minStride: Int = shape == .balloon
            ? 4
            : [.heart, .petal, .leaf, .butterfly, .wing, .wisp].contains(shape) ? 3 : 2
        let idealStride = Int(ceil(sqrt(Double(litCount) / Double(cap))))
        let step = max(minStride, idealStride)

        let scale = min(Double(canvasSize.width) * 0.92 / Double(bitmapWidth),
                        Double(canvasSize.height) * (isCompactPreview ? 0.74 : 0.46) / Double(bitmapHeight))
        let offsetX = (Double(canvasSize.width) - Double(bitmapWidth) * scale) * 0.5
        let clampedAnchor = min(0.82, max(0.18, anchorY))
        let effectiveAnchor = isCompactPreview ? (abs(anchorY - 0.43) < 0.001 ? 0.44 : clampedAnchor) : clampedAnchor
        let rawOffsetY = Double(canvasSize.height) * effectiveAnchor - Double(bitmapHeight) * scale * 0.5
        let maxOffsetY = max(0, Double(canvasSize.height) - Double(bitmapHeight) * scale)
        let offsetY = min(maxOffsetY, max(0, rawOffsetY))

        var points: [CGPoint] = []
        points.reserveCapacity(min(litCount, cap * 2))
        for row in stride(from: 0, to: bitmapHeight, by: step) {
            let rowOffset = row * bytesPerRow
            for col in stride(from: 0, to: bitmapWidth, by: step) {
                if pixels[rowOffset + col] > 130 {
                    points.append(CGPoint(x: offsetX + Double(col) * scale, y: offsetY + Double(row) * scale))
                }
            }
        }

        if points.count > cap {
            var rng = SplitMix(seed: seed)
            for index in stride(from: points.count - 1, through: 1, by: -1) {
                let swap = Int(rng.next() % UInt64(index + 1))
                points.swapAt(index, swap)
            }
            points.removeSubrange(cap..<points.count)
        }
        return points
    }
}
