#if canImport(UIKit)
import SwiftUI
import Testing
@testable import HaloFX
@testable import HaloFXAudio
@testable import HaloFXCore
@testable import HaloFXArchive
@testable import HaloFXHaptics
@testable import HaloFXLibrary
@testable import HaloFXRuntime
@testable import HaloFXUI
@testable import HaloFXVisual

/// Visual evidence for the v1.0 catalogue ([HALO_FX_V1_EFFECTS](docs/catalogue/HALO_FX_V1_EFFECTS.md)), not an
/// assertion: real `EffectRenderer` frames drawn through SwiftUI's `Canvas` on the iOS Simulator, one contact sheet per
/// catalogue category (a row per effect, columns across its arc) plus a gallery of every emblem. Runs only when
/// `HALO_V1_EVIDENCE_DIR` is set (`TEST_RUNNER_HALO_V1_EVIDENCE_DIR` under xcodebuild); CI prints the sheets into its log.
@Suite("v1.0 catalogue evidence")
@MainActor
struct V1CatalogueEvidenceTests {
    static let times: [Double] = [0.2, 0.5, 0.9, 1.4, 2.0, 2.8, 3.6]
    static let stage = CGSize(width: 390, height: 844)

    struct Catalogue: Decodable {
        struct Category: Decodable { let id: String }
        struct Effect: Decodable { let id: String; let category: String }
        let categories: [Category]
        let effects: [Effect]
    }

    static var catalogueURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "spec/catalogue/v1.json")
    }

    @Test("render the catalogue sheets and the emblem gallery when asked")
    func render() throws {
        guard let dir = ProcessInfo.processInfo.environment["HALO_V1_EVIDENCE_DIR"], !dir.isEmpty else { return }
        let out = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try write(emblemGallery(), scale: 1, to: out.appending(path: "emblems.jpg"))
        let catalogue = try JSONDecoder().decode(Catalogue.self, from: Data(contentsOf: Self.catalogueURL))
        for category in catalogue.categories {
            let ids = catalogue.effects.filter { $0.category == category.id }.map(\.id)
            try write(sheet(ids), scale: 0.32, to: out.appending(path: "v1_\(category.id).jpg"))
        }
    }

    private func write(_ view: some View, scale: Double, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let image = try #require(renderer.uiImage)
        try #require(image.jpegData(compressionQuality: 0.62)).write(to: url)
    }

    private func sheet(_ ids: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ids, id: \.self) { id in
                let script = EffectScript(effect: id, seed: 7, size: Self.stage)
                VStack(alignment: .leading, spacing: 4) {
                    Text(EffectRegistry.definition(id) == nil ? "\(id) (missing)" : id)
                        .font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                    HStack(spacing: 8) {
                        ForEach(Self.times, id: \.self) { time in
                            Canvas { context, size in
                                EffectRenderer.draw(script, at: time, in: &context, size: size, lightMode: false)
                            }
                            .frame(width: Self.stage.width, height: Self.stage.height)
                            .background(Color(white: 0.08))
                            .clipped()
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.black)
    }

    /// Every emblem in its natural colour, at its pop-in (left of each pair) and settled with any foil glint (right).
    private func emblemGallery() -> some View {
        let colors: [EffectEmblem: EffectColor] = [
            .trophy: EffectColor(red: 1, green: 0.76, blue: 0.2), .crown: EffectColor(red: 1, green: 0.8, blue: 0.25),
            .rose: EffectColor(red: 0.86, green: 0.1, blue: 0.2), .lips: EffectColor(red: 0.9, green: 0.12, blue: 0.3),
            .bomb: EffectColor(red: 0.3, green: 0.3, blue: 0.36), .diamond: EffectColor(red: 0.55, green: 0.9, blue: 1),
            .envelope: EffectColor(red: 0.88, green: 0.1, blue: 0.12), .heartHands: EffectColor(red: 1, green: 0.78, blue: 0.3),
            .laughingFace: EffectColor(red: 1, green: 0.8, blue: 0.2), .cryingFace: EffectColor(red: 1, green: 0.8, blue: 0.2),
            .angryFace: EffectColor(red: 0.95, green: 0.3, blue: 0.2), .prayingHands: EffectColor(red: 1, green: 0.76, blue: 0.3),
            .heartLeft: EffectColor(red: 0.92, green: 0.12, blue: 0.25), .heartRight: EffectColor(red: 0.92, green: 0.12, blue: 0.25),
            .shield: EffectColor(red: 0.25, green: 0.55, blue: 1), .rocket: EffectColor(red: 0.85, green: 0.88, blue: 0.95),
        ]
        let foil: Set<EffectEmblem> = [.trophy, .crown, .diamond, .shield]
        let cell = 130.0
        var script = EffectScript()
        for (index, emblem) in EffectEmblem.allCases.enumerated() {
            for (column, delay) in [0.0, -1.6].enumerated() {
                let x = (Double(index % 4) * 2 + Double(column)) * cell + cell / 2
                let y = Double(index / 4) * cell + cell / 2
                var particle = EffectScript.Particle(kind: .emblem, color: colors[emblem] ?? .white, origin: CGPoint(x: x, y: y),
                                                     velocity: .zero, delay: delay, life: 10, size: cell * 0.8, trail: emblem.trail())
                if foil.contains(emblem) { particle.material = .foil }
                script.front.append(particle)
            }
        }
        let size = CGSize(width: cell * 8, height: cell * 4)
        return Canvas { context, canvasSize in
            EffectRenderer.draw(script, at: 0.12, in: &context, size: canvasSize, lightMode: false)
        }
        .frame(width: size.width, height: size.height)
        .background(Color(white: 0.1))
    }
}
#endif
