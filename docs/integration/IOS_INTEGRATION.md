# iOS Integration

## Purpose

How an iOS app (first, Halo) adds Halo FX with Swift Package Manager and plays effects. The API below is **specified**;
it wraps what exists today in Halo as `EffectPlayer` (a SwiftUI view), `EffectRegistry` and `EffectSensoryPreferences`
(`HaloDesignSystem/Components/Effects`, see the [audit](../audit/HALO_APP_ARCHITECTURE_AUDIT.md#2-where-effects-live)).

## Adding the package

```swift
// Package.swift of the consuming app or package
dependencies: [
    .package(url: "https://github.com/evan1ee/halo-fx.git", from: "0.2.0") // plain SemVer tags (ADR-0009)
],
targets: [
    .target(name: "FeatureTimeline", dependencies: [
        .product(name: "HaloFX", package: "halo-fx"),
    ]),
]
```

Products (implemented): `HaloFX` (what an app imports: Core, the release Library, Runtime and UI), `HaloFXCore`
(Core and the release Library, platform-independent, builds on Linux) and `HaloFXArchive` (archived effects, opt-in, no
compatibility guarantee; an app that must still play messages sent with archived ids adds it and passes
`EffectLibrary.complete`). Minimum platforms: iOS 26 and macOS 26, matching `HaloApple` today ([ADR-0016](../decisions/ADR-0016-platform-minimums-and-performance-targets.md)).

## Public API (specified)

```swift
import HaloFXUI

@MainActor
public final class HaloFXEngine {
    public init(configuration: HaloFXConfiguration = .default)

    /// Plays a preset or registered recipe by id.
    @discardableResult
    public func play(_ id: String, options: PlayOptions = .init(), in surface: HaloFXSurface) -> EffectHandle

    /// Validates and plays an inline recipe. Invalid or unplayable recipes play `requires.fallback` or nothing.
    @discardableResult
    public func playRecipe(_ recipe: HaloFXRecipe, options: PlayOptions = .init(), in surface: HaloFXSurface) -> EffectHandle

    /// Validates and stores a recipe under an id for later `play(_:)`. Throws `RecipeProblems` when invalid.
    public func register(_ recipe: HaloFXRecipe, as id: String? = nil) throws

    /// Plays without sound or haptics, optionally looping, for the Studio and pickers.
    @discardableResult
    public func preview(_ source: RecipeSource, options: PreviewOptions = .init(), in surface: HaloFXSurface) -> EffectHandle

    /// Stops one effect, or all effects when `handle` is nil.
    public func stop(_ handle: EffectHandle? = nil)

    /// Validates without playing (V0–V5 on this device).
    public func validate(_ data: Data) -> ValidationReport
}

public struct PlayOptions: Sendable {
    public var seed: UInt64?            // nil → random from the system generator, recorded in the handle
    public var intensity: Intensity     // .subtle, .normal, .epic (0.55, 1, 1.3)
    public var message: String?         // ≤ 200 characters; forms text from the effect's elements
    public var preferences: SensoryPreferences // the reader's settings (sound, haptics, volume, visual level…)
    public var interactive: Bool        // let gestures reach recipes that declare interactions
}

public final class EffectHandle: Sendable {
    public let id: UUID
    public let seed: UInt64
    public var phase: Phase { get }     // preparing, playing, paused, finished, cancelled, refused(reason)
    public func finished() async        // returns when finished or cancelled
}
```

SwiftUI entry point, the successor of today's `EffectPlayer`:

```swift
HaloFXView(effect: "fireworks", seed: seed, intensity: .normal, message: text,
           preferences: prefs, interactive: false) { /* finished */ }
```

## Decisions

- **The app owns when; the engine owns how.** Queueing, seen windows and catalog stay in the app
  ([HALO_APP_INTEGRATION](HALO_APP_INTEGRATION.md)).
- **Preferences are passed in, never persisted** by the engine (today's `EffectSensoryPreferences` contract).
- **No global state.** `HaloFXEngine` is an instance (fixes D2); an app usually keeps one.
- **The renderer is configuration.** `HaloFXConfiguration.renderer = .automatic | .canvas | .metal` replaces the
  launch argument (D5).
- **Quality adapts at run time** ([ADR-0020](../decisions/ADR-0020-adaptive-frame-rate-and-quality.md)). Each
  `HaloFXEngine` owns a `HaloFXQualityGovernor` whose state spans its shows; an `EffectPlayer` created on its own uses
  `HaloFXQualityGovernor.shared` unless given one. `HaloFXConfiguration.highFrameRate` opts in to 120 FPS (the app's
  Info.plist must allow it). `.automatic` renders with Metal where it covers the show ([ADR-0028](../decisions/ADR-0028-metal-soft-fill-on-by-default.md)).

## Status

**Implemented (M2)** in `packages/ios/Sources/HaloFXUI/HaloFXEngine.swift`, tested by
`packages/ios/Tests/HaloFXTests/HaloFXEngineTests.swift`. Differences from the sketch above:

- Surfaces are `HaloFXSurface` (an observable list of plays) drawn by `HaloFXSurfaceView(surface)`.
- `PlayOptions.intensity` is `EffectIntensity`; preferences are `EffectSensoryPreferences`.
- `EffectHandle.Phase` has no `paused` yet: a scene going inactive pauses the show inside `EffectPlayer`, which the handle
  does not observe. `preparing` lasts until the play's view appears.
- `EffectHandle.fellBack` carries the problems when a recipe's declared fallback played instead.
- `HaloFXView` is not added: `EffectPlayer` remains the single-show SwiftUI view.
