#if os(iOS)
import AVFoundation
import CoreHaptics
import Foundation
import HaloFXAudio
import HaloFXCore
import HaloFXHaptics
import HaloFXLibrary
import HaloFXRuntime
import HaloFXVisual

/// What the device acceptance run of `tools/device-harness` needs to see. Diagnostics only: nothing here plays a show.
extension HaloFXProfiler {
    /// Called when a show's engines have been started: host time of show time 0, and whether sound and touch were made.
    @MainActor public static func observeStarts(_ body: ((_ origin: Double, _ sound: Bool, _ touch: Bool) -> Void)?) {
        ExperienceSession.onAnyStart = body
    }

    /// Hears every show's mixed output digitally, before the speaker: buffers with the host time they are played at.
    @MainActor public static func observeOutput(_ body: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)?) {
        EffectAudioEngine.onAnyOutput = body
    }

    /// The sound of `effect` as synthesised, left channel, first sample at show time 0.
    @MainActor public static func synthesised(_ effect: String, seed: UInt64 = 42, size: CGSize = stage, library: EffectLibrary) async -> (rate: Double, left: [Float]) {
        let script = script(effect, seed: seed, size: size, library: library)
        return (EffectSynth.sampleRate, await EffectSynth.showOffMain(script).channels.left)
    }

    /// `base` with more recipes in it, for timing what no library ships (probes, drafts). Throws what makes one unplayable.
    public static func library(_ base: EffectLibrary, adding recipes: [Data]) throws -> EffectLibrary {
        var library = base
        for data in recipes { try library.register(EffectRecipeReader.readAny(data).get()) }
        return library
    }

    /// Milliseconds to build the plan of `effect`, as happens once per send (median of `rounds`), and what its tracks hold.
    @MainActor public static func build(_ effect: String, library: EffectLibrary, rounds: Int = 15) -> (ms: Double, particles: Int, trackSamples: Int) {
        var cost: EffectCost?
        let times = (0..<rounds).map { _ -> Double in
            let start = DispatchTime.now().uptimeNanoseconds
            let script = script(effect, seed: 42, size: stage, library: library)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
            cost = .measure(script, screen: stage)
            return ms
        }
        return (times.sorted()[rounds / 2], cost?.peakParticles ?? 0, cost?.trackSamples ?? 0)
    }

    /// The same script `EffectPlayer` builds for this seed on a full-quality device.
    private static func script(_ effect: String, seed: UInt64, size: CGSize, library: EffectLibrary) -> EffectScript {
        let variation = EffectVariation.resolve(effect: effect, seed: seed, library: library)
        return EffectScript(effect: effect, seed: seed, size: size, glyphs: CoreTextGlyphRasterizer(), tier: .high,
                            variation: variation, in: library)
    }

    /// Touch as authored, and as the events Core Haptics is given (without the curves of swells).
    @MainActor public static func touch(_ effect: String, seed: UInt64 = 42, size: CGSize = stage, library: EffectLibrary)
        -> (authored: [[String: Any]], cues: [[String: Any]], events: [CHHapticEvent], duration: Double) {
        let script = script(effect, seed: seed, size: size, library: library)
        return (script.haptics.map { ["t": $0.time, "kind": "\($0.kind)", "intensity": $0.intensity, "duration": $0.duration, "sharpness": $0.sharpness] },
                script.cues.map { ["t": $0.time, "kind": "\($0.kind)", "intensity": $0.intensity] },
                EffectHapticsEngine.events(for: script), script.duration)
    }

    /// The patterns Core Haptics is given for touches with curves, `scale` times as strong.
    @MainActor public static func curvedTouch(_ effect: String, scale: Double, library: EffectLibrary) -> [CHHapticPattern] {
        script(effect, seed: 42, size: stage, library: library).haptics.filter { $0.feel != nil }
            .compactMap { try? EffectHapticsEngine.pattern(for: $0, scale: Float(scale)) }
    }

    /// A hash of each frame's pixels, drawn in the order of `times` on the player's backend.
    @MainActor public static func frameHashes(_ effect: String, seed: UInt64 = 42, times: [Double], library: EffectLibrary) -> [Int] {
        let script = script(effect, seed: seed, size: stage, library: library)
        let backend = EffectFrameImage.playerBackend(script)
        return times.map { time in
            guard let image = EffectFrameImage.render(script, at: time, size: stage, scale: 1, lightMode: false, backend: backend),
                  let data = image.dataProvider?.data as Data? else { return 0 }
            // FNV-1a: the same in every process, unlike `Hasher`.
            return Int(truncatingIfNeeded: data.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 })
        }
    }

    /// Where the GPU time of `effect`'s most expensive frame goes: that frame drawn whole and with one part left out at a
    /// time, in milliseconds (median of `rounds`, parts interleaved, GPU kept busy so its clock holds still).
    @MainActor public static func gpuParts(_ effect: String, seed: UInt64 = 42, library: EffectLibrary, rounds: Int = 7) -> (time: Double, parts: [String: Double])? {
        guard let compositor = EffectMetalCompositor.shared else { return nil }
        let full = script(effect, seed: seed, size: stage, library: library)
        func cost(_ script: EffectScript, _ time: Double) -> Double {
            guard let target = compositor.gpu.texture(width: 780, height: 1688, format: EffectMetalCompositor.outputFormat, usage: [.renderTarget, .shaderRead]),
                  let buffer = compositor.gpu.queue.makeCommandBuffer() else { return 0 }
            defer { compositor.gpu.recycle(target) }
            let used = compositor.encode(script, at: time, size: stage, scale: 2, into: target, commandBuffer: buffer)
            buffer.commit()
            buffer.waitUntilCompleted()
            used.recycle(to: compositor.gpu)
            return (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
        }
        let times = (1..<40).map { Double($0) / 40 * full.duration }
        for time in times { _ = cost(full, time) }
        let peak = times.map { t in (t, min(cost(full, t), cost(full, t))) }.max { $0.1 < $1.1 }!.0
        func without(_ change: (inout EffectScript) -> Void) -> EffectScript { var s = full; change(&s); return s }
        let variants: [(String, EffectScript)] = [
            ("full", full), ("characters", without { $0.characters = [] }),
            ("looks", without { for i in $0.characters.indices { $0.characters[i].looks = [] } }),
            ("ghosts", without { for i in $0.characters.indices { $0.characters[i].ghost = nil } }),
            ("lights", without { $0.lights = [] }), ("back", without { $0.back = [] }), ("light", without { $0.light = [] }),
            ("front", without { $0.front = [] }), ("passes", without { $0.passes = [] }),
            ("glyphs", without { $0.front.removeAll { $0.kind == .glyph }; $0.back.removeAll { $0.kind == .glyph }; $0.light.removeAll { $0.kind == .glyph } }),
        ]
        var samples: [String: [Double]] = [:]
        for _ in 0..<rounds { for (name, script) in variants { samples[name, default: []].append(cost(script, peak)) } }
        return (peak, samples.mapValues { $0.sorted()[rounds / 2] })
    }

    /// Compares peak-frame Metal GPU time (ms) across 2x full quality, 2x simplified (`optionalPasses: false`, skipping
    /// rolling smoke's finer noise/lapping and shutter streaks), and 3x full quality (ADR-0043).
    @MainActor public static func gpuCompare(_ effect: String, seed: UInt64 = 42, library: EffectLibrary, rounds: Int = 7)
        -> (time: Double, scale2Full: Double, scale2Simple: Double, scale3Full: Double)? {
        guard let compositor = EffectMetalCompositor.shared,
              let target2 = compositor.gpu.texture(width: 780, height: 1688, format: EffectMetalCompositor.outputFormat, usage: [.renderTarget, .shaderRead]),
              let target3 = compositor.gpu.texture(width: 1170, height: 2532, format: EffectMetalCompositor.outputFormat, usage: [.renderTarget, .shaderRead])
        else { return nil }
        defer {
            compositor.gpu.recycle(target2)
            compositor.gpu.recycle(target3)
        }
        let full = script(effect, seed: seed, size: stage, library: library)
        func cost(at time: Double, scale: Double, optionalPasses: Bool, target: any MTLTexture) -> Double {
            guard let buffer = compositor.gpu.queue.makeCommandBuffer() else { return 0 }
            let used = compositor.encode(full, at: time, size: stage, scale: scale, optionalPasses: optionalPasses,
                                         into: target, commandBuffer: buffer)
            buffer.commit()
            buffer.waitUntilCompleted()
            used.recycle(to: compositor.gpu)
            return (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
        }
        let times = (1..<40).map { Double($0) / 40 * full.duration }
        for time in times { _ = cost(at: time, scale: 2, optionalPasses: true, target: target2) }
        let peak = times.map { t in (t, min(cost(at: t, scale: 2, optionalPasses: true, target: target2),
                                            cost(at: t, scale: 2, optionalPasses: true, target: target2))) }.max { $0.1 < $1.1 }!.0
        var s2Full: [Double] = [], s2Simple: [Double] = [], s3Full: [Double] = []
        for _ in 0..<rounds {
            s2Full.append(cost(at: peak, scale: 2, optionalPasses: true, target: target2))
            s2Simple.append(cost(at: peak, scale: 2, optionalPasses: false, target: target2))
            s3Full.append(cost(at: peak, scale: 3, optionalPasses: true, target: target3))
        }
        let mid = rounds / 2
        return (peak, s2Full.sorted()[mid], s2Simple.sorted()[mid], s3Full.sorted()[mid])
    }
}
#endif
