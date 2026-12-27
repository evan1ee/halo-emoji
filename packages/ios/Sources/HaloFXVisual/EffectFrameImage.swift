#if canImport(CoreGraphics)
import CoreGraphics
import HaloFXCore
import HaloFXDraw
import SwiftUI

/// One finished frame of a show as an image, drawn by the backend the player would pick (`EffectBackend`): for the render
/// CLI, the evidence it records and the tests. Not for live playback.
package enum EffectFrameImage {
    /// The backend `EffectPlayer` uses for `script` by default on this machine.
    package static func playerBackend(_ script: EffectScript) -> EffectBackend {
        #if canImport(Metal)
        let compositor = EffectMetalCompositor.shared != nil
        #else
        let compositor = false
        #endif
        // The soft-fill split draws the same picture as Canvas, so offscreen it is drawn whole on Canvas.
        return .pick(script, passes: script.passes, allowsMetal: true, compositorAvailable: compositor)
    }

    /// Nil when the backend cannot draw here: never a frame from another backend. `optionalPasses` false leaves out what a phone short
    /// of time does, the streak of a fast emoji included.
    @MainActor
    package static func render(_ script: EffectScript, at time: Double, size: CGSize, scale: Double, lightMode: Bool,
                               backend: EffectBackend, optionalPasses: Bool = true,
                               responses: [EffectInteraction.Response] = [], includeText: Bool = false) -> CGImage? {
        let page = lightMode ? Color.white : Color.black
        let view: AnyView
        if backend == .compositor {
            #if canImport(Metal)
            let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
            guard var pixels = EffectMetalCompositor.shared?.renderPixels(script, at: time, width: width, height: height, scale: scale,
                                                                          lightMode: lightMode, optionalPasses: optionalPasses,
                                                                          responses: responses, includeText: includeText) else { return nil }
            // Over the page by hand, as the display does: added light leaves colour above its alpha, which Core Graphics
            // does not composite reliably.
            for i in stride(from: 0, to: pixels.count, by: 4) {
                let under = lightMode ? 255 - Int(pixels[i + 3]) : 0
                for c in 0..<3 { pixels[i + c] = UInt8(min(255, Int(pixels[i + c]) + under)) }
                pixels[i + 3] = 255
            }
            guard let picture = image(pixels, width: width, height: height) else { return nil }
            view = AnyView(ZStack {
                Image(decorative: picture, scale: scale)
                if !includeText && !script.textParticles.isEmpty {
                    Canvas { context, size in EffectRenderer.drawMessage(script, at: time, in: &context, size: size) }
                }
            })
            #else
            return nil
            #endif
        } else {
            view = AnyView(EffectPassLayer(passes: EffectShaders.isAvailable ? script.passes : [], time: time, size: size,
                                           camera: script.camera) {
                Canvas { context, size in
                    EffectRenderer.draw(script, at: time, in: &context, size: size, lightMode: lightMode,
                                        optionalPasses: optionalPasses)
                    for response in responses {
                        let local = time - response.start
                        guard local >= 0, local <= response.script.duration else { continue }
                        EffectRenderer.draw(response.script, at: local, in: &context, size: size, lightMode: lightMode,
                                            optionalPasses: optionalPasses)
                    }
                }
            })
        }
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height).background(page))
        renderer.scale = scale
        return renderer.cgImage
    }

    /// Opaque RGBA bytes as an image.
    private static func image(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
#endif
