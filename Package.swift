// swift-tools-version: 6.2
import PackageDescription

// Halo FX for Apple platforms. SwiftPM resolves a package from the root of a Git repository, so the manifest lives
// here and the sources live in packages/ios (docs/integration/MIGRATION_PLAN.md §5).
//
// Modules (docs/architecture/MODULE_ARCHITECTURE.md): Core ← Library, Visual, Audio, Haptics ← Runtime ← UI. Engines never
// import each other; only the runtime composes them. HaloFXArchive (archived effects, ADR-0026) depends on Library and is
// in no default product. HaloFXCore, HaloFXLibrary and HaloFXArchive are platform-independent (ADR-0015):
// portable Foundation only, built and tested on Linux, where this manifest declares just them and their tests. Modules
// share internals with `package` access, never `public`.
//
// `HaloFXVisual/Shaders/EffectPasses.metal` compiles into that module's `default.metallib`. Building needs the Metal
// Toolchain (`xcodebuild -downloadComponent MetalToolchain` on Xcode versions that ship it separately).

let sources = "packages/ios/Sources"
let tests = "packages/ios/Tests"

/// Plan and arithmetic: recipes, validation, compiler, execution plan, presets, sound synthesis (`EffectSynth`; the
/// playback engine beside it is iOS only). Builds anywhere Swift and Foundation do.
let portableTargets: [Target] = [
    // `Resources/recipe.schema.json` and `Resources/recipe.v5.schema.json` are embedded copies of spec/recipe/v4 & v5 (`npm run check` keeps them equal).
    .target(name: "HaloFXCore", path: "\(sources)/HaloFXCore", resources: [.copy("Resources/recipe.schema.json"), .copy("Resources/recipe.v5.schema.json")]),
    .target(
        name: "HaloFXLibrary",
        dependencies: ["HaloFXCore"],
        path: "\(sources)/HaloFXLibrary",
        resources: [.process("Resources")]
    ),
    // Archived effects (R1 split): opt-in, outside the release build.
    .target(
        name: "HaloFXArchive",
        dependencies: ["HaloFXCore", "HaloFXLibrary"],
        path: "\(sources)/HaloFXArchive",
        resources: [.process("Resources")]
    ),
    .target(name: "HaloFXAudio", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXAudio"),
    // Golden-plan hashing and configurations, shared by both test targets.
    .target(name: "HaloFXTestSupport", dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXArchive"], path: "\(tests)/HaloFXTestSupport"),
    .testTarget(
        name: "HaloFXCoreTests",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXArchive", "HaloFXAudio", "HaloFXTestSupport"],
        path: "\(tests)/HaloFXCoreTests"
    ),
]

/// The platform engines and the app-facing modules (SwiftUI, Metal, AVFoundation, CoreHaptics, CoreText).
let appleTargets: [Target] = [
    .target(name: "HaloFXVisual", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXVisual", resources: [.process("Shaders")]),
    .target(name: "HaloFXHaptics", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXHaptics"),
    .target(
        name: "HaloFXRuntime",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXVisual", "HaloFXAudio", "HaloFXHaptics"],
        path: "\(sources)/HaloFXRuntime"
    ),
    .target(
        name: "HaloFXUI",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXVisual", "HaloFXRuntime"],
        path: "\(sources)/HaloFXUI"
    ),
    // What an app imports: re-exports Core, Library, Runtime and UI.
    .target(name: "HaloFX", dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXRuntime", "HaloFXUI"], path: "\(sources)/HaloFX"),
    // Local macOS CLI render & inspection host for AI authoring / MCP server (ADR-0029, ADR-0030).
    .executableTarget(
        name: "HaloFXRender",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXVisual"],
        path: "\(sources)/HaloFXRender"
    ),
    .testTarget(
        name: "HaloFXTests",
        dependencies: ["HaloFX", "HaloFXCore", "HaloFXLibrary", "HaloFXArchive", "HaloFXVisual", "HaloFXAudio", "HaloFXHaptics", "HaloFXRuntime",
                       "HaloFXUI", "HaloFXTestSupport"],
        path: "\(tests)/HaloFXTests"
    ),
]

#if os(Linux) || os(Windows)
let targets = portableTargets
let products: [Product] = [
    .library(name: "HaloFXCore", targets: ["HaloFXCore", "HaloFXLibrary"]),
    .library(name: "HaloFXArchive", targets: ["HaloFXArchive"]),
]
#else
let targets = portableTargets + appleTargets
let products: [Product] = [
    // What an app imports.
    .library(name: "HaloFX", targets: ["HaloFX"]),
    // The plan alone (Core and the release presets), for tools and tests.
    .library(name: "HaloFXCore", targets: ["HaloFXCore", "HaloFXLibrary"]),
    // Archived effects, opt-in (no compatibility guarantee).
    .library(name: "HaloFXArchive", targets: ["HaloFXArchive"]),
    // Local macOS CLI render & inspection host (ADR-0029).
    .executable(name: "HaloFXRender", targets: ["HaloFXRender"]),
]
#endif

let package = Package(
    name: "HaloFX",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: products,
    targets: targets
)
