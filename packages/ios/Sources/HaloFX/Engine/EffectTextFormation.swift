import CoreGraphics
import CoreText
import Foundation
import SwiftUI

/// Style A — Pure Element Formation for optional effect messages (`EFFECTS_ENGINE §5`).
///
/// Rasterizes the sender's message off the main thread using CoreText + CoreGraphics (supporting Latin, CJK, and multi-line
/// text) and places closed-form animated particles made of the chosen effect's own native elements onto the sampled letter
/// coordinates: burst/swarm into shape → hold & shimmer → disperse with effect-specific physics.
///
/// Only runs when `message` is non-empty; effects without a message stay 100% untouched.
enum EffectTextFormation {
    enum Shape: Sendable, CaseIterable {
        case spark
        case firefly
        case balloon
        case confetti
        case heart
        case petal
        case leaf
        case flake
        case star
        case bubble
        case butterfly
        case drop
        case crystal
        case pixel
        case ember
        case wisp
        case coin
        case wing
    }

    enum Spawn: Sendable, CaseIterable {
        case burst
        case bottom
        case corners
        case swirl
        case windLeft
        case top
        case random
        case fountain
        case sidesMeet
        case vortexIn
        case beamDown
        case matrixDrop
        case edgeFreeze
        case popIn
    }

    enum Hold: Sendable, CaseIterable {
        case gentleBob
        case heartbeat
        case shimmer
        case wave
        case heatRise
        case freezeLock
        case glitchJitter
        case vortexHum
    }

    enum Disperse: Sendable, CaseIterable {
        case gravity
        case floatUp
        case windRight
        case flutterDown
        case crackle
        case wander
        case implode
        case shatter
        case steamDissipate
        case waveWash
        case glitchOut
        case popBurst
        case emberAscend
    }

    struct Profile: Sendable {
        let shape: Shape
        let spawn: Spawn
        let hold: Hold
        let disperse: Disperse
        let additive: Bool
        let colors: [Color]
        let minBackdrop: Double
        let backdropColor: Color
    }

    struct Result: Sendable {
        let particles: [EffectScript.TextParticle]
        let additive: Bool
        let minBackdrop: Double
        let backdropColor: Color
    }

    /// Builds element-formed text particles for `message` using `effect`'s visual profile.
    static func build(message: String, effect: String, seed: UInt64, size: CGSize,
                      intensity: EffectPlayer.Intensity, density: Double) -> Result {
        let profile = self.profile(for: effect)
        guard size.width >= 60, size.height >= 60 else {
            return Result(particles: [], additive: profile.additive, minBackdrop: 0, backdropColor: profile.backdropColor)
        }

        let targetPoints = samplePoints(message: message, canvasSize: size, shape: profile.shape,
                                        seed: seed ^ 0x517C_C1B7_2722_0A95, intensity: intensity, density: density)
        guard !targetPoints.isEmpty else {
            return Result(particles: [], additive: profile.additive, minBackdrop: 0, backdropColor: profile.backdropColor)
        }

        var rng = SplitMix(seed: seed ^ 0xA5A5_5A5A_1234_5678)
        func nextUnit() -> Double { Double(rng.next() >> 11) / Double(1 << 53) }
        func range(_ low: Double, _ high: Double) -> Double { low + (high - low) * nextUnit() }

        let width = Double(size.width)
        let height = Double(size.height)
        let scale = min(width / 390, height / 760)
        let sizeScale = max(0.55, min(1.15, scale))

        let minX = targetPoints.map { Double($0.x) }.min() ?? 0
        let maxX = targetPoints.map { Double($0.x) }.max() ?? width
        let minY = targetPoints.map { Double($0.y) }.min() ?? 0
        let maxY = targetPoints.map { Double($0.y) }.max() ?? height
        let spanX = max(1, maxX - minX)
        let textCenter = CGPoint(x: (minX + maxX) * 0.5, y: (minY + maxY) * 0.5)

        // Fit comfortably inside EffectPlayer.maximumDuration (5.0 s).
        let assembleDuration: Double = switch profile.spawn {
        case .burst: 0.72
        case .popIn: 0.52
        case .vortexIn, .sidesMeet: 0.88
        default: 0.82
        }
        let holdEnd: Double = 3.35
        let disperseDuration: Double = 1.25
        let totalLife: Double = holdEnd + disperseDuration

        let burstCenters: [CGPoint] = [
            CGPoint(x: width * 0.28, y: height * 0.44),
            CGPoint(x: width * 0.50, y: height * 0.42),
            CGPoint(x: width * 0.72, y: height * 0.45),
        ]

        var particles: [EffectScript.TextParticle] = []
        particles.reserveCapacity(targetPoints.count)

        for point in targetPoints {
            let color = profile.colors[Int(rng.next() % UInt64(profile.colors.count))]
            let origin: CGPoint
            switch profile.spawn {
            case .burst:
                let bucket = min(2, max(0, Int(((Double(point.x) - minX) / spanX) * 3)))
                let center = burstCenters[bucket]
                origin = CGPoint(x: Double(center.x) + range(-18, 18), y: Double(center.y) + range(-18, 18))
            case .bottom:
                origin = CGPoint(x: Double(point.x) + range(-90, 90), y: height + range(24, 150))
            case .corners:
                let fromLeft = nextUnit() < 0.5
                origin = CGPoint(x: fromLeft ? 16 : width - 16, y: height - 20)
            case .swirl:
                let angle = range(0, .pi * 2)
                let radius = max(width, height) * 0.55 + range(0, 90)
                origin = CGPoint(x: width * 0.5 + cos(angle) * radius, y: height * 0.45 + sin(angle) * radius)
            case .windLeft:
                origin = CGPoint(x: -range(30, 140), y: Double(point.y) + range(-120, 120))
            case .top:
                origin = CGPoint(x: Double(point.x) + range(-100, 100), y: -range(24, 150))
            case .random:
                origin = CGPoint(x: range(0, width), y: range(0, height))
            case .fountain:
                origin = CGPoint(x: width * 0.5 + range(-28, 28), y: height + range(12, 64))
            case .sidesMeet:
                let fromLeft = Double(point.x) < Double(textCenter.x)
                origin = CGPoint(x: fromLeft ? -range(28, 120) : width + range(28, 120),
                                 y: Double(point.y) + range(-36, 36))
            case .vortexIn:
                let angle = atan2(Double(point.y) - Double(textCenter.y), Double(point.x) - Double(textCenter.x))
                let radius = max(width, height) * 0.52 + range(20, 110)
                origin = CGPoint(x: Double(textCenter.x) + cos(angle) * radius,
                                 y: Double(textCenter.y) + sin(angle) * radius)
            case .beamDown:
                origin = CGPoint(x: width * 0.5 + range(-26, 26), y: -range(24, 130))
            case .matrixDrop:
                let col = floor(Double(point.x) / 14) * 14 + 7
                origin = CGPoint(x: col, y: -range(20, 170))
            case .edgeFreeze:
                let dLeft = Double(point.x), dRight = width - Double(point.x)
                let dTop = Double(point.y), dBottom = height - Double(point.y)
                let m = min(min(dLeft, dRight), min(dTop, dBottom))
                if m == dLeft {
                    origin = CGPoint(x: -range(16, 60), y: Double(point.y) + range(-28, 28))
                } else if m == dRight {
                    origin = CGPoint(x: width + range(16, 60), y: Double(point.y) + range(-28, 28))
                } else if m == dTop {
                    origin = CGPoint(x: Double(point.x) + range(-28, 28), y: -range(16, 60))
                } else {
                    origin = CGPoint(x: Double(point.x) + range(-28, 28), y: height + range(16, 60))
                }
            case .popIn:
                origin = CGPoint(x: Double(point.x) + range(-18, 18), y: Double(point.y) + range(-18, 18))
            }

            let delay: Double = switch profile.spawn {
            case .burst: range(0.26, 0.44)
            case .matrixDrop:
                0.04 + ((Double(point.x) - minX) / spanX) * 0.22 + range(0, 0.14)
            case .popIn:
                0.06 + ((Double(point.x) - minX) / spanX) * 0.24 + range(0, 0.08)
            default:
                range(0.06, 0.34)
            }
            let baseSize: Double
            switch profile.shape {
            case .balloon: baseSize = range(5.2, 7.6) * sizeScale
            case .heart: baseSize = range(3.8, 5.8) * sizeScale
            case .petal, .leaf: baseSize = range(3.6, 5.6) * sizeScale
            case .confetti: baseSize = range(3.0, 4.8) * sizeScale
            case .flake: baseSize = range(2.8, 4.4) * sizeScale
            case .star: baseSize = range(3.2, 5.2) * sizeScale
            case .bubble: baseSize = range(3.4, 5.4) * sizeScale
            case .butterfly: baseSize = range(3.8, 5.8) * sizeScale
            case .firefly: baseSize = range(2.0, 3.4) * sizeScale
            case .drop: baseSize = range(1.6, 2.6) * sizeScale
            case .spark: baseSize = range(1.7, 2.9) * sizeScale
            case .crystal: baseSize = range(3.0, 4.8) * sizeScale
            case .pixel: baseSize = range(2.6, 4.0) * sizeScale
            case .ember: baseSize = range(2.0, 3.4) * sizeScale
            case .wisp: baseSize = range(3.2, 5.2) * sizeScale
            case .coin: baseSize = range(3.2, 5.0) * sizeScale
            case .wing: baseSize = range(3.4, 5.4) * sizeScale
            }

            let outDx = Double(point.x) - Double(textCenter.x)
            let outDy = Double(point.y) - Double(textCenter.y)
            let outLen = max(1, hypot(outDx, outDy))
            let disperseVelocity: CGVector
            switch profile.disperse {
            case .gravity:
                disperseVelocity = CGVector(dx: range(-65, 65), dy: range(-80, -15))
            case .floatUp:
                disperseVelocity = CGVector(dx: range(-28, 28), dy: -range(115, 220))
            case .windRight:
                disperseVelocity = CGVector(dx: range(140, 260), dy: range(-45, 45))
            case .flutterDown:
                disperseVelocity = CGVector(dx: range(-60, 60), dy: range(20, 70))
            case .crackle:
                disperseVelocity = CGVector(dx: range(-160, 160), dy: range(-150, 90))
            case .wander:
                let angle = range(0, .pi * 2)
                let speed = range(70, 150)
                disperseVelocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 35)
            case .implode:
                disperseVelocity = .zero
            case .shatter:
                let speed = range(130, 260)
                disperseVelocity = CGVector(dx: (outDx / outLen) * speed + range(-35, 35),
                                            dy: (outDy / outLen) * speed - range(30, 90))
            case .steamDissipate:
                disperseVelocity = CGVector(dx: range(-24, 24), dy: -range(75, 145))
            case .waveWash:
                disperseVelocity = CGVector(dx: range(150, 260), dy: -range(30, 85))
            case .glitchOut:
                let dir: Double = nextUnit() < 0.5 ? -1 : 1
                disperseVelocity = CGVector(dx: dir * range(140, 290), dy: range(-18, 18))
            case .popBurst:
                let speed = range(90, 210)
                disperseVelocity = CGVector(dx: (outDx / outLen) * speed + range(-30, 30),
                                            dy: (outDy / outLen) * speed + range(-30, 30))
            case .emberAscend:
                disperseVelocity = CGVector(dx: range(-36, 36), dy: -range(80, 160))
            }

            let arcHeight: Double = switch profile.spawn {
            case .corners: range(65, 115) * sizeScale
            case .fountain: range(40, 90) * sizeScale
            default: 0
            }

            let jitteredTarget = CGPoint(x: Double(point.x) + range(-0.35, 0.35), y: Double(point.y) + range(-0.35, 0.35))
            let particle = EffectScript.TextParticle(
                shape: profile.shape,
                spawn: profile.spawn,
                hold: profile.hold,
                disperse: profile.disperse,
                color: color,
                origin: origin,
                target: jitteredTarget,
                center: textCenter,
                delay: delay,
                assembleDuration: assembleDuration,
                holdEnd: holdEnd,
                life: max(0.8, totalLife - delay),
                size: baseSize,
                arcHeight: arcHeight,
                phase: range(0, .pi * 2),
                spin: range(-4.5, 4.5),
                twinkleRate: range(9, 20),
                disperseVelocity: disperseVelocity
            )
            particles.append(particle)
        }

        return Result(
            particles: particles,
            additive: profile.additive,
            minBackdrop: profile.minBackdrop,
            backdropColor: profile.backdropColor
        )
    }

    // MARK: - CoreText Glyph Sampler (Thread-Safe, Off-Main-Actor)

    /// Rasterizes `message` into a compact alpha bitmap and returns screen-space points along the glyph strokes.
    static func samplePoints(message: String, canvasSize: CGSize, shape: Shape, seed: UInt64,
                             intensity: EffectPlayer.Intensity, density: Double) -> [CGPoint] {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let isCompactPreview = canvasSize.height < 360
        let bitmapWidth = 360
        let bitmapHeight = isCompactPreview ? 190 : 240
        let bytesPerRow = bitmapWidth
        var pixels = [UInt8](repeating: 0, count: bitmapWidth * bitmapHeight)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.linearGray) ?? Optional(CGColorSpaceCreateDeviceGray()),
              let context = pixels.withUnsafeMutableBytes({ buffer -> CGContext? in
                  guard let base = buffer.baseAddress else { return nil }
                  return CGContext(
                      data: base,
                      width: bitmapWidth,
                      height: bitmapHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.none.rawValue
                  )
              })
        else { return [] }

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: bitmapWidth, height: bitmapHeight))
        context.setAllowsAntialiasing(true)
        context.setShouldSmoothFonts(false)

        let maxTextWidth = Double(bitmapWidth) - 28
        let maxTextHeight = Double(bitmapHeight) - 24
        let charCount = trimmed.count
        var fontSize: Double = charCount <= 5 ? 78 : charCount <= 12 ? 58 : charCount <= 20 ? 46 : 38
        var lines: [CTLine] = []
        var lineHeight: Double = fontSize * 1.24

        while fontSize >= 22 {
            // Regular weight (never bold) + slight positive tracking so letter counters and CJK strokes stay wide open.
            let font = CTFontCreateUIFontForLanguage(.system, CGFloat(fontSize), nil)
                ?? CTFontCreateWithName("Helvetica" as CFString, CGFloat(fontSize), nil)  // l10n:exempt: fallback PostScript font name
            let tracking = NSNumber(value: max(1.8, fontSize * 0.06))
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTKernAttributeName: tracking,
                kCTForegroundColorAttributeName: CGColor(gray: 1, alpha: 1),
            ]
            let attributed = NSAttributedString(string: trimmed, attributes: attrs as [NSAttributedString.Key: Any])
            let wrapped = wrapLines(attributed: attributed, maxWidth: maxTextWidth, maxLines: isCompactPreview ? 2 : 3)
            let widest = wrapped.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0
            lineHeight = fontSize * 1.24
            let totalHeight = Double(wrapped.count) * lineHeight
            lines = wrapped
            if widest <= maxTextWidth, totalHeight <= maxTextHeight {
                break
            }
            fontSize -= 3
        }

        guard !lines.isEmpty else { return [] }

        // CoreGraphics origin is bottom-left; draw line 0 near the top so bitmap row 0 is the top of the text.
        let totalBlockHeight = Double(lines.count) * lineHeight
        let topBaseline = Double(bitmapHeight) * 0.5 + totalBlockHeight * 0.5 - lineHeight * 0.78

        context.textMatrix = .identity
        for (index, line) in lines.enumerated() {
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let x = (Double(bitmapWidth) - lineWidth) * 0.5
            let y = topBaseline - Double(index) * lineHeight
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }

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
        let offsetY = Double(canvasSize.height) * (isCompactPreview ? 0.44 : 0.43) - Double(bitmapHeight) * scale * 0.5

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

    private static func wrapLines(attributed: NSAttributedString, maxWidth: Double, maxLines: Int) -> [CTLine] {
        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        let totalLength = attributed.length
        var start = 0
        var result: [CTLine] = []
        while start < totalLength, result.count < maxLines {
            let count = CTTypesetterSuggestLineBreak(typesetter, start, maxWidth)
            guard count > 0 else { break }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
            result.append(line)
            start += count
        }
        return result
    }

    // MARK: - Per-Effect Element Profiles (All 119 Effects)

    static let defaultProfile = Profile(
        shape: .confetti, spawn: .popIn, hold: .gentleBob, disperse: .flutterDown, additive: false,
        colors: [.init(red: 1, green: 0.38, blue: 0.48), .init(red: 0.98, green: 0.80, blue: 0.12),
                 .init(red: 0.28, green: 0.76, blue: 0.98), .init(red: 0.66, green: 0.54, blue: 0.98)],
        minBackdrop: 0.50, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.11)
    )

    static func profile(for effect: String) -> Profile {
        explicitProfile(for: effect) ?? defaultProfile
    }

    /// A recipe effect borrows the profile of the hand-written effect it names in `text`.
    static func explicitProfile(for effect: String) -> Profile? {
        if let recipe = EffectRecipeBook.recipe(effect) {
            return EffectRecipeBook.recipe(recipe.text) == nil ? handwrittenProfile(for: recipe.text) : nil
        }
        return handwrittenProfile(for: effect)
    }

    private static func handwrittenProfile(for effect: String) -> Profile? {
        switch effect {
        // Fireworks & celestial bursts
        case "fireworks", "comet":
            return Profile(
                shape: .spark, spawn: .burst, hold: .shimmer, disperse: .gravity, additive: true,
                colors: [.init(red: 1, green: 0.82, blue: 0.4), .init(red: 1, green: 0.36, blue: 0.56),
                         .init(red: 0.36, green: 0.88, blue: 0.9), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 1, green: 0.95, blue: 0.69)],
                minBackdrop: 0.62, backdropColor: Color(red: 0.02, green: 0.03, blue: 0.1)
            )
        case "firecrackers":
            return Profile(
                shape: .spark, spawn: .burst, hold: .glitchJitter, disperse: .crackle, additive: true,
                colors: [.init(red: 0.96, green: 0.25, blue: 0.22), .init(red: 0.99, green: 0.52, blue: 0.12),
                         .init(red: 0.98, green: 0.80, blue: 0.08), .init(red: 1, green: 0.94, blue: 0.58)],
                minBackdrop: 0.58, backdropColor: Color(red: 0.10, green: 0.02, blue: 0.02)
            )
        // Festive coins, cash & champagne
        case "red_envelopes":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.92, green: 0.18, blue: 0.18), .init(red: 1, green: 0.82, blue: 0.24),
                         .init(red: 1, green: 0.50, blue: 0.18), .init(red: 1, green: 0.93, blue: 0.58)],
                minBackdrop: 0.54, backdropColor: Color(red: 0.12, green: 0.02, blue: 0.02)
            )
        case "make_it_rain":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.16, green: 0.78, blue: 0.38), .init(red: 0.38, green: 0.90, blue: 0.52),
                         .init(red: 1, green: 0.84, blue: 0.26), .init(red: 0.12, green: 0.64, blue: 0.30)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.03, green: 0.09, blue: 0.05)
            )
        case "golden_rain":
            return Profile(
                shape: .coin, spawn: .matrixDrop, hold: .shimmer, disperse: .gravity, additive: false,
                colors: [.init(red: 1, green: 0.86, blue: 0.34), .init(red: 0.98, green: 0.72, blue: 0.16),
                         .init(red: 1, green: 0.95, blue: 0.68), .white],
                minBackdrop: 0.56, backdropColor: Color(red: 0.08, green: 0.05, blue: 0.02)
            )
        case "champagne", "cheers":
            return Profile(
                shape: .coin, spawn: .fountain, hold: .shimmer, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.86, blue: 0.40), .init(red: 0.98, green: 0.74, blue: 0.20),
                         .init(red: 1, green: 0.95, blue: 0.74), .white],
                minBackdrop: 0.54, backdropColor: Color(red: 0.08, green: 0.05, blue: 0.02)
            )
        case "victory", "first_place", "gold_star", "standing_ovation":
            return Profile(
                shape: .coin, spawn: .corners, hold: .shimmer, disperse: .gravity, additive: false,
                colors: [.init(red: 1, green: 0.84, blue: 0.28), .init(red: 1, green: 0.94, blue: 0.62),
                         .init(red: 0.96, green: 0.66, blue: 0.14), .white],
                minBackdrop: 0.56, backdropColor: Color(red: 0.07, green: 0.05, blue: 0.02)
            )
        // Confetti, party & comic pop
        case "celebration", "graduation_caps":
            return Profile(
                shape: .confetti, spawn: .corners, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 1, green: 0.30, blue: 0.43), .init(red: 0.98, green: 0.80, blue: 0.08),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.20, green: 0.83, blue: 0.60),
                         .init(red: 0.65, green: 0.55, blue: 0.98), .init(red: 0.98, green: 0.57, blue: 0.24)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.11)
            )
        case "birthday_cake":
            return Profile(
                shape: .ember, spawn: .fountain, hold: .heatRise, disperse: .popBurst, additive: true,
                colors: [.init(red: 1, green: 0.85, blue: 0.35), .init(red: 1, green: 0.52, blue: 0.28),
                         .init(red: 1, green: 0.45, blue: 0.68), .init(red: 0.42, green: 0.86, blue: 1)],
                minBackdrop: 0.54, backdropColor: Color(red: 0.08, green: 0.04, blue: 0.12)
            )
        case "popcorn_pop", "pizza_party":
            return Profile(
                shape: .confetti, spawn: .fountain, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.88, blue: 0.36), .init(red: 0.98, green: 0.42, blue: 0.22),
                         .init(red: 1, green: 0.96, blue: 0.76), .init(red: 0.96, green: 0.64, blue: 0.18)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.09, green: 0.05, blue: 0.03)
            )
        case "lol", "silly_honk", "facepalm", "drumroll", "pinata", "chefs_kiss":
            return Profile(
                shape: .confetti, spawn: .popIn, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.36, blue: 0.48), .init(red: 1, green: 0.82, blue: 0.16),
                         .init(red: 0.24, green: 0.78, blue: 0.98), .init(red: 0.68, green: 0.48, blue: 0.98)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.12)
            )
        case "balloons", "baby_arrival":
            return Profile(
                shape: .balloon, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.36, blue: 0.56), .init(red: 1, green: 0.62, blue: 0.11),
                         .init(red: 0.18, green: 0.77, blue: 0.71), .init(red: 0.61, green: 0.36, blue: 0.90),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.98, green: 0.80, blue: 0.08)],
                minBackdrop: 0.44, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.13)
            )
        // Love & warmth
        case "heart", "heart_rain", "heartbeat", "blush":
            return Profile(
                shape: .heart, spawn: .swirl, hold: .heartbeat, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.18, blue: 0.39), .init(red: 1, green: 0.42, blue: 0.62),
                         .init(red: 1, green: 0.62, blue: 0.73), .init(red: 0.96, green: 0.25, blue: 0.37)],
                minBackdrop: 0.52, backdropColor: Color(red: 0.11, green: 0.03, blue: 0.07)
            )
        case "hug", "love_lock", "cuddle_bear":
            return Profile(
                shape: .heart, spawn: .sidesMeet, hold: .heartbeat, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.42, blue: 0.52), .init(red: 1, green: 0.68, blue: 0.42),
                         .init(red: 1, green: 0.76, blue: 0.80), .init(red: 0.96, green: 0.34, blue: 0.46)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.11, green: 0.04, blue: 0.06)
            )
        case "flying_kisses", "love_letter", "starry_kiss", "forever_infinity":
            return Profile(
                shape: .heart, spawn: .swirl, hold: .shimmer, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.26, blue: 0.52), .init(red: 1, green: 0.58, blue: 0.76),
                         .init(red: 1, green: 0.84, blue: 0.46), .white],
                minBackdrop: 0.54, backdropColor: Color(red: 0.10, green: 0.03, blue: 0.08)
            )
        case "cupid_arrow", "red_thread":
            return Profile(
                shape: .heart, spawn: .sidesMeet, hold: .wave, disperse: .wander, additive: false,
                colors: [.init(red: 0.96, green: 0.14, blue: 0.30), .init(red: 1, green: 0.42, blue: 0.56),
                         .init(red: 1, green: 0.76, blue: 0.82), .init(red: 1, green: 0.84, blue: 0.40)],
                minBackdrop: 0.52, backdropColor: Color(red: 0.11, green: 0.02, blue: 0.05)
            )
        // Petals & botanicals
        case "cherry_blossom", "sakura_night", "paper_cranes":
            return Profile(
                shape: .petal, spawn: .windLeft, hold: .gentleBob, disperse: .windRight, additive: false,
                colors: [.init(red: 1, green: 0.72, blue: 0.84), .init(red: 1, green: 0.56, blue: 0.72),
                         .init(red: 1, green: 0.84, blue: 0.91), .init(red: 1, green: 0.94, blue: 0.96)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.09, green: 0.04, blue: 0.09)
            )
        case "flower_bouquet", "tropical_bloom", "zen_lotus", "wedding_bells", "housewarming":
            return Profile(
                shape: .petal, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.62, blue: 0.78), .init(red: 1, green: 0.84, blue: 0.42),
                         .init(red: 0.62, green: 0.90, blue: 0.74), .init(red: 1, green: 0.94, blue: 0.96)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.08, green: 0.05, blue: 0.08)
            )
        case "rose_petals":
            return Profile(
                shape: .petal, spawn: .top, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.86, green: 0.11, blue: 0.25), .init(red: 0.95, green: 0.24, blue: 0.37),
                         .init(red: 0.72, green: 0.08, blue: 0.20), .init(red: 1, green: 0.45, blue: 0.55)],
                minBackdrop: 0.52, backdropColor: Color(red: 0.10, green: 0.02, blue: 0.05)
            )
        case "autumn_leaves":
            return Profile(
                shape: .leaf, spawn: .windLeft, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.92, green: 0.42, blue: 0.12), .init(red: 0.84, green: 0.24, blue: 0.14),
                         .init(red: 0.96, green: 0.68, blue: 0.14), .init(red: 0.76, green: 0.32, blue: 0.10)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.09, green: 0.05, blue: 0.03)
            )
        case "lucky_clovers", "spring_sprout":
            return Profile(
                shape: .leaf, spawn: .top, hold: .gentleBob, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.16, green: 0.78, blue: 0.38), .init(red: 0.38, green: 0.90, blue: 0.52),
                         .init(red: 0.72, green: 0.96, blue: 0.48), .init(red: 0.10, green: 0.62, blue: 0.28)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.03, green: 0.09, blue: 0.05)
            )
        // Snow, ice & crystals
        case "snow", "alpine_gust":
            return Profile(
                shape: .flake, spawn: .top, hold: .freezeLock, disperse: .waveWash, additive: false,
                colors: [.white, .init(red: 0.88, green: 0.95, blue: 1), .init(red: 0.73, green: 0.90, blue: 0.99)],
                minBackdrop: 0.56, backdropColor: Color(red: 0.04, green: 0.08, blue: 0.16)
            )
        case "freeze", "brain_freeze":
            return Profile(
                shape: .crystal, spawn: .edgeFreeze, hold: .freezeLock, disperse: .shatter, additive: false,
                colors: [.init(red: 0.68, green: 0.94, blue: 1), .init(red: 0.42, green: 0.82, blue: 1),
                         .white, .init(red: 0.82, green: 0.96, blue: 1)],
                minBackdrop: 0.58, backdropColor: Color(red: 0.03, green: 0.08, blue: 0.18)
            )
        case "shield_up":
            return Profile(
                shape: .crystal, spawn: .edgeFreeze, hold: .freezeLock, disperse: .shatter, additive: true,
                colors: [.init(red: 0.28, green: 0.78, blue: 1), .init(red: 0.46, green: 0.92, blue: 1),
                         .init(red: 0.36, green: 0.56, blue: 1), .white],
                minBackdrop: 0.60, backdropColor: Color(red: 0.02, green: 0.06, blue: 0.14)
            )
        case "crown_royalty", "ring_sparkle":
            return Profile(
                shape: .crystal, spawn: .beamDown, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.white, .init(red: 1, green: 0.88, blue: 0.44),
                         .init(red: 0.80, green: 0.94, blue: 1), .init(red: 1, green: 0.78, blue: 0.88)],
                minBackdrop: 0.60, backdropColor: Color(red: 0.04, green: 0.04, blue: 0.12)
            )
        case "crystal_aura", "prism_beam", "magic_wand", "spellbook", "genie_lamp":
            return Profile(
                shape: .crystal, spawn: .vortexIn, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 0.68, green: 0.46, blue: 1), .init(red: 0.36, green: 0.88, blue: 1),
                         .init(red: 1, green: 0.48, blue: 0.86), .white],
                minBackdrop: 0.64, backdropColor: Color(red: 0.04, green: 0.03, blue: 0.12)
            )
        // Water, bubbles & waves
        case "love_bubbles", "bubble_tea":
            return Profile(
                shape: .bubble, spawn: .bottom, hold: .gentleBob, disperse: .popBurst, additive: false,
                colors: [.init(red: 1, green: 0.64, blue: 0.82), .init(red: 0.74, green: 0.92, blue: 1),
                         .init(red: 0.92, green: 0.78, blue: 0.58), .white],
                minBackdrop: 0.50, backdropColor: Color(red: 0.06, green: 0.06, blue: 0.12)
            )
        case "ocean_wave", "jellyfish", "coral_reef":
            return Profile(
                shape: .bubble, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.init(red: 0.24, green: 0.84, blue: 0.98), .init(red: 0.48, green: 0.96, blue: 0.92),
                         .init(red: 0.66, green: 0.62, blue: 1), .white],
                minBackdrop: 0.54, backdropColor: Color(red: 0.02, green: 0.07, blue: 0.15)
            )
        case "rain", "umbrella":
            return Profile(
                shape: .drop, spawn: .matrixDrop, hold: .wave, disperse: .gravity, additive: false,
                colors: [.init(red: 0.68, green: 0.85, blue: 0.98), .init(red: 0.52, green: 0.74, blue: 0.95), .white],
                minBackdrop: 0.54, backdropColor: Color(red: 0.04, green: 0.07, blue: 0.13)
            )
        // Winged creatures & flight
        case "butterflies":
            return Profile(
                shape: .butterfly, spawn: .bottom, hold: .gentleBob, disperse: .floatUp, additive: false,
                colors: [.init(red: 0.98, green: 0.68, blue: 0.24), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 0.22, green: 0.78, blue: 0.94), .init(red: 0.98, green: 0.46, blue: 0.72)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.04, green: 0.07, blue: 0.10)
            )
        case "spooky_bats":
            return Profile(
                shape: .wing, spawn: .edgeFreeze, hold: .vortexHum, disperse: .wander, additive: false,
                colors: [.init(red: 0.68, green: 0.42, blue: 0.98), .init(red: 0.96, green: 0.54, blue: 0.18),
                         .init(red: 0.46, green: 0.28, blue: 0.78), .init(red: 0.86, green: 0.78, blue: 1)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.05, green: 0.02, blue: 0.09)
            )
        case "duck_parade":
            return Profile(
                shape: .wing, spawn: .popIn, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.init(red: 1, green: 0.84, blue: 0.22), .init(red: 1, green: 0.62, blue: 0.18),
                         .init(red: 0.42, green: 0.84, blue: 0.98), .white],
                minBackdrop: 0.48, backdropColor: Color(red: 0.04, green: 0.09, blue: 0.14)
            )
        // Stars, night & warm encouragement
        case "star_shower", "sparkles", "good_night", "full_moon":
            return Profile(
                shape: .star, spawn: .swirl, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 1, green: 0.90, blue: 0.48), .init(red: 1, green: 0.78, blue: 0.22),
                         .white, .init(red: 0.76, green: 0.88, blue: 1)],
                minBackdrop: 0.62, backdropColor: Color(red: 0.03, green: 0.04, blue: 0.12)
            )
        case "thank_you", "you_got_this", "new_journey", "slow_dance", "get_well_soon", "puzzle_piece":
            return Profile(
                shape: .star, spawn: .swirl, hold: .gentleBob, disperse: .floatUp, additive: true,
                colors: [.init(red: 1, green: 0.86, blue: 0.48), .init(red: 0.56, green: 0.90, blue: 0.82),
                         .init(red: 1, green: 0.68, blue: 0.78), .white],
                minBackdrop: 0.56, backdropColor: Color(red: 0.04, green: 0.05, blue: 0.11)
            )
        case "sunshine", "spotlight", "sun_after_rain", "lighthouse":
            return Profile(
                shape: .spark, spawn: .beamDown, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 1, green: 0.88, blue: 0.36), .init(red: 1, green: 0.74, blue: 0.18),
                         .init(red: 1, green: 0.96, blue: 0.76), .white],
                minBackdrop: 0.56, backdropColor: Color(red: 0.08, green: 0.06, blue: 0.02)
            )
        // Fireflies & warm lanterns
        case "fireflies", "holiday_lights", "sunset_glow":
            return Profile(
                shape: .firefly, spawn: .random, hold: .shimmer, disperse: .wander, additive: true,
                colors: [.init(red: 0.99, green: 0.94, blue: 0.54), .init(red: 0.98, green: 0.76, blue: 0.24),
                         .init(red: 1, green: 0.48, blue: 0.30), .init(red: 0.75, green: 0.95, blue: 0.46)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.03, green: 0.05, blue: 0.08)
            )
        case "sky_lanterns", "diwali_lamps", "blow_candles":
            return Profile(
                shape: .ember, spawn: .bottom, hold: .heatRise, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.76, blue: 0.26), .init(red: 1, green: 0.52, blue: 0.18),
                         .init(red: 1, green: 0.90, blue: 0.54), .white],
                minBackdrop: 0.62, backdropColor: Color(red: 0.05, green: 0.04, blue: 0.10)
            )
        // Fire, embers & volcanic eruption
        case "fired_up", "campfire", "volcano", "phoenix", "rocket_launch":
            return Profile(
                shape: .ember, spawn: .fountain, hold: .heatRise, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.34, blue: 0.14), .init(red: 1, green: 0.62, blue: 0.12),
                         .init(red: 1, green: 0.88, blue: 0.34), .white],
                minBackdrop: 0.60, backdropColor: Color(red: 0.10, green: 0.03, blue: 0.02)
            )
        case "dragon_flight":
            return Profile(
                shape: .ember, spawn: .vortexIn, hold: .vortexHum, disperse: .emberAscend, additive: true,
                colors: [.init(red: 1, green: 0.26, blue: 0.18), .init(red: 1, green: 0.76, blue: 0.20),
                         .init(red: 1, green: 0.92, blue: 0.50), .white],
                minBackdrop: 0.62, backdropColor: Color(red: 0.09, green: 0.02, blue: 0.03)
            )
        // Steam, mist & breeze
        case "cozy_steam", "warm_bowl", "steam_puff", "sleepy_zzz", "morning_fog":
            return Profile(
                shape: .wisp, spawn: .bottom, hold: .heatRise, disperse: .steamDissipate, additive: false,
                colors: [.init(red: 1, green: 0.94, blue: 0.86), .init(red: 0.96, green: 0.84, blue: 0.70),
                         .init(red: 0.88, green: 0.84, blue: 0.96), .white],
                minBackdrop: 0.52, backdropColor: Color(red: 0.07, green: 0.05, blue: 0.06)
            )
        case "dandelion_wishes", "wind_gust":
            return Profile(
                shape: .wisp, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: false,
                colors: [.white, .init(red: 0.86, green: 0.95, blue: 1),
                         .init(red: 0.95, green: 0.98, blue: 0.86)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.04, green: 0.08, blue: 0.12)
            )
        case "ghost_boo", "ninja_vanish":
            return Profile(
                shape: .wisp, spawn: .edgeFreeze, hold: .vortexHum, disperse: .steamDissipate, additive: false,
                colors: [.init(red: 0.82, green: 0.86, blue: 1), .init(red: 0.62, green: 0.54, blue: 0.96),
                         .white, .init(red: 0.46, green: 0.86, blue: 0.92)],
                minBackdrop: 0.62, backdropColor: Color(red: 0.04, green: 0.03, blue: 0.09)
            )
        // Impacts & collisions
        case "boom", "mind_blown", "mic_drop":
            return Profile(
                shape: .spark, spawn: .burst, hold: .glitchJitter, disperse: .shatter, additive: true,
                colors: [.init(red: 1, green: 0.42, blue: 0.16), .init(red: 1, green: 0.84, blue: 0.24),
                         .init(red: 1, green: 0.26, blue: 0.42), .white],
                minBackdrop: 0.60, backdropColor: Color(red: 0.09, green: 0.03, blue: 0.04)
            )
        case "slap", "high_five", "fist_bump", "ribbon_cut":
            return Profile(
                shape: .spark, spawn: .sidesMeet, hold: .shimmer, disperse: .shatter, additive: true,
                colors: [.init(red: 1, green: 0.82, blue: 0.28), .init(red: 1, green: 0.44, blue: 0.34),
                         .init(red: 0.42, green: 0.86, blue: 1), .white],
                minBackdrop: 0.56, backdropColor: Color(red: 0.07, green: 0.04, blue: 0.08)
            )
        // Electric, digital & neon
        case "lightning":
            return Profile(
                shape: .spark, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.56, green: 0.86, blue: 1), .init(red: 0.72, green: 0.54, blue: 1), .white],
                minBackdrop: 0.66, backdropColor: Color(red: 0.02, green: 0.04, blue: 0.12)
            )
        case "red_alert":
            return Profile(
                shape: .pixel, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 1, green: 0.18, blue: 0.22), .init(red: 1, green: 0.48, blue: 0.16),
                         .init(red: 1, green: 0.84, blue: 0.26), .white],
                minBackdrop: 0.64, backdropColor: Color(red: 0.14, green: 0.02, blue: 0.02)
            )
        case "glitch_rain", "level_up":
            return Profile(
                shape: .pixel, spawn: .matrixDrop, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.16, green: 0.96, blue: 0.56), .init(red: 0.28, green: 0.86, blue: 1),
                         .init(red: 0.96, green: 0.32, blue: 0.84), .white],
                minBackdrop: 0.66, backdropColor: Color(red: 0.02, green: 0.06, blue: 0.05)
            )
        case "ufo_beam":
            return Profile(
                shape: .pixel, spawn: .beamDown, hold: .glitchJitter, disperse: .glitchOut, additive: true,
                colors: [.init(red: 0.24, green: 0.98, blue: 0.68), .init(red: 0.42, green: 0.92, blue: 1),
                         .init(red: 0.76, green: 1, blue: 0.52), .white],
                minBackdrop: 0.66, backdropColor: Color(red: 0.02, green: 0.07, blue: 0.08)
            )
        case "disco_ball", "music_vibe":
            return Profile(
                shape: .pixel, spawn: .burst, hold: .wave, disperse: .glitchOut, additive: true,
                colors: [.init(red: 1, green: 0.28, blue: 0.76), .init(red: 0.24, green: 0.88, blue: 1),
                         .init(red: 1, green: 0.86, blue: 0.24), .init(red: 0.68, green: 0.40, blue: 1)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.04, green: 0.02, blue: 0.12)
            )
        // Cosmic vortices & singularities
        case "black_hole", "portal", "time_warp", "solar_eclipse":
            return Profile(
                shape: .spark, spawn: .vortexIn, hold: .vortexHum, disperse: .implode, additive: true,
                colors: [.init(red: 0.68, green: 0.36, blue: 1), .init(red: 0.28, green: 0.84, blue: 1),
                         .init(red: 1, green: 0.64, blue: 0.26), .white],
                minBackdrop: 0.68, backdropColor: Color(red: 0.02, green: 0.01, blue: 0.07)
            )
        // Aurora, rainbow & energy waves
        case "aurora", "rainbow", "recharge":
            return Profile(
                shape: .firefly, spawn: .windLeft, hold: .wave, disperse: .waveWash, additive: true,
                colors: [.init(red: 0.20, green: 0.92, blue: 0.72), .init(red: 0.34, green: 0.78, blue: 0.98),
                         .init(red: 0.68, green: 0.48, blue: 0.98), .init(red: 0.98, green: 0.84, blue: 0.32)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.02, green: 0.05, blue: 0.10)
            )
        default:
            return nil
        }
    }
}
