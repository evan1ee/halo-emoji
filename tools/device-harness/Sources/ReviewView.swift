import HaloFX
import HaloFXUI
import SwiftUI

/// What only a person can judge: how the touch feels. Opened from the playground's hand button or with `-review`.
/// Part 1 plays touch alone and asks which effect it was, without saying whether the answer was right. Part 2 rates each
/// recipe. Every answer is saved at once to Documents/acceptance/review.json.
struct ReviewView: View {
    struct Answers: Codable {
        struct Blind: Codable { var played: String; var answered: String; var choices: [String] }
        struct Card: Codable { var ratings: [String: String] = [:]; var note = ""; var touchPlays = 0; var fullPlays = 0 }
        var blind: [Blind] = []
        var cards: [String: Card] = [:]
    }

    static let questions: [(String, [String])] = [
        ("Strength", ["too weak", "right", "too strong"]),
        ("Rhythm", ["intentional", "mechanical", "confusing"]),
        ("Fits the effect", ["yes", "partly", "no"]),
        ("With picture and sound", ["together", "early", "late"]),
        ("Comfort", ["comfortable", "harsh"]),
        ("Verdict", ["keep", "adjust"]),
    ]
    static let priority = ["firecracker_burst", "firework_burst", "bomb_explosion", "tornado_chaos", "lightning_strike"]
    static let order = priority + EffectLibrary.haloEmoji.ids.filter { !priority.contains($0) }
    static let blindIDs = ["lightning_strike", "laugh_explosion", "bomb_explosion", "crying_rain", "firecracker_burst",
                           "heart_explosion", "tornado_chaos", "disco_dancer", "firework_burst", "inferno_burst"]
    static let file = URL.documentsDirectory.appending(path: "acceptance/review.json")

    @State private var answers: Answers = (try? JSONDecoder().decode(Answers.self, from: Data(contentsOf: file))) ?? Answers()
    @State private var page: String?
    @State private var show: (id: String, round: Int, touchOnly: Bool)?
    @State private var round = 0
    @State private var blindPlayed = false
    @Environment(\.dismiss) private var dismiss

    private func name(_ id: String) -> String { id.replacingOccurrences(of: "_", with: " ").capitalized }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let show {
                EffectPlayer(effect: show.id, seed: 42, preferences: EffectSensoryPreferences(sound: !show.touchOnly, haptics: true),
                             library: .haloEmoji) { self.show = nil }
                    .id(show.round).opacity(show.touchOnly ? 0 : 1).ignoresSafeArea()
            }
            VStack(spacing: 0) {
                if let page { card(page) } else if answers.blind.count < Self.blindIDs.count { blind } else { list }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    }

    private func play(_ id: String, touchOnly: Bool) {
        round += 1
        show = (id, round, touchOnly)
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(answers).write(to: Self.file)
    }

    // MARK: Part 1

    private var blind: some View {
        let index = answers.blind.count, id = Self.blindIDs[index]
        // Three other effects, the same ones every time.
        let others = (1...3).map { Self.blindIDs[(index + $0 * 3) % Self.blindIDs.count] }
        let choices = ([id] + others).sorted()
        return VStack(spacing: 16) {
            Text("Part 1 · Touch only").font(.title2.bold())
            Text("Hold the phone as you normally do. Play it as often as you like, then say which effect it was.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("\(index + 1) of \(Self.blindIDs.count)").monospacedDigit()
            Button("Play") { play(id, touchOnly: true); blindPlayed = true }.buttonStyle(.borderedProminent).controlSize(.large)
            ForEach(choices + ["can't tell"], id: \.self) { choice in
                Button { answers.blind.append(.init(played: id, answered: choice, choices: choices)); blindPlayed = false; save() } label: {
                    Text(name(choice)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).disabled(!blindPlayed)
            }
            closeButton
        }
        .padding(24)
    }

    // MARK: Part 2

    private var list: some View {
        NavigationStack {
            List(Self.order, id: \.self) { id in
                Button { page = id } label: {
                    HStack {
                        Text(name(id))
                        Spacer()
                        if let verdict = answers.cards[id]?.ratings["Verdict"] {
                            Text(verdict).foregroundStyle(verdict == "keep" ? .green : .orange)
                        }
                    }
                }
            }
            .navigationTitle("Part 2 · \(answers.cards.values.filter { $0.ratings["Verdict"] != nil }.count) of \(Self.order.count)")
            .toolbar { closeButton }
        }
    }

    private func card(_ id: String) -> some View {
        let binding = Binding { answers.cards[id] ?? .init() } set: { answers.cards[id] = $0; save() }
        return VStack(spacing: 10) {
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button { page = nil; show = nil } label: { Image(systemName: "list.bullet") }
                    Text(name(id)).font(.headline)
                    Spacer()
                    Button("Next") {
                        show = nil
                        let next = (Self.order.firstIndex(of: id) ?? 0) + 1
                        page = next < Self.order.count ? Self.order[next] : nil
                    }
                }
                HStack {
                    Button("Everything") { binding.wrappedValue.fullPlays += 1; play(id, touchOnly: false) }.buttonStyle(.borderedProminent)
                    Button("Touch only") { binding.wrappedValue.touchPlays += 1; play(id, touchOnly: true) }.buttonStyle(.bordered)
                }
                ForEach(Self.questions, id: \.0) { question, options in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(question).font(.caption).foregroundStyle(.secondary)
                        Picker(question, selection: Binding { binding.wrappedValue.ratings[question] ?? "" } set: { binding.wrappedValue.ratings[question] = $0 }) {
                            ForEach(options, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                TextField("What did you feel?", text: binding.note).textFieldStyle(.roundedBorder)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(8)
        }
        // Out of the way while the picture plays, so its timing can be judged.
        .opacity(show.map { $0.touchOnly } ?? true ? 1 : 0)
    }

    private var closeButton: some View { Button("Close") { dismiss() } }
}
