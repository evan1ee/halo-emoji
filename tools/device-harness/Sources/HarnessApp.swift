import SwiftUI
import HaloFX
@_spi(Profiling) import HaloFXUI
import HaloFXArchive

/// Runs the M6 Metal timing once at launch, prints `HALO_METAL_TIMING {json}` to the console (read it with
/// `xcrun devicectl device process launch --console`), saves it in the app's Documents folder, and shows when it is done.
@main
struct HarnessApp: App {
    @State private var status = "Measuring… keep the screen on."

    var body: some Scene {
        WindowGroup {
            Text(status)
                .padding()
                .task {
                    try? await Task.sleep(for: .seconds(2))  // let launch work settle before timing
                    guard let data = HaloFXProfiler.metalTiming(library: .complete, release: .standard) else {
                        status = "No Metal device."
                        print("HALO_METAL_TIMING_FAILED no Metal device")
                        return
                    }
                    print("HALO_METAL_TIMING " + String(decoding: data, as: UTF8.self))
                    let url = URL.documentsDirectory.appending(path: "metal_timing.json")
                    try? data.write(to: url)
                    status = "Done. Results printed and saved to Documents/metal_timing.json."
                }
        }
    }
}
