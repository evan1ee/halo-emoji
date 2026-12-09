// swift-tools-version: 6.2
import PackageDescription

// Halo FX for Apple platforms. SwiftPM resolves a package from the root of a Git repository, so the manifest lives
// here and the sources live in packages/ios (docs/integration/MIGRATION_PLAN.md §5).
//
// M1: one target, `HaloFX`, holding the engine exactly as extracted from Halo. The split into HaloFXCore, HaloFXLibrary,
// HaloFXVisual, HaloFXAudio, HaloFXHaptics, HaloFXRuntime and HaloFXUI follows in separate commits (packages/ios/README.md).
//
// `Shaders/EffectPasses.metal` compiles into this module's `default.metallib`. Building needs the Metal Toolchain
// (`xcodebuild -downloadComponent MetalToolchain` on Xcode versions that ship it separately).
let package = Package(
    name: "HaloFX",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "HaloFX", targets: ["HaloFX"]),
    ],
    targets: [
        .target(
            name: "HaloFX",
            path: "packages/ios/Sources/HaloFX",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HaloFXTests",
            dependencies: ["HaloFX"],
            path: "packages/ios/Tests/HaloFXTests"
        ),
    ]
)
