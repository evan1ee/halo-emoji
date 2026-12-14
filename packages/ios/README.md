# Halo Emoji — iOS / SwiftPM Package

`Package.swift` sits at the repository root (SwiftPM requirement); Swift sources live under `packages/ios/Sources/` and tests under `packages/ios/Tests/`. Target dependency boundaries and portability (`ADR-0015`) are enforced by `Package.swift`, `npm run check`, and `.github/workflows/core-linux.yml`.

```bash
swift build          # Portable targets on Linux/Windows; full Apple targets on macOS
swift test           # Run HaloFXCoreTests (+ HaloFXTests on macOS)
```
