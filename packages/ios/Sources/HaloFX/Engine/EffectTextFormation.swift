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
    enum Shape: Sendable {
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
    }

    enum Spawn: Sendable {
        case burst
        case bottom
        case corners
        case swirl
        case windLeft
        case top
        case random
    }

    enum Disperse: Sendable {
        case gravity
        case floatUp
        case windRight
        case flutterDown
        case crackle
        case wander
    }

    struct Profile: Sendable {
        let shape: Shape
        let spawn: Spawn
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
        let spanX = max(1, maxX - minX)

        // Fit comfortably inside EffectPlayer.maximumDuration (5.0 s).
        let assembleDuration: Double = profile.spawn == .burst ? 0.72 : 0.82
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
            }

            let delay: Double = profile.spawn == .burst ? range(0.26, 0.44) : range(0.06, 0.34)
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
            }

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
            }

            let jitteredTarget = CGPoint(x: Double(point.x) + range(-0.35, 0.35), y: Double(point.y) + range(-0.35, 0.35))
            let particle = EffectScript.TextParticle(
                shape: profile.shape,
                disperse: profile.disperse,
                color: color,
                origin: origin,
                target: jitteredTarget,
                delay: delay,
                assembleDuration: assembleDuration,
                holdEnd: holdEnd,
                life: max(0.8, totalLife - delay),
                size: baseSize,
                arcHeight: profile.spawn == .corners ? range(65, 115) * sizeScale : 0,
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
        case .butterfly: 240
        case .heart, .petal, .leaf, .bubble: 460
        case .confetti: 520
        default: 640
        }
        let cap = max(60, Int(Double(baseCap) * intensityMultiplier * max(0.45, min(1, density))))

        // Count lit pixels first, then pick a uniform grid stride so every letter is evenly traced without bald spots.
        var litCount = 0
        for value in pixels where value > 130 { litCount += 1 }
        guard litCount > 0 else { return [] }

        let minStride: Int = shape == .balloon ? 4 : (shape == .heart || shape == .petal || shape == .leaf || shape == .butterfly) ? 3 : 2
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

    // MARK: - Per-Effect Element Profiles (All 33 Effects)

    static func profile(for effect: String) -> Profile {
        switch effect {
        case "fireworks", "comet":
            return Profile(
                shape: .spark, spawn: .burst, disperse: .gravity, additive: true,
                colors: [.init(red: 1, green: 0.82, blue: 0.4), .init(red: 1, green: 0.36, blue: 0.56),
                         .init(red: 0.36, green: 0.88, blue: 0.9), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 1, green: 0.95, blue: 0.69)],
                minBackdrop: 0.62, backdropColor: Color(red: 0.02, green: 0.03, blue: 0.1)
            )
        case "firecrackers", "red_envelopes":
            return Profile(
                shape: .spark, spawn: .burst, disperse: .crackle, additive: true,
                colors: [.init(red: 0.96, green: 0.25, blue: 0.22), .init(red: 0.99, green: 0.52, blue: 0.12),
                         .init(red: 0.98, green: 0.80, blue: 0.08), .init(red: 1, green: 0.94, blue: 0.58)],
                minBackdrop: 0.58, backdropColor: Color(red: 0.10, green: 0.02, blue: 0.02)
            )
        case "celebration", "birthday_cake", "silly_honk", "graduation_caps":
            return Profile(
                shape: .confetti, spawn: .corners, disperse: .flutterDown, additive: false,
                colors: [.init(red: 1, green: 0.30, blue: 0.43), .init(red: 0.98, green: 0.80, blue: 0.08),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.20, green: 0.83, blue: 0.60),
                         .init(red: 0.65, green: 0.55, blue: 0.98), .init(red: 0.98, green: 0.57, blue: 0.24)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.11)
            )
        case "balloons":
            return Profile(
                shape: .balloon, spawn: .bottom, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.36, blue: 0.56), .init(red: 1, green: 0.62, blue: 0.11),
                         .init(red: 0.18, green: 0.77, blue: 0.71), .init(red: 0.61, green: 0.36, blue: 0.90),
                         .init(red: 0.22, green: 0.74, blue: 0.97), .init(red: 0.98, green: 0.80, blue: 0.08)],
                minBackdrop: 0.44, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.13)
            )
        case "heart", "heart_rain", "heartbeat", "hug", "flying_kisses", "love_letter",
             "cupid_arrow", "blush", "red_thread",
             "love_lock", "cuddle_bear", "starry_kiss", "forever_infinity":
            return Profile(
                shape: .heart, spawn: .swirl, disperse: .floatUp, additive: false,
                colors: [.init(red: 1, green: 0.18, blue: 0.39), .init(red: 1, green: 0.42, blue: 0.62),
                         .init(red: 1, green: 0.62, blue: 0.73), .init(red: 0.96, green: 0.25, blue: 0.37)],
                minBackdrop: 0.52, backdropColor: Color(red: 0.11, green: 0.03, blue: 0.07)
            )
        case "cherry_blossom", "flower_bouquet", "tropical_bloom", "zen_lotus",
             "wedding_bells", "sakura_night", "housewarming":
            return Profile(
                shape: .petal, spawn: .windLeft, disperse: .windRight, additive: false,
                colors: [.init(red: 1, green: 0.72, blue: 0.84), .init(red: 1, green: 0.56, blue: 0.72),
                         .init(red: 1, green: 0.84, blue: 0.91), .init(red: 1, green: 0.94, blue: 0.96)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.10, green: 0.05, blue: 0.09)
            )
        case "rose_petals":
            return Profile(
                shape: .petal, spawn: .top, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.86, green: 0.11, blue: 0.25), .init(red: 0.95, green: 0.24, blue: 0.37),
                         .init(red: 0.72, green: 0.08, blue: 0.20), .init(red: 1, green: 0.45, blue: 0.55)],
                minBackdrop: 0.52, backdropColor: Color(red: 0.10, green: 0.02, blue: 0.05)
            )
        case "autumn_leaves":
            return Profile(
                shape: .leaf, spawn: .windLeft, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.92, green: 0.42, blue: 0.12), .init(red: 0.84, green: 0.24, blue: 0.14),
                         .init(red: 0.96, green: 0.68, blue: 0.14), .init(red: 0.76, green: 0.32, blue: 0.10)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.09, green: 0.05, blue: 0.03)
            )
        case "lucky_clovers", "make_it_rain", "spring_sprout":
            return Profile(
                shape: .leaf, spawn: .top, disperse: .flutterDown, additive: false,
                colors: [.init(red: 0.16, green: 0.78, blue: 0.38), .init(red: 0.38, green: 0.90, blue: 0.52),
                         .init(red: 1, green: 0.86, blue: 0.32), .init(red: 0.10, green: 0.62, blue: 0.28)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.03, green: 0.09, blue: 0.05)
            )
        case "snow", "freeze", "dandelion_wishes", "brain_freeze", "alpine_gust":
            return Profile(
                shape: .flake, spawn: .top, disperse: .windRight, additive: false,
                colors: [.white, .init(red: 0.88, green: 0.95, blue: 1), .init(red: 0.73, green: 0.90, blue: 0.99)],
                minBackdrop: 0.56, backdropColor: Color(red: 0.04, green: 0.08, blue: 0.16)
            )
        case "love_bubbles", "ocean_wave", "jellyfish", "bubble_tea", "coral_reef", "duck_parade":
            return Profile(
                shape: .bubble, spawn: .bottom, disperse: .floatUp, additive: false,
                colors: [.init(red: 0.44, green: 0.88, blue: 0.98), .init(red: 0.70, green: 0.94, blue: 1),
                         .init(red: 1, green: 0.64, blue: 0.82), .white],
                minBackdrop: 0.50, backdropColor: Color(red: 0.04, green: 0.08, blue: 0.14)
            )
        case "butterflies":
            return Profile(
                shape: .butterfly, spawn: .bottom, disperse: .floatUp, additive: false,
                colors: [.init(red: 0.98, green: 0.68, blue: 0.24), .init(red: 0.65, green: 0.55, blue: 0.98),
                         .init(red: 0.22, green: 0.78, blue: 0.94), .init(red: 0.98, green: 0.46, blue: 0.72)],
                minBackdrop: 0.48, backdropColor: Color(red: 0.04, green: 0.07, blue: 0.10)
            )
        case "star_shower", "sparkles", "good_night", "victory", "thank_you", "you_got_this",
             "ring_sparkle", "magic_wand", "standing_ovation", "sleepy_zzz",
             "full_moon", "slow_dance", "chefs_kiss", "gold_star", "time_warp",
             "crown_royalty", "first_place", "new_journey", "solar_eclipse":
            return Profile(
                shape: .star, spawn: .swirl, disperse: .wander, additive: true,
                colors: [.init(red: 1, green: 0.90, blue: 0.48), .init(red: 1, green: 0.78, blue: 0.22),
                         .white, .init(red: 0.76, green: 0.88, blue: 1)],
                minBackdrop: 0.62, backdropColor: Color(red: 0.03, green: 0.04, blue: 0.12)
            )
        case "fireflies", "sky_lanterns", "holiday_lights", "diwali_lamps", "sunset_glow":
            return Profile(
                shape: .firefly, spawn: .random, disperse: .wander, additive: true,
                colors: [.init(red: 0.99, green: 0.94, blue: 0.54), .init(red: 0.98, green: 0.76, blue: 0.24),
                         .init(red: 1, green: 0.48, blue: 0.30), .init(red: 0.75, green: 0.95, blue: 0.46)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.03, green: 0.05, blue: 0.08)
            )
        case "golden_rain", "champagne", "sunshine", "cozy_steam", "popcorn_pop",
             "cheers", "warm_bowl", "fist_bump", "spotlight", "pizza_party":
            return Profile(
                shape: .spark, spawn: .top, disperse: .gravity, additive: true,
                colors: [.init(red: 1, green: 0.86, blue: 0.38), .init(red: 0.98, green: 0.74, blue: 0.16),
                         .init(red: 1, green: 0.95, blue: 0.72), .white],
                minBackdrop: 0.58, backdropColor: Color(red: 0.07, green: 0.05, blue: 0.02)
            )
        case "fired_up", "boom", "mind_blown", "steam_puff", "spooky_bats",
             "volcano", "phoenix", "red_alert", "rocket_launch", "campfire", "ribbon_cut":
            return Profile(
                shape: .spark, spawn: .burst, disperse: .crackle, additive: true,
                colors: [.init(red: 1, green: 0.34, blue: 0.14), .init(red: 1, green: 0.62, blue: 0.12),
                         .init(red: 1, green: 0.88, blue: 0.34), .white],
                minBackdrop: 0.60, backdropColor: Color(red: 0.10, green: 0.03, blue: 0.02)
            )
        case "lightning", "crystal_aura", "ghost_boo", "disco_ball",
             "portal", "music_vibe", "mic_drop", "ninja_vanish",
             "level_up", "spellbook", "black_hole", "prism_beam":
            return Profile(
                shape: .spark, spawn: .burst, disperse: .crackle, additive: true,
                colors: [.init(red: 0.66, green: 0.44, blue: 1), .init(red: 0.38, green: 0.86, blue: 1),
                         .init(red: 1, green: 0.42, blue: 0.84), .white],
                minBackdrop: 0.66, backdropColor: Color(red: 0.03, green: 0.04, blue: 0.11)
            )
        case "aurora", "ufo_beam", "get_well_soon", "rainbow", "recharge", "glitch_rain",
             "dragon_flight", "shield_up":
            return Profile(
                shape: .firefly, spawn: .windLeft, disperse: .windRight, additive: true,
                colors: [.init(red: 0.20, green: 0.92, blue: 0.72), .init(red: 0.34, green: 0.78, blue: 0.98),
                         .init(red: 0.68, green: 0.48, blue: 0.98), .init(red: 0.98, green: 0.84, blue: 0.32)],
                minBackdrop: 0.64, backdropColor: Color(red: 0.02, green: 0.05, blue: 0.10)
            )
        case "rain", "wind_gust":
            return Profile(
                shape: .drop, spawn: .top, disperse: .gravity, additive: false,
                colors: [.init(red: 0.68, green: 0.85, blue: 0.98), .init(red: 0.52, green: 0.74, blue: 0.95), .white],
                minBackdrop: 0.54, backdropColor: Color(red: 0.04, green: 0.07, blue: 0.13)
            )
        default:
            // lol, slap, high_five, or any future effect
            return Profile(
                shape: .confetti, spawn: .burst, disperse: .flutterDown, additive: false,
                colors: [.init(red: 1, green: 0.38, blue: 0.48), .init(red: 0.98, green: 0.80, blue: 0.12),
                         .init(red: 0.28, green: 0.76, blue: 0.98), .init(red: 0.66, green: 0.54, blue: 0.98)],
                minBackdrop: 0.50, backdropColor: Color(red: 0.05, green: 0.06, blue: 0.11)
            )
        }
    }
}
