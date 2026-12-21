import SwiftUI
import HaloFX

/// Interactive Halo Emoji player bundled inside `HaloFXDeviceHarness` when launched without benchmark flags.
/// Loads all Schema 5 recipes from `recipes/library/` and `recipes/examples/` and plays them live via `HaloFXEngine`.
struct HaloEmojiPlaygroundView: View {
    struct RecipeItem: Identifiable {
        let id: String
        let name: String
        let summary: String
        let emojis: String
        let section: String
        let data: Data
    }

    @State private var engine = HaloFXEngine()
    @State private var surface = HaloFXSurface()
    @State private var items: [RecipeItem] = []
    @State private var selected: RecipeItem?
    @State private var lightMode = false
    @State private var soundOn = true
    @State private var hapticsOn = true
    @State private var errorMessage: String?
    @State private var reviewing = false

    var body: some View {
        ZStack {
            (lightMode ? Color.white : Color.black).ignoresSafeArea()

            HaloFXSurfaceView(surface)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Spacer()
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 8)
                }
                pickerTray
            }
        }
        .preferredColorScheme(lightMode ? .light : .dark)
        .fullScreenCover(isPresented: $reviewing) { ReviewView() }
        .onAppear {
            if items.isEmpty {
                items = Self.loadBundledRecipes()
                if let fireIce = items.first(where: { $0.id == "ai.fire_and_ice_fight" }) ?? items.first {
                    play(fireIce)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selected?.name ?? "Halo Emoji")
                    .font(.headline)
                if let emojis = selected?.emojis, !emojis.isEmpty {
                    Text(emojis)
                        .font(.subheadline)
                }
            }
            Spacer()
            Button {
                engine.stop()
                reviewing = true
            } label: {
                Image(systemName: "hand.tap")
            }
            Button {
                soundOn.toggle()
            } label: {
                Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
            }
            Button {
                hapticsOn.toggle()
            } label: {
                Image(systemName: hapticsOn ? "iphone.radiowaves.left.and.right" : "iphone.slash")
            }
            Button {
                lightMode.toggle()
            } label: {
                Image(systemName: lightMode ? "sun.max.fill" : "moon.fill")
            }
            Button {
                if let selected { play(selected) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var pickerTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items) { item in
                    let isSelected = selected?.id == item.id
                    Button {
                        play(item)
                    } label: {
                        VStack(spacing: 4) {
                            Text(item.emojis.isEmpty ? "✨" : item.emojis)
                                .font(.title2)
                            Text(item.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Text(item.section)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(minWidth: 108)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.28) : Color.secondary.opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(.ultraThinMaterial)
    }

    private func play(_ item: RecipeItem) {
        selected = item
        errorMessage = nil
        engine.stop()
        let prefs = EffectSensoryPreferences(sound: soundOn, haptics: hapticsOn)
        let handle = engine.playRecipe(HaloFXRecipe(data: item.data), options: PlayOptions(preferences: prefs), in: surface)
        if case let .refused(reason) = handle.phase {
            errorMessage = reason
        }
    }

    private static func loadBundledRecipes() -> [RecipeItem] {
        var result: [RecipeItem] = []
        for (folder, label) in [("library", "Library"), ("examples", "Showcase")] {
            guard let dir = Bundle.main.url(forResource: folder, withExtension: nil),
                  let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                continue
            }
            for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where url.lastPathComponent.hasSuffix(".v5.json") {
                guard let data = try? Data(contentsOf: url),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let id = obj["id"] as? String else { continue }
                let meta = obj["meta"] as? [String: Any]
                let name = (meta?["name"] as? String) ?? id
                let summary = (meta?["summary"] as? String) ?? ""
                let chars = obj["characters"] as? [[String: Any]] ?? []
                let emojis = chars.compactMap { $0["emoji"] as? String }.joined()
                result.append(RecipeItem(id: id, name: name, summary: summary, emojis: emojis, section: label, data: data))
            }
        }
        return result
    }
}
