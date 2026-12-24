// swift-tools-version: 6.2
import PackageDescription

// Halo FX for Apple platforms. SwiftPM resolves a package from the root of a Git repository, so the manifest lives
// here and the sources live in packages/ios (docs/integration/MIGRATION_PLAN.md §5).
//
// Modules (docs/architecture/MODULE_ARCHITECTURE.md): Core ← Library, Visual, Audio, Haptics ← Runtime ← UI. Engines never
// import each other; only the runtime composes them. HaloFXCore, HaloFXLibrary and HaloFXAudio are platform-independent
// (ADR-0015): portable Foundation only, built and tested on Linux, where this manifest declares just them and their tests.
// Modules share internals with `package` access, never `public`.
//
// `HaloFXVisual/Shaders/EffectPasses.metal` compiles into that module's `default.metallib`. Building needs the Metal
// Toolchain (`xcodebuild -downloadComponent MetalToolchain` on Xcode versions that ship it separately).

let sources = "packages/ios/Sources"
let tests = "packages/ios/Tests"
// Experiment: a WebAssembly build takes no SwiftPM resources (see WasmPortability.swift).
let wasm = Context.environment["HALO_WASM"] != nil

/// Plan and arithmetic: recipes, validation, compiler, execution plan, presets, sound synthesis (`EffectSynth`; the
/// playback engine beside it is iOS only). Builds anywhere Swift and Foundation do.
let portableTargets: [Target] = [
    // `Resources/recipe.v5.schema.json` is an embedded copy of spec/recipe/v5/recipe.schema.json (`npm run check` keeps them equal).
    .target(name: "HaloFXCore", path: "\(sources)/HaloFXCore", exclude: wasm ? ["Resources"] : [], resources: wasm ? [] : [.copy("Resources/recipe.v5.schema.json")]),
    .target(
        name: "HaloFXLibrary",
        dependencies: ["HaloFXCore"],
        path: "\(sources)/HaloFXLibrary",
        exclude: wasm ? ["Resources"] : [],
        resources: wasm ? [] : [.process("Resources")]
    ),
    // What a GPU draws for a plan at a moment: shapes and instances, shared by every backend (ADR-0040).
    .target(name: "HaloFXDraw", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXDraw"),
    .target(name: "HaloFXAudio", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXAudio"),
    // Golden-plan hashing and configurations, shared by both test targets.
    .target(name: "HaloFXTestSupport", dependencies: ["HaloFXCore", "HaloFXLibrary"], path: "\(tests)/HaloFXTestSupport"),
    .executableTarget(
        name: "HaloFXWasmSpike",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXTestSupport"],
        path: "tools/wasm-spike"
    ),
    // What the web player calls (ADR-0040); built for WebAssembly by packages/web/player/build-wasm.sh.
    .executableTarget(name: "HaloFXWeb", dependencies: ["HaloFXCore", "HaloFXDraw", "HaloFXAudio", "HaloFXLibrary"], path: "packages/web/player/wasm"),
    .testTarget(
        name: "HaloFXCoreTests",
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXAudio", "HaloFXTestSupport"],
        path: "\(tests)/HaloFXCoreTests"
    ),
]

/// The platform engines and the app-facing modules (SwiftUI, Metal, AVFoundation, CoreHaptics, CoreText).
let appleTargets: [Target] = [
    .target(name: "HaloFXVisual", dependencies: ["HaloFXCore", "HaloFXDraw"], path: "\(sources)/HaloFXVisual", resources: [.process("Shaders")]),
    .target(name: "HaloFXHaptics", dependencies: ["HaloFXCore"], path: "\(sources)/HaloFXHaptics"),
    .target(
        name: "HaloFXRuntime",
        dependencies: ["HaloFXCore", "HaloFXDraw", "HaloFXLibrary", "HaloFXVisual", "HaloFXAudio", "HaloFXHaptics"],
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
        dependencies: ["HaloFXCore", "HaloFXLibrary", "HaloFXVisual", "HaloFXAudio"],
        path: "\(sources)/HaloFXRender"
    ),
    .testTarget(
        name: "HaloFXTests",
        dependencies: ["HaloFX", "HaloFXCore", "HaloFXLibrary", "HaloFXVisual", "HaloFXAudio", "HaloFXHaptics", "HaloFXRuntime",
                       "HaloFXUI", "HaloFXTestSupport", "HaloFXDraw"],
        path: "\(tests)/HaloFXTests"
    ),
]

#if os(Linux) || os(Windows)
let targets = portableTargets
let products: [Product] = [
    .library(name: "HaloFXCore", targets: ["HaloFXCore", "HaloFXLibrary"]),
]
#else
let targets = portableTargets + appleTargets
let products: [Product] = [
    // What an app imports.
    .library(name: "HaloFX", targets: ["HaloFX"]),
    // The plan alone (Core and the release presets), for tools and tests.
    .library(name: "HaloFXCore", targets: ["HaloFXCore", "HaloFXLibrary"]),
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
