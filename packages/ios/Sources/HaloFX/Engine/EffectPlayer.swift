import SwiftUI

/// Plays one show of the Halo Effects Engine, full-screen over the timeline or inline in a card or a preview:
/// whatever frame it is given. The engine's parts, all in this folder:
///
/// - `EffectRegistry`: effect ID → choreography (`Library/`), composed on an `EffectStage` into an `EffectScript`.
/// - `EffectRenderer`: draws the script's frame at a time, in one `Canvas`.
/// - `EffectAudioEngine`, `EffectHapticsEngine`: the script's cues as sound and buzz.
/// - This view: builds the script off the main thread, starts the picture, sound and haptics at the same moment, and ends,
///   stops and releases them all when the show is over or the view goes away (`onFinished` runs once in both cases).
///
/// Which show plays, when, and how often is decided by the app (`EffectPlaybackCoordinator` in FeatureTimeline).
/// Cost: one `Canvas` drawn asynchronously with closed-form motion (no views or state per particle); at most
/// `maximumDuration`; Low Power Mode thins the particles. Never hit-testable. The caller doesn't show it with Reduce Motion.
public struct EffectPlayer: View {
    /// How big the show is (`EffectIntensity` on the wire).
    public enum Intensity: Sendable, Equatable, CaseIterable { case subtle, normal, epic }

    nonisolated public static let maximumDuration: TimeInterval = 5

    private let effect: String
    private let seed: UInt64
    private let intensity: Intensity
    private let message: String?
    private let sound: Bool
    private let haptics: Bool
    private let onFinished: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.effectScreenPassSource) private var screenPasses
    @State private var show: Show?
    @State private var stageSize: StageSize?
    @State private var finished = false

    private struct Show {
        let script: EffectScript
        let start: Date
        let size: CGSize
    }

    /// Rounded container size that keys `.task(id:)` so a show rebuilds if layout settles after an initial transient pass
    /// (for example inside a presenting `.sheet` + `NavigationStack`) without restarting on sub-pixel jitter.
    struct StageSize: Equatable, Sendable {
        let width: Int
        let height: Int

        var cgSize: CGSize { CGSize(width: width, height: height) }

        /// Returns the updated stage size for `size`, ignoring degenerate pre-layout sizes (`< 2pt`) and `< 4pt` jitter.
        static func resolved(from size: CGSize, previous: StageSize?) -> StageSize? {
            guard size.width.isFinite, size.height.isFinite, size.width >= 2, size.height >= 2 else { return previous }
            let candidate = StageSize(width: Int(size.width.rounded()), height: Int(size.height.rounded()))
            if let previous,
               abs(previous.width - candidate.width) < 4,
               abs(previous.height - candidate.height) < 4 {
                return previous
            }
            return candidate
        }
    }

    /// `effect` is an `EffectRegistry` ID (an unknown one finishes at once); `seed` and `intensity` make the show repeatable;
    /// `message` optionally forms text on screen out of the effect's elements (nil = original show unchanged);
    /// `sound` and `haptics` false keep it silent or still (the reader's settings, previews, tests).
    public init(effect: String, seed: UInt64, intensity: Intensity = .normal, message: String? = nil, sound: Bool = true,
                haptics: Bool = true, onFinished: @escaping () -> Void) {
        self.effect = effect
        self.seed = seed
        self.intensity = intensity
        self.message = message
        self.sound = sound
        self.haptics = haptics
        self.onFinished = onFinished
    }

    public var body: some View {
        Color.clear
            .overlay {
                if let show {
                    TimelineView(.animation) { timeline in
                        // Script time: the show's clock through its timeline's remap (identity unless remapped).
                        let t = show.script.timeline.scriptTime(at: timeline.date.timeIntervalSince(show.start))
                        EffectPassLayer(passes: show.script.passes, time: t, size: show.size) {
                            Canvas(rendersAsynchronously: true) { context, size in
                                EffectRenderer.draw(show.script, at: t, in: &context, size: size, lightMode: colorScheme == .light)
                            }
                        }
                    }
                }
            }
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                let next = StageSize.resolved(from: newSize, previous: stageSize)
                if next != stageSize {
                    show = nil
                    stageSize = next
                }
            }
            .task(id: stageSize) {
                guard let stageSize else { return }
                await run(size: stageSize.cgSize)
            }
            .onDisappear { finishOnce() }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func finishOnce() {
        guard !finished else { return }
        finished = true
        onFinished()
    }

    private func run(size: CGSize) async {
        let effect = effect, seed = seed, intensity = intensity, message = message
        let density = ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.55 : 1
        // Critical heat plays no show, as with Reduce Motion; otherwise the tier comes from the device and its state.
        guard let tier = EffectQuality.tier(for: .current) else { finishOnce(); return }
        let script = await Self.build(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message,
                                      tier: tier)
        #if os(iOS)
        let audio = sound && !Task.isCancelled ? await EffectAudioEngine(script: script) : nil
        let buzz = haptics && !Task.isCancelled ? EffectHapticsEngine(script: script) : nil
        #endif
        if !Task.isCancelled, script.duration > 0 {
            let start = Date.now
            show = Show(script: script, start: start, size: size)
            screenPasses?.publish(script, start: start)
            #if os(iOS)
            audio?.play()
            buzz?.play()
            #endif
            try? await Task.sleep(for: .seconds(script.duration))  // best-effort: a cancelled show just ends
        }
        let cancelled = Task.isCancelled
        screenPasses?.clear()
        #if os(iOS)
        buzz?.stop()
        if let audio {
            if cancelled {
                audio.stop()
            } else {
                // Let the last echo ring out after the picture ends, even though this view is going away.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    audio.stop()
                }
            }
        }
        #endif
        // Only finish on natural completion here; dismissal fires `finishOnce()` via `onDisappear`, whereas a layout-size
        // update cancels and restarts this task without ending the show.
        if !cancelled { finishOnce() }
    }

    /// Builds the script off the main thread (a few hundred particles: well under a frame, but never on the main actor).
    @concurrent nonisolated private static func build(effect: String, seed: UInt64, size: CGSize, intensity: Intensity,
                                                      density: Double, message: String?, tier: EffectTier) async -> EffectScript {
        EffectScript(effect: effect, seed: seed, size: size, intensity: intensity, density: density, message: message, tier: tier)
    }
}
