import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXLibrary
import HaloFXVisual
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(ImageIO)
import ImageIO
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif
#if canImport(CoreText)
import CoreText
#endif

/// Thin local CLI host for the real Halo Emoji renderer and planner (ADR-0029, ADR-0030).
/// Drives `EffectRecipeReader.readAny`, `EffectScript`, `EffectCost`, `EffectRenderer`, and `EffectPassLayer`
/// without duplicating any compiler, validator, or renderer logic.
@main
@MainActor
struct HaloFXRenderCLI {
    static let metricWidth = 98
    static let metricHeight = 211
    static let emojiBaseDesignSize = 96.0
    /// Shorter steps between two frames are not reported.
    static let leastStep = 8.0

    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            emitError("Usage: HaloFXRender <inspect|render|sound> <recipe.json> [options]")
            exit(2)
        }
        let rest = Array(args.dropFirst())
        switch command {
        case "inspect":
            runInspect(rest)
        case "render":
            runRender(rest)
        case "sound":
            runSound(rest)
        default:
            emitError("Unknown command '\(command)'. Expected 'inspect', 'render' or 'sound'.")
            exit(2)
        }
    }

    // MARK: - CLI Argument Parsing

    private struct Options {
        var recipePath: String
        var outDir: String?
        var seed: UInt64 = 42
        /// The variation version to build with, as a send does (ADR-0031); 0 builds the bare plan (the default, which the
        /// recorded evidence uses).
        var variation = 0
        var width: Double = 390
        var height: Double = 844
        var scale: Double = 1
        var lightMode: Bool = false
        var intensity: EffectIntensity = .normal
        var step: Double = 0.1
        var keyframes: Int = 6
        var times: [Double]?
        /// `--strip N` also writes `strip.png`: N moments of the whole show on one sheet, with their times.
        var strip = 0
        /// Draws the `--times` and measures nothing.
        var picturesOnly = false
        /// `--renderer canvas` draws the Canvas fallback; nil draws with the player's own choice.
        var backend: EffectBackend?
        /// `--message <text>` forms text particles via CoreTextGlyphRasterizer.
        var message: String?
        /// `--gpu-text` renders textParticles through FrameList (`includeText: true`) rather than Canvas overlay.
        var gpuText = false
        /// `--dump-text-bitmap <path>` writes the raw 8-bit alpha mask used for `--message`.
        var dumpTextBitmap: String?
        /// `--interact <gesture>@<x>,<y>,<strength>,<time>` adds a live gesture response over the show.
        var interacts: [(gesture: EffectInteraction.Gesture, x: Double, y: Double, strength: Double, time: Double)] = []
    }

    private static func parseOptions(_ args: [String], requireOut: Bool) -> Options? {
        guard let recipePath = args.first, !recipePath.hasPrefix("--") else {
            emitError("Missing <recipe.json> path.")
            return nil
        }
        var opts = Options(recipePath: recipePath)
        var i = 1
        while i < args.count {
            let flag = args[i]
            func nextValue() -> String? {
                guard i + 1 < args.count else { return nil }
                i += 1
                return args[i]
            }
            switch flag {
            case "--out":
                opts.outDir = nextValue()
            case "--seed":
                // A decimal seed, as a message's `seed` carries it.
                if let raw = nextValue(), let v = UInt64(raw) { opts.seed = v }
            case "--variation":
                guard let raw = nextValue(), let v = Int(raw), v >= 0 else {
                    emitError("--variation takes 0 (none) or a variation version (1, 2).")
                    return nil
                }
                opts.variation = v
            case "--width":
                if let raw = nextValue(), let v = Double(raw), v >= 64 { opts.width = v }
            case "--height":
                if let raw = nextValue(), let v = Double(raw), v >= 64 { opts.height = v }
            case "--scale":
                if let raw = nextValue(), let v = Double(raw), v > 0, v <= 3 { opts.scale = v }
            case "--theme":
                if let raw = nextValue() { opts.lightMode = (raw.lowercased() == "light") }
            case "--intensity":
                if let raw = nextValue() {
                    switch raw.lowercased() {
                    case "subtle": opts.intensity = .subtle
                    case "epic": opts.intensity = .epic
                    default: opts.intensity = .normal
                    }
                }
            case "--step":
                if let raw = nextValue(), let v = Double(raw), v >= 0.02, v <= 1.0 { opts.step = v }
            case "--keyframes":
                if let raw = nextValue(), let v = Int(raw), v >= 1, v <= 24 { opts.keyframes = v }
            case "--times":
                if let raw = nextValue() {
                    let parsed = raw.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                    if !parsed.isEmpty { opts.times = parsed }
                }
            case "--pictures-only":
                opts.picturesOnly = true
            case "--strip":
                if let raw = nextValue(), let v = Int(raw), v >= 2, v <= 24 { opts.strip = v }
            case "--renderer":
                guard let raw = nextValue(), raw == "player" || raw == "canvas" else {
                    emitError("--renderer takes 'player' or 'canvas'.")
                    return nil
                }
                opts.backend = raw == "canvas" ? .canvas : nil
            case "--message":
                guard let raw = nextValue() else {
                    emitError("--message requires text.")
                    return nil
                }
                opts.message = raw
            case "--gpu-text":
                opts.gpuText = true
            case "--dump-text-bitmap":
                guard let raw = nextValue() else {
                    emitError("--dump-text-bitmap requires a file path.")
                    return nil
                }
                opts.dumpTextBitmap = raw
            case "--interact":
                guard let raw = nextValue(),
                      let atIndex = raw.firstIndex(of: "@"),
                      let gesture = EffectInteraction.Gesture(rawValue: String(raw[..<atIndex])) else {
                    emitError("--interact takes '<gesture>@<x>,<y>,<strength>,<time>'.")
                    return nil
                }
                let coords = raw[raw.index(after: atIndex)...].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                guard coords.count == 4 else {
                    emitError("--interact takes '<gesture>@<x>,<y>,<strength>,<time>'.")
                    return nil
                }
                opts.interacts.append((gesture: gesture, x: coords[0], y: coords[1], strength: coords[2], time: coords[3]))
            default:
                emitError("Unknown option '\(flag)'.")
                return nil
            }
            i += 1
        }
        if requireOut, opts.outDir == nil {
            emitError("Missing required --out <dir> option for render.")
            return nil
        }
        return opts
    }

    // MARK: - Recipe Loading & Compilation

    private enum LoadResult {
        case success(EffectDefinition, EffectScript)
        case refused([String], String?)
        case ioError(String)
    }

    private static func loadAndCompile(_ opts: Options) -> LoadResult {
        let url = URL(fileURLWithPath: opts.recipePath)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return .ioError("Could not read recipe at \(opts.recipePath): \(error.localizedDescription)")
        }

        switch EffectRecipeReader.readAny(data) {
        case let .failure(refusal):
            return .refused(refusal.problems, refusal.fallback)
        case let .success(definition):
            var library = EffectLibrary.empty
            do {
                try library.register(definition)
            } catch {
                return .refused(error.problems, nil)
            }
            let size = CGSize(width: opts.width, height: opts.height)
            let variation = opts.variation == 0 ? EffectVariation.neutral
                : EffectVariation.resolve(effect: definition.id, seed: opts.seed, version: opts.variation, library: library)
            let rasterizer: (any GlyphRasterizer)? = opts.message != nil ? CoreTextGlyphRasterizer() : nil
            if let dumpPath = opts.dumpTextBitmap, let msg = opts.message {
                let trimmed = msg.trimmingCharacters(in: .whitespacesAndNewlines)
                let compact = opts.height < 360
                if !trimmed.isEmpty,
                   let pixels = CoreTextGlyphRasterizer().rasterize(trimmed, width: 360, height: compact ? 190 : 240, maxLines: compact ? 2 : 3) {
                    do {
                        try Data(pixels).write(to: URL(fileURLWithPath: dumpPath))
                    } catch {
                        return .ioError("Could not write text bitmap to \(dumpPath): \(error.localizedDescription)")
                    }
                }
            }
            let script = EffectScript(effect: definition.id, seed: opts.seed, size: size, intensity: opts.intensity,
                                      message: opts.message, glyphs: rasterizer, variation: variation, in: library)
            return .success(definition, script)
        }
    }

    private static func budgetJSON(_ script: EffectScript, size: CGSize) -> [String: Any] {
        let cost = EffectCost.measure(script, screen: size)
        let budget = EffectBudget.standard
        let violations = budget.violations(of: cost)
        return [
            "peakParticles": cost.peakParticles,
            "peakSoftFill": round4(cost.peakSoftFill),
            "trackSamples": cost.trackSamples,
            "limits": [
                "peakParticles": budget.peakParticles,
                "peakSoftFill": budget.peakSoftFill,
                "trackSamples": budget.trackSamples,
            ],
            "pass": violations.isEmpty,
            "violations": violations.map(\.description),
        ]
    }

    // MARK: - Inspect Subcommand

    private static func runInspect(_ args: [String]) {
        guard let opts = parseOptions(args, requireOut: false) else { exit(2) }
        switch loadAndCompile(opts) {
        case let .ioError(msg):
            emitError(msg)
            exit(1)
        case let .refused(problems, fallback):
            var out: [String: Any] = ["ok": false, "problems": problems]
            if let fallback { out["fallback"] = fallback }
            emitJSON(out)
        case let .success(definition, script):
            let size = CGSize(width: opts.width, height: opts.height)
            let chars: [[String: Any]] = script.characters.map { track in
                var entry: [String: Any] = [
                    "id": track.id,
                    "zIndex": track.zIndex,
                    "start": round4(track.start),
                    "end": round4(track.end),
                    "keyframeCount": track.keyframes.count,
                    "expressionCount": track.expressions.count,
                ]
                if let role = track.role { entry["role"] = role }
                if let first = track.keyframes.first { entry["emoji"] = first.emoji }
                return entry
            }
            let cues: [[String: Any]] = script.cues.map { cue in
                ["t": round4(cue.time), "kind": "\(cue.kind)", "intensity": round4(cue.intensity)]
            }
            let haptics: [[String: Any]] = script.haptics.map { h in
                ["t": round4(h.time), "kind": "\(h.kind)", "intensity": round4(h.intensity)]
            }
            let out: [String: Any] = [
                "ok": true,
                "id": definition.id,
                "duration": round4(script.playLength),
                "seed": opts.seed, "variation": opts.variation,
                "size": ["width": opts.width, "height": opts.height],
                "budget": budgetJSON(script, size: size),
                "counts": [
                    "back": script.back.count,
                    "light": script.light.count,
                    "front": script.front.count,
                    "totalParticles": script.particleCount,
                    "characters": script.characters.count,
                    "passes": script.passes.count,
                    "audioCues": script.cues.count,
                    "haptics": script.haptics.count,
                ],
                "characters": chars,
                "audioCues": cues,
                "haptics": haptics,
                // Compiled flashes and shakes, so authoring tools check flash comfort and A/V sync on the plan itself.
                "flashes": script.flashes.map { ["t": round4($0.time), "strength": round4($0.strength), "life": round4($0.life)] as [String: Any] },
                "shakes": script.shakes.map { ["t": round4($0.time), "amplitude": round4($0.amplitude), "life": round4($0.life)] as [String: Any] },
            ]
            emitJSON(out)
        }
    }

    // MARK: - Sound Subcommand

    /// Writes the show's sound as `sound.wav` and says how loud it is.
    private static func runSound(_ args: [String]) {
        guard let opts = parseOptions(args, requireOut: true), let outDir = opts.outDir else { exit(2) }
        switch loadAndCompile(opts) {
        case let .ioError(msg):
            emitError(msg)
            exit(1)
        case let .refused(problems, fallback):
            var out: [String: Any] = ["ok": false, "problems": problems]
            if let fallback { out["fallback"] = fallback }
            emitJSON(out)
        case let .success(definition, script):
            let (sound, gain) = EffectSynth.show(script)
            let peak = max(sound.left.map(abs).max() ?? 0, sound.right.map(abs).max() ?? 0)
            let folder = URL(fileURLWithPath: outDir), file = folder.appendingPathComponent("sound.wav")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try wav(sound).write(to: file)
            } catch {
                emitError("Could not write \(file.path): \(error.localizedDescription)")
                exit(1)
            }
            var out: [String: Any] = ["ok": true, "id": definition.id, "space": "\(script.acousticSpace)", "cues": script.cues.count,
                                      "peak": round4(Double(peak)), "gain": round4(20 * log10(gain)), "file": file.path]
            if let loudness = EffectSynth.loudness(sound) { out["loudness"] = round4(loudness) }
            emitJSON(out)
        }
    }

    /// 16-bit stereo PCM.
    private static func wav(_ sound: EffectSynth.Channels) -> Data {
        let rate = UInt32(EffectSynth.sampleRate), bytes = UInt32(sound.left.count * 4)
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); add(36 + bytes)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16)); add(UInt16(1)); add(UInt16(2))
        add(rate); add(rate * 4); add(UInt16(4)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(bytes)
        for (l, r) in zip(sound.left, sound.right) {
            add(Int16(max(-1, min(1, l)) * 32767)); add(Int16(max(-1, min(1, r)) * 32767))
        }
        return data
    }

    // MARK: - Render Subcommand

    private static func runRender(_ args: [String]) {
        guard let opts = parseOptions(args, requireOut: true), let outDirPath = opts.outDir else { exit(2) }
        switch loadAndCompile(opts) {
        case let .ioError(msg):
            emitError(msg)
            exit(1)
        case let .refused(problems, fallback):
            var out: [String: Any] = ["ok": false, "problems": problems]
            if let fallback { out["fallback"] = fallback }
            emitJSON(out)
            return
        case let .success(definition, script):
            #if os(macOS)
            let outURL = URL(fileURLWithPath: outDirPath, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
            } catch {
                emitError("Could not create output directory \(outDirPath): \(error.localizedDescription)")
                exit(1)
            }

            let size = CGSize(width: opts.width, height: opts.height)
            // The player's own backend, so previews and recorded evidence show what plays.
            let backend = opts.backend ?? EffectFrameImage.playerBackend(script)
            var frameMetrics: [[String: Any]] = []
            var previousLumas: [Double]?
            var peakTime = 0.0
            var peakScore = -1.0
            let artwork = EffectImageQuality.artwork(script)
            let playback = EffectPlayback(script), still = EffectPlayback(artwork)

            // Sample full duration at `opts.step` for Q1/Q2/Q4a/Q4b frame metrics.
            let responses = buildResponses(script, opts: opts, size: size)
            var t = 0.0
            while !opts.picturesOnly, t <= script.playLength + 1e-9 {
                guard let image = renderCGImage(playback, at: t, size: size, scale: 1.0, lightMode: opts.lightMode, backend: backend,
                                                responses: responses, includeText: opts.gpuText),
                      let px = downsampleRGBA(image, width: metricWidth, height: metricHeight) else {
                    emitError("Failed to rasterize frame at t=\(t)")
                    exit(1)
                }
                let (metrics, lumas) = measurePixels(px, previous: previousLumas, time: t)
                previousLumas = lumas
                let score = metrics.energy + metrics.lit
                if score > peakScore {
                    peakScore = score
                    peakTime = t
                }
                let drawn = playback.frame(at: t)
                let (emojiHeightPx, emojiClipped) = measureEmojiFraming(drawn.script, at: drawn.time, size: size)
                var frame: [String: Any] = [
                    "t": round4(t),
                    "lit": round4(metrics.lit),
                    "energy": round4(metrics.energy),
                    "boxW": round4(metrics.boxWidth),
                    "boxH": round4(metrics.boxHeight),
                    "flat": round4(metrics.flat),
                    "motion": round4(metrics.motion),
                    "glyph": round4(glyphShare(drawn.script, at: drawn.time)),
                    "emojiHeightPx": round4(emojiHeightPx),
                    "emojiClipped": emojiClipped,
                ]
                // On a white page white is the page, so burned light is only measured on the dark one.
                if !opts.lightMode {
                    guard let bare = renderCGImage(still, at: t, size: size, scale: 1.0, lightMode: false, backend: backend),
                          let seen = EffectImageQuality.Pixels(image), let own = EffectImageQuality.Pixels(bare) else {
                        emitError("Failed to measure burned light at t=\(t)")
                        exit(1)
                    }
                    frame["burned"] = round4(EffectImageQuality.burned(seen, artwork: own))
                }
                frameMetrics.append(frame)
                t += opts.step
            }

            // Determine keyframe timestamps to export as PNGs.
            let keyTimes = selectKeyframeTimes(duration: script.playLength, count: opts.keyframes, explicit: opts.times, peakTime: peakTime)
            var exportedKeyframes: [[String: Any]] = []
            for (idx, kt) in keyTimes.enumerated() {
                guard let image = renderCGImage(playback, at: kt, size: size, scale: opts.scale, lightMode: opts.lightMode, backend: backend,
                                                responses: responses, includeText: opts.gpuText) else {
                    emitError("Failed to render keyframe \(idx) at t=\(kt)")
                    exit(1)
                }
                let filename = String(format: "frame_%02d.png", idx)
                let fileURL = outURL.appendingPathComponent(filename)
                guard writePNG(image, to: fileURL) else {
                    emitError("Failed to write PNG to \(fileURL.path)")
                    exit(1)
                }
                exportedKeyframes.append([
                    "index": idx,
                    "t": round4(kt),
                    "path": fileURL.path,
                ])
            }

            var report: [String: Any] = [
                "ok": true,
                "id": definition.id,
                "duration": round4(script.playLength),
                "seed": opts.seed, "variation": opts.variation,
                "theme": opts.lightMode ? "light" : "dark",
                "size": ["width": opts.width, "height": opts.height],
                "scale": opts.scale,
                "renderer": backend.rawValue,
                "budget": budgetJSON(script, size: size),
                "metrics": [
                    "duration": round4(script.playLength),
                    "peakTime": round4(peakTime),
                    "frames": frameMetrics,
                    "image": opts.picturesOnly ? [:] : imageJSON(script, artwork: artwork, size: size, backend: backend),
                ],
                "keyframes": exportedKeyframes,
            ]

            if opts.strip > 0 {
                // The brightest frame of a light page is the empty one, so there the sheet is evenly spaced.
                let even = (0..<opts.strip).map { script.playLength * (0.1 + 0.8 * Double($0) / Double(opts.strip - 1)) }
                let times = opts.lightMode ? even
                    : selectKeyframeTimes(duration: script.playLength, count: opts.strip, explicit: nil, peakTime: peakTime)
                let url = outURL.appendingPathComponent("strip.png")
                guard let sheet = contactSheet(times: times, size: size, draw: {
                    renderCGImage(playback, at: $0, size: size, scale: 1, lightMode: opts.lightMode, backend: backend)
                }), writePNG(sheet, to: url) else {
                    emitError("Failed to draw the strip")
                    exit(1)
                }
                report["strip"] = ["path": url.path, "times": times.map(round4)] as [String: Any]
            }

            let reportURL = outURL.appendingPathComponent("report.json")
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) {
                try? (data + Data("\n".utf8)).write(to: reportURL)
            }
            emitJSON(report)
            #else
            emitError("Rendering requires macOS.")
            exit(1)
            #endif
        }
    }

    // MARK: - Real Engine Rendering

    #if os(macOS)
    private static func buildResponses(_ script: EffectScript, opts: Options, size: CGSize) -> [EffectInteraction.Response] {
        guard !opts.interacts.isEmpty else { return [] }
        var counts: [EffectInteraction.Gesture: Int] = [:]
        var out: [EffectInteraction.Response] = []
        for req in opts.interacts {
            guard let interaction = script.interactions.first(where: { $0.gesture == req.gesture }) else { continue }
            let count = counts[req.gesture, default: 0]
            guard count < interaction.limit else { continue }
            counts[req.gesture] = count + 1
            out.append(interaction.respond(at: CGPoint(x: req.x, y: req.y), strength: req.strength, start: req.time,
                                           index: out.count, seed: script.seed, size: size, tier: script.tier))
        }
        return out
    }

    /// The frame `play` seconds after the start.
    private static func renderCGImage(_ show: EffectPlayback, at play: Double, size: CGSize, scale: Double, lightMode: Bool,
                                      backend: EffectBackend, responses: [EffectInteraction.Response] = [],
                                      includeText: Bool = false) -> CGImage? {
        let (script, time) = show.frame(at: play)
        return renderCGImage(script, at: time, size: size, scale: scale, lightMode: lightMode, backend: backend,
                             responses: responses, includeText: includeText)
    }

    private static func renderCGImage(_ script: EffectScript, at time: Double, size: CGSize, scale: Double, lightMode: Bool,
                                      backend: EffectBackend, optionalPasses: Bool = true,
                                      responses: [EffectInteraction.Response] = [], includeText: Bool = false) -> CGImage? {
        EffectFrameImage.render(script, at: time, size: size, scale: scale, lightMode: lightMode, backend: backend,
                                optionalPasses: optionalPasses, responses: responses, includeText: includeText)
    }

    /// How soft the emoji are as the player draws them, and how far they jump between frames (`EffectImageQuality`). The same
    /// on every page, since it looks at the emoji alone.
    private static func imageJSON(_ script: EffectScript, artwork: EffectScript, size: CGSize, backend: EffectBackend) -> [String: Any] {
        func edge(at time: Double, scale: Double, backend: EffectBackend) -> Double? {
            // Without its streak: a fast emoji is soft on purpose.
            renderCGImage(artwork, at: time, size: size, scale: scale, lightMode: false, backend: backend, optionalPasses: false)
                .flatMap(EffectImageQuality.Pixels.init).flatMap(EffectImageQuality.edgeWidth)
        }
        // Each moment as the player draws it, at the screen's full resolution (the quality governor's `sharp`), and with the
        // largest emoji as large as its own artwork. Canvas draws the last, so that a change to the compositor cannot move what
        // it is measured against.
        let edges = [0.2, 0.35, 0.5, 0.65, 0.8].compactMap { share -> (usual: Double, full: Double, points: Double)? in
            let time = script.duration * share, height = measureEmojiFraming(script, at: time, size: size).0
            guard height > 40, let drawn = edge(at: time, scale: EffectBackend.maximumScale, backend: backend),
                  let full = edge(at: time, scale: EffectImageQuality.screenScale, backend: backend),
                  let own = edge(at: time, scale: EffectImageQuality.artworkBox / height, backend: .canvas) else { return nil }
            return (EffectImageQuality.softness(drawn: drawn, scale: EffectBackend.maximumScale, own: own),
                    EffectImageQuality.softness(drawn: full, scale: EffectImageQuality.screenScale, own: own), drawn / EffectBackend.maximumScale)
        }
        func middle(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        var out: [String: Any] = [
            "steps": EffectImageQuality.steps(script, size: size, least: leastStep).map {
                ["character": $0.character, "t": round4($0.time), "points": round4($0.points)] as [String: Any]
            },
        ]
        if !edges.isEmpty {
            out["softness"] = round4(middle(edges.map(\.usual)))
            out["softnessFull"] = round4(middle(edges.map(\.full)))
            // The same edges on their own, in points: what the ratio rests on.
            out["edgePoints"] = round4(middle(edges.map(\.points)))
        }
        return out
    }

    private static func downsampleRGBA(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &out,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return out
    }

    /// Moments of a show on one sheet, six to a row, each with its time: motion, framing and dead air show at a glance.
    private static func contactSheet(times: [Double], size: CGSize, draw: (Double) -> CGImage?) -> CGImage? {
        let columns = min(6, times.count), rows = (times.count + columns - 1) / columns
        let cellWidth = 200, cellHeight = Int((200 * size.height / size.width).rounded()), gap = 4
        let width = columns * (cellWidth + gap) - gap, height = rows * (cellHeight + gap) - gap
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.setFillColor(CGColor(gray: 0.35, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 13, nil)
        for (index, time) in times.enumerated() {
            guard let image = draw(time) else { return nil }
            let x = (index % columns) * (cellWidth + gap), y = height - (index / columns) * (cellHeight + gap) - cellHeight
            context.draw(image, in: CGRect(x: x, y: y, width: cellWidth, height: cellHeight))
            // A dark plate, so the time reads on a light page too.
            context.setFillColor(CGColor(gray: 0, alpha: 0.6))
            context.fill(CGRect(x: x, y: y + cellHeight - 20, width: 48, height: 20))
            let attributes = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: 1, alpha: 1)] as CFDictionary
            guard let text = CFAttributedStringCreate(nil, String(format: "%.2f", time) as CFString, attributes) else { return nil }
            context.textPosition = CGPoint(x: x + 6, y: y + cellHeight - 15)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        return context.makeImage()
    }

    private static func writePNG(_ image: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
    #endif

    // MARK: - Metrics (aligned with EffectFrameMetricsTests & visual-gates.mjs)

    private struct PixelMetrics {
        var lit: Double
        var energy: Double
        var boxWidth: Double
        var boxHeight: Double
        var flat: Double
        var motion: Double
    }

    private static func luma(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double {
        0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
    }

    private static func measurePixels(_ px: [UInt8], previous: [Double]?, time: Double) -> (PixelMetrics, [Double]) {
        let width = metricWidth, height = metricHeight
        let count = width * height
        var lumas = [Double](repeating: 0, count: count)
        var lit = 0, sum = 0.0, minX = width, maxX = -1, minY = height, maxY = -1
        var colours: [Int: Int] = [:]
        for i in 0..<count {
            let r = px[i * 4], g = px[i * 4 + 1], b = px[i * 4 + 2]
            let y = luma(r, g, b)
            lumas[i] = y
            sum += y
            guard y > 24 else { continue }
            lit += 1
            let x = i % width, row = i / width
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, row); maxY = max(maxY, row)
            colours[Int(r >> 4) << 8 | Int(g >> 4) << 4 | Int(b >> 4), default: 0] += 1
        }
        var motion = 0.0
        if let previous {
            for i in 0..<count { motion += abs(lumas[i] - previous[i]) }
        }
        let metrics = PixelMetrics(
            lit: Double(lit) / Double(count),
            energy: sum / Double(count) / 255.0,
            boxWidth: maxX < 0 ? 0 : Double(maxX - minX + 1) / Double(width),
            boxHeight: maxY < 0 ? 0 : Double(maxY - minY + 1) / Double(height),
            flat: Double(colours.values.max() ?? 0) / Double(count),
            motion: previous == nil ? 0 : motion / Double(count) / 255.0
        )
        return (metrics, lumas)
    }

    private static func glyphShare(_ script: EffectScript, at time: Double) -> Double {
        var glyph = 0.0, all = 0.0
        for particle in script.back + script.light + script.front where particle.delay <= time && time < particle.delay + particle.life {
            let area = particle.size * particle.size
            all += area
            if particle.kind == .glyph || particle.kind == .emblem { glyph += area }
        }
        return all == 0 ? 0 : glyph / all
    }

    /// Computes Halo Emoji Q4b metrics at `time`: max visible native emoji pixel height and whether any visible
    /// character's bounding box clips outside the stage bounds.
    private static func measureEmojiFraming(_ script: EffectScript, at time: Double, size: CGSize) -> (Double, Bool) {
        guard !script.characters.isEmpty else { return (0, false) }
        let stageScale = min(size.width, size.height) / EffectLimits.designWidth
        let baseSide = emojiBaseDesignSize * stageScale
        let camera = EffectCameraPose(script.camera, at: time, size: size)
        var maxHeight = 0.0
        var clipped = false
        for track in script.characters {
            guard let pose = track.pose(at: time), pose.opacity > 0.05 else { continue }
            let w = baseSide * abs(pose.scaleX)
            let h = baseSide * abs(pose.scaleY)
            maxHeight = max(maxHeight, h * camera.zoom)
            let minX = pose.x * size.width - w * pose.anchorX, minY = pose.y * size.height - h * pose.anchorY
            // The frame the reader sees is the camera's, so the corners are measured after it.
            for corner in [(minX, minY), (minX + w, minY), (minX, minY + h), (minX + w, minY + h)] {
                let seen = camera.project(CGPoint(x: corner.0, y: corner.1), size: size)
                if seen.x < -1 || seen.x > size.width + 1 || seen.y < -1 || seen.y > size.height + 1 { clipped = true }
            }
        }
        return (maxHeight, clipped)
    }

    private static func selectKeyframeTimes(duration: Double, count: Int, explicit: [Double]?, peakTime: Double) -> [Double] {
        if let explicit, !explicit.isEmpty {
            return explicit.map { min(max($0, 0), duration) }
        }
        let n = max(1, count)
        if n == 1 { return [peakTime] }
        var times: [Double] = []
        let start = duration * 0.1
        let end = duration * 0.9
        for i in 0..<n {
            let frac = Double(i) / Double(n - 1)
            times.append(start + (end - start) * frac)
        }
        // Replace the closest sample with peakTime so the peak moment is always captured.
        if let closest = times.enumerated().min(by: { abs($0.element - peakTime) < abs($1.element - peakTime) })?.offset {
            times[closest] = peakTime
        }
        return times.sorted()
    }

    // MARK: - Output Helpers

    private static func round4(_ v: Double) -> Double { (v * 10_000).rounded() / 10_000 }

    private static func emitJSON(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else {
            fputs("{\"ok\":false,\"problems\":[\"Failed to serialize JSON output\"]}\n", stdout)
            return
        }
        fputs(text + "\n", stdout)
    }

    private static func emitError(_ message: String) {
        emitJSON(["ok": false, "problems": [message]])
    }
}
