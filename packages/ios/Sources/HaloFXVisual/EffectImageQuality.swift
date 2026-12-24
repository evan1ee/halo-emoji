#if os(macOS)
import CoreGraphics
import Foundation
import HaloFXCore
import HaloFXDraw

/// What a finished picture is worth, measured on its pixels: how crisp the emoji are drawn, how much of the light has
/// burned out to flat white, and how far an emoji jumps between two frames. For the render CLI and the tests; it reads
/// pictures and plans and never changes either.
package enum EffectImageQuality {
    /// The rate the shows are judged at (ADR-0016).
    package static let framesPerSecond = 60.0
    /// A channel this bright in all three colours is flat white: no hue and no detail left.
    static let white: UInt8 = 250
    /// The least a luminance edge must rise, of 255, to be judged.
    static let edgeRise = 48.0
    /// A character fainter than this is not judged.
    static let visible = 0.3

    // MARK: Pictures

    /// A picture as RGBA bytes, top row first.
    package struct Pixels {
        package let width: Int, height: Int
        package let rgba: [UInt8]

        package init(width: Int, height: Int, rgba: [UInt8]) { (self.width, self.height, self.rgba) = (width, height, rgba) }

        package init?(_ image: CGImage) {
            let width = image.width, height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            guard let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.init(width: width, height: height, rgba: bytes)
        }

        func luma(_ x: Int, _ y: Int) -> Double {
            let i = (y * width + x) * 4
            return 0.2126 * Double(rgba[i]) + 0.7152 * Double(rgba[i + 1]) + 0.0722 * Double(rgba[i + 2])
        }

        func isWhite(_ pixel: Int) -> Bool {
            rgba[pixel * 4] >= EffectImageQuality.white && rgba[pixel * 4 + 1] >= EffectImageQuality.white && rgba[pixel * 4 + 2] >= EffectImageQuality.white
        }
    }

    /// The show with nothing but its emoji: same poses, camera and shake, no effects, light, aura, tint or blur. What is
    /// white or soft here belongs to the artwork and to how it is drawn, not to the effect.
    package static func artwork(_ script: EffectScript) -> EffectScript {
        var bare = script
        bare.back = []; bare.light = []; bare.front = []; bare.textParticles = []; bare.emojiFragments = []; bare.liquids = []
        bare.flashes = []; bare.vignettes = []; bare.lights = []; bare.pointLights = []; bare.passes = []
        bare.backdrop = 0
        bare.camera?.chromaticAberration = .constant(0)
        for i in bare.characters.indices {
            bare.characters[i].ghost = nil
            bare.characters[i].shadow = nil
            for k in bare.characters[i].looks.indices {
                bare.characters[i].looks[k].look.glow = 0
                bare.characters[i].looks[k].look.tintAmount = 0
                bare.characters[i].looks[k].look.blur = 0
            }
        }
        return bare
    }

    // MARK: Clipping

    /// The share of the stage the effect has burned to flat white, on a dark page. White that the emoji has itself, in
    /// `artwork` at the same time, does not count: a cloud may be white.
    package static func burned(_ frame: Pixels, artwork: Pixels) -> Double {
        guard frame.width == artwork.width, frame.height == artwork.height, frame.width * frame.height > 0 else { return 0 }
        let count = frame.width * frame.height
        var burned = 0
        for i in 0..<count where frame.isWhite(i) && !artwork.isWhite(i) { burned += 1 }
        return Double(burned) / Double(count)
    }

    // MARK: Sharpness

    /// How many pixels the crisper edges of a picture take to go from dark to light: about 1 for a hard edge, more the
    /// further the artwork was enlarged. Independent of contrast. Nil without enough edges to judge.
    package static func edgeWidth(_ picture: Pixels) -> Double? {
        let w = picture.width, h = picture.height
        guard w > 4, h > 4 else { return nil }
        var luma = [Double](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { luma[y * w + x] = picture.luma(x, y) } }
        var widths: [Double] = []
        /// Edges met along one line of pixels, each at its steepest step; `slant` corrects an edge crossed at an angle.
        func scan(start: Int, stride: Int, across: Int, length: Int) {
            var i = 0
            while i < length - 1 {
                let first = luma[start + (i + 1) * stride] - luma[start + i * stride]
                guard abs(first) > 0.5 else { i += 1; continue }
                var end = i, steepest = i, most = 0.0
                while end < length - 1 {
                    let step = luma[start + (end + 1) * stride] - luma[start + end * stride]
                    guard step * first > 0, abs(step) > 0.5 else { break }
                    if abs(step) > most { (most, steepest) = (abs(step), end) }
                    end += 1
                }
                let rise = abs(luma[start + end * stride] - luma[start + i * stride])
                if rise >= edgeRise {
                    let at = start + steepest * stride
                    let side = at - across >= 0 && at + across < luma.count ? (luma[at + across] - luma[at - across]) / 2 : 0
                    let slant = most / max(hypot(most, side), 1e-9)
                    // An edge nearly along the line is judged by the other scan.
                    if slant > 0.7 { widths.append(rise / most * slant) }
                }
                i = max(end, i + 1)
            }
        }
        for y in 1..<(h - 1) { scan(start: y * w, stride: 1, across: w, length: w) }
        for x in 1..<(w - 1) { scan(start: x, stride: w, across: 1, length: h) }
        guard widths.count >= 40 else { return nil }
        // The lower quarter: soft shading inside the artwork is not a blurred edge.
        widths.sort()
        return widths[widths.count / 4]
    }

    /// An emoji's square, in pixels, at which its artwork is drawn one to one.
    package static let artworkBox = GlyphArtwork.box
    /// Pixels per point of the screen the shows are judged on (iPhone 16).
    package static let screenScale = 3.0

    /// How many times softer the edges on screen are than the artwork's own: 1 is as crisp as the artwork. `drawn` is the
    /// edge width of a frame at `scale` pixels per point, `own` that of the same frame with the emoji at `artworkBox`.
    package static func softness(drawn: Double, scale: Double, own: Double) -> Double {
        drawn / scale * screenScale / max(own, 1e-6)
    }

    // MARK: Strobing

    /// How far an emoji jumped from one frame to the next, and when.
    package struct Step: Equatable, Sendable {
        package let character: String, time: Double, points: Double
    }

    /// Every step of at least `least` points on screen at 60 frames a second, by the outline and the middle of each visible
    /// character through the camera. Camera shake is left out: it is meant to jolt. The streaks a fast emoji
    /// leaves on the two frames (`CharacterShutter`) fill the way between them, so only what they leave open counts.
    package static func steps(_ script: EffectScript, size: CGSize, least: Double) -> [Step] {
        let side = 96.0 * min(size.width, size.height) / EffectLimits.designWidth, reach = 0.39
        func marks(_ track: CharacterTrack, _ time: Double) -> [CGPoint]? {
            guard let pose = track.pose(at: time), pose.opacity > visible else { return nil }
            let camera = EffectCameraPose(script.camera, at: time, size: size)
            let c = cos(pose.rotation), s = sin(pose.rotation)
            return [(0.0, 0.0), (reach, 0), (-reach, 0), (0, reach), (0, -reach)].map { (u, v) in
                let x = (0.5 - pose.anchorX + u) * side * pose.scaleX, y = (0.5 - pose.anchorY + v) * side * pose.scaleY
                return camera.project(CGPoint(x: pose.x * size.width + x * c - y * s, y: pose.y * size.height + x * s + y * c), size: size)
            }
        }
        let on = CGRect(origin: .zero, size: size)
        var found: [Step] = []
        for track in script.characters {
            var before: [CGPoint]?
            for frame in 0...Int(script.duration * framesPerSecond) {
                let time = Double(frame) / framesPerSecond, now = marks(track, time)
                defer { before = now }
                guard let before, let now, on.contains(now[0]) || on.contains(before[0]) else { continue }
                let moved = zip(before, now).map { hypot($1.x - $0.x, $1.y - $0.y) }.max() ?? 0
                guard moved >= least else { continue }
                let streaks = [time - 1 / framesPerSecond, time].map { CharacterShutter.streak(track, in: script, at: $0, size: size) }
                let open = moved - (streaks[0] + streaks[1]) / 2
                if open >= least { found.append(Step(character: track.id, time: time, points: open)) }
            }
        }
        return found
    }
}
#endif
