import SwiftUI
import HaloFXCore
import HaloFXLibrary
import HaloFXRuntime
import HaloFXVisual

/// Plays one show of the Halo Effects Engine, full-screen over the timeline or inline in a card or a preview:
/// whatever frame it is given. The engine's parts, all in this folder:
///
/// - `EffectLibrary`: effect ID → choreography (`Library/`) or recipe, composed on an `EffectStage` into an `EffectScript`.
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
    public typealias Intensity = EffectIntensity

    nonisolated public static let maximumDuration: TimeInterval = EffectLimits.maximumDuration

    private let effect: String
    private let seed: UInt64
    private let variationVersion: Int
    private let intensity: Intensity
    private let message: String?
    private let preferences: EffectSensoryPreferences
    private let interactive: Bool
    private let library: EffectLibrary
    private let configuration: HaloFXConfiguration
    private let governor: HaloFXQualityGovernor?
    private let onFinished: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.effectScreenPassSource) private var screenPasses
    @State private var session = ExperienceSession()
    @State private var stageSize: StageSize?
    @State private var finished = false
    @State private var press: Press?
    /// Set when the Metal surface declines a show (GPU errors or a stall): the rest of the show draws on Canvas.
    @State private var metalDeclined = false
    /// Each drawn frame's work, for the quality governor.
    @State private var meter = EffectFrameMeter()

    /// A finger on an interactive experience: where and when it went down, and when the last drag response was made.
    private struct Press {
        package let start: Date
        package let location: CGPoint
        package var lastDrag: Date?
        package var dragged = false
    }

    /// Rounded container size that keys `.task(id:)` so a show rebuilds if layout settles after an initial transient pass
    /// (for example inside a presenting `.sheet` + `NavigationStack`) without restarting on sub-pixel jitter.
    package struct StageSize: Equatable, Sendable {
        package let width: Int
        package let height: Int

        package var cgSize: CGSize { CGSize(width: width, height: height) }

        /// Returns the updated stage size for `size`, ignoring degenerate pre-layout sizes (`< 2pt`) and `< 4pt` jitter.
        package static func resolved(from size: CGSize, previous: StageSize?) -> StageSize? {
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

    /// `effect` is a preset id (`EffectLibrary.standard`; an unknown one finishes at once); `seed` and `intensity` make the show repeatable;
    /// `message` optionally forms text on screen out of the effect's elements (nil = original show unchanged);
    /// `sound` and `haptics` false keep it silent or still (the reader's settings, previews, tests).
    public init(effect: String, seed: UInt64, intensity: Intensity = .normal, message: String? = nil, sound: Bool = true,
                haptics: Bool = true, onFinished: @escaping () -> Void) {
        self.init(effect: effect, seed: seed, intensity: intensity, message: message,
                  preferences: EffectSensoryPreferences(sound: sound, haptics: haptics), onFinished: onFinished)
    }

    /// The full form: the reader's sensory `preferences` (each modality independent; see `EffectSensoryPreferences`),
    /// `interactive` to let gestures reach an experience that defines interactions (otherwise touches pass through), the
    /// `library` `effect` is looked up in, the engine `configuration`, and the quality `governor` whose state spans shows
    /// (`HaloFXQualityGovernor.shared` when nil; `HaloFXEngine` passes its own).
    /// `variation` is the variation version the message names (`HaloEmojiMessageEffect.variation`); a message replays with
    /// exactly its own, so the same message is the same show on every device and every replay (ADR-0031).
    public init(effect: String, seed: UInt64, variation: Int = HaloEmojiMessageEffect.currentVariation,
                intensity: Intensity = .normal, message: String? = nil,
                preferences: EffectSensoryPreferences, interactive: Bool = false, library: EffectLibrary = .standard,
                configuration: HaloFXConfiguration = .default, governor: HaloFXQualityGovernor? = nil,
                onFinished: @escaping () -> Void) {
        self.effect = effect
        self.seed = seed
        variationVersion = variation
        self.intensity = intensity
        self.message = message
        self.preferences = preferences
        self.interactive = interactive
        self.library = library
        self.configuration = configuration
        self.governor = governor
        self.onFinished = onFinished
    }

    private var quality: HaloFXQualityGovernor { governor ?? .shared }

    public var body: some View {
        let accepting = interactive && session.show.map { !$0.script.interactions.isEmpty } == true
        let settings = quality.settings
        Color.clear
            .overlay {
                if let show = session.show, let visual = session.visual {
                    let _ = EffectRenderer.prewarmCharacters(in: show.script)
                    // The governor's frame rate (ADR-0020): a lower rate drops frames without shifting time, sound or haptics.
                    TimelineView(AnimationTimelineSchedule(minimumInterval: settings.frameRate >= 120 ? nil : 1 / Double(settings.frameRate + 1),
                                                           paused: session.isPaused)) { _ in
                        let showTime = session.clock.showTime()
                        let _ = meter.take().map { quality.record(frameMilliseconds: $0) }
                        switch visual {
                        case .full:
                            // Script time: the show's clock through its timeline's remap (identity unless remapped).
                            let t = show.script.timeline.scriptTime(at: showTime)
                            let passes = passes(show.script, settings)
                            let backend = backend(for: show.script, passes: passes)
                            #if canImport(Metal)
                            if backend == .compositor {
                                compositorPicture(show.script, at: t, showTime: showTime, settings: settings)
                            } else {
                                EffectPassLayer(passes: passes, time: t, size: show.size, camera: show.script.camera) {
                                    picture(show.script, at: t, showTime: showTime, settings: settings, backend: backend)
                                }
                            }
                            #else
                            EffectPassLayer(passes: passes, time: t, size: show.size, camera: show.script.camera) {
                                picture(show.script, at: t, showTime: showTime, settings: settings, backend: backend)
                            }
                            #endif
                        case .reduced:
                            Canvas(rendersAsynchronously: true) { context, size in
                                EffectRenderer.draw(show.poster, at: show.posterTime, in: &context, size: size,
                                                    lightMode: colorScheme == .light)
                            }
                            .modifier(EffectCameraSlot(camera: show.poster.camera, time: show.posterTime, size: show.size))
                            .opacity(ExperienceSession.stillOpacity(at: showTime, duration: show.script.duration))
                        }
                    }
                }
            }
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                let next = StageSize.resolved(from: newSize, previous: stageSize)
                if next != stageSize {
                    session = ExperienceSession()
                    metalDeclined = false
                    stageSize = next
                }
            }
            .task(id: stageSize) {
                guard let stageSize else { return }
                quality.thermal(ProcessInfo.processInfo.thermalState)
                quality.showStarted()
                defer { quality.showEnded() }
                let completed = await session.run(effect: effect, seed: seed, intensity: intensity, message: message,
                                                  size: stageSize.cgSize, preferences: preferences,
                                                  system: .current(reduceMotion: reduceMotion), screenPasses: screenPasses,
                                                  variationVersion: variationVersion, library: library)
                // Only finish on natural completion here; dismissal fires `finishOnce()` via `onDisappear`, whereas a
                // layout-size update cancels and restarts this task without ending the show.
                if completed { finishOnce() }
            }
            .onChange(of: preferences) { _, value in
                session.update(preferences: value, system: .current(reduceMotion: reduceMotion))
            }
            .onChange(of: reduceMotion) { _, value in
                session.update(preferences: preferences, system: .current(reduceMotion: value))
            }
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                quality.thermal(ProcessInfo.processInfo.thermalState)
            }
            .onChange(of: scenePhase) { _, phase in
                // Control Center or a system alert over the app: every modality holds on the shared clock.
                if phase == .active { session.resume() } else { session.pause() }
            }
            .gesture(interaction, isEnabled: accepting)
            .onDisappear { finishOnce() }
            .allowsHitTesting(accepting)
            .accessibilityHidden(true)
    }

    /// The Light & Surface passes drawn at this quality level (identity passes always).
    private func passes(_ script: EffectScript, _ settings: EffectQualitySettings) -> [EffectPass] {
        script.passes.filter { $0.identity || settings.optionalPasses }
    }

    /// What draws this show now: Canvas for the rest of the show once a Metal surface has declined it.
    private func backend(for script: EffectScript, passes: [EffectPass]) -> EffectBackend {
        #if canImport(Metal)
        .pick(script, passes: passes, allowsMetal: configuration.allowsMetal && !metalDeclined,
              compositorAvailable: EffectMetalCompositor.shared != nil, softFillAvailable: EffectMetalRenderer.shared != nil)
        #else
        .canvas
        #endif
    }

    /// Unified Metal offscreen HDR compositor path (Phase 2): all layers, emoji characters, distortion and colour passes
    /// and bloom in one `CAMetalLayer`, for shows it has every shape for (`EffectBackend`).
    #if canImport(Metal)
    @ViewBuilder
    private func compositorPicture(_ script: EffectScript, at t: Double, showTime: Double, settings: EffectQualitySettings) -> some View {
        let light = colorScheme == .light
        let responses = session.responses
        let density = settings.density, meter = meter
        ZStack {
            EffectCompositorSurface(
                script: script,
                time: t,
                lightMode: light,
                density: density,
                optionalPasses: settings.optionalPasses,
                fallsBackOverBudget: configuration.metalFallsBackOverBudget,
                renderScale: settings.renderScale,
                onStats: { stats in stats.latest.map(meter.gpu) }
            ) { _ in
                metalDeclined = true
            }
            if !script.textParticles.isEmpty || !responses.isEmpty {
                Canvas(rendersAsynchronously: true) { context, size in
                    if !script.textParticles.isEmpty {
                        var message = context
                        EffectRenderer.drawMessage(script, at: t, in: &message, size: size)
                    }
                    for response in responses {
                        EffectRenderer.draw(response.script, at: showTime - response.start, in: &context, size: size,
                                            lightMode: light, density: density)
                    }
                }
            }
        }
    }
    #endif

    /// The picture inside the pass layer: one Canvas or, for `.softFill`, the Metal layer (backdrop, screen flashes, back
    /// and light layers) under a Canvas with the rest (same back-to-front order).
    @ViewBuilder
    private func picture(_ script: EffectScript, at t: Double, showTime: Double, settings: EffectQualitySettings,
                         backend: EffectBackend) -> some View {
        let light = colorScheme == .light
        let responses = session.responses
        let density = settings.density, meter = meter
        #if canImport(Metal)
        if backend == .softFill {
            ZStack {
                GeometryReader { proxy in
                    EffectMetalSurface(plan: .build(script, at: t, size: proxy.size, lightMode: light, density: density),
                                       fallsBackOverBudget: configuration.metalFallsBackOverBudget,
                                       renderScale: settings.renderScale,
                                       onStats: { stats in stats.latest.map(meter.gpu) }) { _ in
                        metalDeclined = true
                    }
                }
                Canvas(rendersAsynchronously: true) { context, size in
                    meter.measure {
                        EffectRenderer.draw(script, at: t, in: &context, size: size, lightMode: light, part: .above, density: density)
                        for response in responses {
                            EffectRenderer.draw(response.script, at: showTime - response.start, in: &context, size: size, lightMode: light,
                                                density: density)
                        }
                    }
                }
            }
        } else {
            canvasPicture(script, at: t, showTime: showTime, lightMode: light, responses: responses, density: density,
                      optionalPasses: settings.optionalPasses)
        }
        #else
        canvasPicture(script, at: t, showTime: showTime, lightMode: light, responses: responses, density: density,
                      optionalPasses: settings.optionalPasses)
        #endif
    }

    private func canvasPicture(_ script: EffectScript, at t: Double, showTime: Double, lightMode: Bool,
                               responses: [EffectInteraction.Response], density: Double, optionalPasses: Bool) -> some View {
        let meter = meter
        return Canvas(rendersAsynchronously: true) { context, size in
            meter.measure {
                EffectRenderer.draw(script, at: t, in: &context, size: size, lightMode: lightMode, density: density,
                                    optionalPasses: optionalPasses)
                for response in responses {
                    EffectRenderer.draw(response.script, at: showTime - response.start, in: &context, size: size, lightMode: lightMode,
                                        density: density)
                }
            }
        }
    }

    /// One drag recogniser reads all three gestures: a short still press is a tap, a long still press a long press (its
    /// length the strength), and movement a drag (responses every 60 ms along the path, speed the strength).
    private var interaction: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let now = Date.now
                guard var current = press else {
                    press = Press(start: now, location: value.startLocation)
                    return
                }
                let moved = hypot(value.translation.width, value.translation.height)
                if moved > 10 {
                    current.dragged = true
                    if now.timeIntervalSince(current.lastDrag ?? .distantPast) > 0.06 {
                        let speed = hypot(value.velocity.width, value.velocity.height)
                        session.interact(.drag, at: value.location, strength: min(1, speed / 1500))
                        current.lastDrag = now
                    }
                }
                press = current
            }
            .onEnded { value in
                defer { press = nil }
                guard let current = press, !current.dragged else { return }
                let held = Date.now.timeIntervalSince(current.start)
                if held >= 0.35 {
                    session.interact(.longPress, at: value.location, strength: min(1, held / 1.2))
                } else {
                    session.interact(.tap, at: value.location, strength: 0.6)
                }
            }
    }

    private func finishOnce() {
        guard !finished else { return }
        finished = true
        onFinished()
    }
}
