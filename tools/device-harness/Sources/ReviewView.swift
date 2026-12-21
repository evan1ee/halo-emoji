import AVFoundation
import HaloFX
@_spi(Profiling) import HaloFXUI
import SwiftUI

/// What only a person can judge. Opened from the playground's hand button or with `-review`. Five parts, in any order: touch
/// alone, the six interactions without names, a card for each recipe, the new scenes, and proposed changes. Every answer is
/// saved at once to Documents/acceptance/review.json; nothing says whether a blind answer was right.
struct ReviewView: View {
    typealias Question = (title: String, options: [String])

    static let recipeQuestions: [Question] = [
        ("Look: could it be any other effect?", ["unmistakable", "somewhat", "generic"]),
        ("Animation", ["polished", "acceptable", "weak"]),
        ("Emotion", ["strong", "some", "none"]),
        ("Sound", ["fits", "plain", "wrong", "not heard"]),
        ("Strength", ["too weak", "right", "too strong"]),
        ("Rhythm", ["intentional", "mechanical", "confusing"]),
        ("Fits the effect", ["yes", "partly", "no"]),
        ("With picture and sound", ["together", "early", "late"]),
        ("Comfort", ["comfortable", "harsh"]),
        ("Verdict", ["keep", "adjust"]),
    ]
    static let clear = "Clear what happens"
    static func sceneQuestions(_ scene: Material.Scene) -> [Question] {
        [(clear, ["yes", "partly", "no"]), ("Look", ["strong", "acceptable", "weak"]), ("Movement", ["natural", "stiff", "wrong"])]
            + (scene.sound ? [("Sound", ["fits", "plain", "wrong", "not heard"])] : [])
            + (scene.touch ? [("Touch", ["fits", "barely felt", "wrong"])] : [])
            + [("Verdict", ["keep", "adjust", "reject"])]
    }
    static let better = "Which is better?", decision = "Decision"

    static let priority = ["firecracker_burst", "firework_burst", "bomb_explosion", "tornado_chaos", "lightning_strike"]
    static let order = priority + EffectLibrary.haloEmoji.ids.filter { !priority.contains($0) }
    static let blindIDs = ["lightning_strike", "laugh_explosion", "bomb_explosion", "crying_rain", "firecracker_burst",
                           "heart_explosion", "tornado_chaos", "disco_dancer", "firework_burst", "inferno_burst"]
    static let interactionNames = ["absorb": "One swallows another", "merge": "Two become one", "split": "One becomes two",
                                   "shield": "One protects another", "carry": "One carries another", "throw": "One throws another"]
    static let file = URL.documentsDirectory.appending(path: "acceptance/review.json")

    enum Part: String, CaseIterable, Identifiable {
        case touch = "Touch only", interactions = "Interactions, unnamed", recipes = "The 34 recipes", scenes = "New scenes", proposals = "Proposed changes"
        var id: Self { self }
        var detail: String {
            switch self {
            case .touch: "Say which effect you feel. Best done before the recipes."
            case .interactions: "Say what the characters do."
            case .recipes: "Look, animation, sound, touch, emotion."
            case .scenes: "What the engine learned lately. No shipped recipe uses it."
            case .proposals: "Two versions side by side. Nothing changes until you say so."
            }
        }
    }

    struct Show { var id: String; var round: Int; var sound = true; var haptics = true; var hidden = false }

    @State private var answers = ReviewAnswers.load(file)
    @State private var part: Part?
    @State private var page: String?
    @State private var show: Show?
    @State private var round = 0
    @State private var blindPlayed = false
    @Environment(\.dismiss) private var dismiss
    private let material = Material.shared

    private func name(_ id: String) -> String { id.replacingOccurrences(of: "_", with: " ").capitalized }
    private var volume: Double { Double(AVAudioSession.sharedInstance().outputVolume) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let show {
                EffectPlayer(effect: show.id, seed: 42, preferences: EffectSensoryPreferences(sound: show.sound, haptics: show.haptics),
                             library: material.library) { self.show = nil }
                    .id(show.round).opacity(show.hidden ? 0 : 1).ignoresSafeArea()
            }
            Group {
                switch part {
                case nil: menu
                case .touch: touch
                case .interactions: interactions
                case .recipes: if let page { recipe(page) } else { recipes }
                case .scenes: if let page { scene(page) } else { scenes }
                case .proposals: if let page { proposal(page) } else { proposals }
                }
            }
            // Out of the way while the picture plays, so its timing can be judged.
            .opacity(show.map(\.hidden) ?? true ? 1 : 0)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if let name = AcceptanceView.arg("-part") { part = Part.allCases.first { "\($0)" == name } }
        }
    }

    private func play(_ id: String, sound: Bool = true, haptics: Bool = true, hidden: Bool = false) {
        round += 1
        show = Show(id: id, round: round, sound: sound, haptics: haptics, hidden: hidden)
    }

    private func save() { answers.save(Self.file) }

    // MARK: Menu

    private func done(_ part: Part) -> (Int, Int) {
        func verdicts(_ cards: [String: ReviewAnswers.Card], _ key: String) -> Int { cards.values.filter { $0.ratings[key] != nil }.count }
        return switch part {
        case .touch: (answers.blind.count, Self.blindIDs.count)
        case .interactions: (answers.interactions.count, material.interactions.count)
        case .recipes: (verdicts(answers.cards, "Verdict"), Self.order.count)
        case .scenes: (verdicts(answers.scenes, "Verdict"), material.scenes.count)
        case .proposals: (verdicts(answers.proposals, Self.decision), material.proposals.count)
        }
    }

    private var menu: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Part.allCases) { item in
                        let (count, all) = done(item)
                        Button { part = item; page = nil } label: {
                            HStack {
                                VStack(alignment: .leading) { Text(item.rawValue); Text(item.detail).font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                Text("\(count) of \(all)").monospacedDigit().foregroundStyle(count == all ? .green : .secondary)
                            }
                        }
                    }
                } footer: { Text("Stop whenever you like: every answer is saved at once.") }
            }
            .navigationTitle("Review")
            .toolbar { Button("Close") { dismiss() } }
        }
    }

    private var back: some View { Button("All parts") { part = nil; page = nil; show = nil; blindPlayed = false } }

    // MARK: Blind questions

    @ViewBuilder private var touch: some View {
        let index = answers.blind.count
        if index < Self.blindIDs.count {
            let id = Self.blindIDs[index]
            // Three other effects, the same ones every time.
            let choices = ([id] + (1...3).map { Self.blindIDs[(index + $0 * 3) % Self.blindIDs.count] }).sorted()
            question("Which effect is this?", "Hold the phone as you normally do. Play it as often as you like.", index, Self.blindIDs.count,
                     choices.map { ($0, name($0)) }) { play(id, sound: false, hidden: true) } answer: {
                answers.blind.append(.init(played: id, answered: $0, choices: choices, at: .now))
            }
        } else { finished }
    }

    @ViewBuilder private var interactions: some View {
        let index = answers.interactions.count
        if index < material.interactions.count {
            let item = material.interactions[index], choices = Self.interactionNames.keys.sorted()
            question("What happens?", "The same answer can be right more than once.", index, material.interactions.count,
                     choices.map { ($0, Self.interactionNames[$0]!) }) { play(item.id, sound: false, haptics: false) } answer: {
                answers.interactions.append(.init(played: item.answer, answered: $0, choices: choices, at: .now))
            }
        } else { finished }
    }

    private var finished: some View { VStack(spacing: 16) { Text("This part is done.").font(.title2.bold()); back } }

    private func question(_ title: String, _ hint: String, _ index: Int, _ count: Int, _ choices: [(id: String, name: String)],
                          play: @escaping () -> Void, answer: @escaping (String) -> Void) -> some View {
        VStack(spacing: 14) {
            Text(title).font(.title2.bold())
            Text(hint).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("\(index + 1) of \(count)").monospacedDigit()
            Button("Play") { play(); blindPlayed = true }.buttonStyle(.borderedProminent).controlSize(.large)
            ForEach(choices + [("can't tell", "Can't tell")], id: \.id) { choice in
                Button { answer(choice.id); blindPlayed = false; show = nil; save() } label: { Text(choice.name).frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).disabled(!blindPlayed)
            }
            back
        }
        .padding(24)
    }

    // MARK: Lists

    private func list(_ title: String, _ rows: [(id: String, name: String, state: String?)]) -> some View {
        NavigationStack {
            List(rows, id: \.id) { row in
                Button { page = row.id } label: {
                    HStack {
                        Text(row.name)
                        Spacer()
                        if let state = row.state { Text(state).foregroundStyle(state == "keep" ? .green : .orange) }
                    }
                }
            }
            .navigationTitle(title)
            .toolbar { back }
        }
    }

    private var recipes: some View { list("Recipes", Self.order.map { ($0, name($0), answers.cards[$0]?.ratings["Verdict"]) }) }
    private var scenes: some View {
        list("New scenes", material.scenes.enumerated().map { ($1.id, "Scene \($0 + 1)", answers.scenes[$1.id]?.ratings["Verdict"]) })
    }
    private var proposals: some View { list("Proposed changes", material.proposals.map { ($0.id, $0.title, answers.proposals[$0.id]?.ratings[Self.decision]) }) }

    // MARK: Cards

    private func recipe(_ id: String) -> some View {
        card(name(id), $answers.cards[id], Self.recipeQuestions, next: after(id, Self.order)) { card in
            Button("Everything") { card.wrappedValue.fullPlays += 1; card.wrappedValue.volume = volume; play(id) }.buttonStyle(.borderedProminent)
            Button("Touch only") { card.wrappedValue.touchPlays += 1; play(id, sound: false, hidden: true) }.buttonStyle(.bordered)
        }
    }

    private func scene(_ id: String) -> some View {
        let index = material.scenes.firstIndex { $0.id == id } ?? 0, scene = material.scenes[index]
        // What it is meant to be is only said once the first question is answered.
        let told = answers.scenes[id]?.ratings[Self.clear] != nil
        return card("Scene \(index + 1)", $answers.scenes[id], Self.sceneQuestions(scene), next: after(id, material.scenes.map(\.id)),
                    text: told ? "Meant to be: \(scene.summary)" : nil) { card in
            Button("Play") { card.wrappedValue.fullPlays += 1; card.wrappedValue.volume = volume; play(id) }.buttonStyle(.borderedProminent)
        }
    }

    private func proposal(_ id: String) -> some View {
        let proposal = material.proposals.first { $0.id == id }!
        let told = answers.proposals[id]?.ratings[Self.better] != nil
        let questions: [Question] = [(Self.better, ["A", "the same", "B"])] + (told ? [(Self.decision, ["take the proposal", "keep as is"])] : [])
        return card(proposal.title, $answers.proposals[id], questions, next: after(id, material.proposals.map(\.id)),
                    text: told ? "\(proposal.proposedIsA ? "A" : "B") is the proposal. \(proposal.why)" : "One of these is the version we have now, the other is proposed.") { card in
            ForEach(["A", "B"], id: \.self) { side in
                Button("Play \(side)") { card.wrappedValue.fullPlays += 1; card.wrappedValue.volume = volume; play("\(id).\(side.lowercased())") }.buttonStyle(.borderedProminent)
            }
        }
    }

    private func after(_ id: String, _ all: [String]) -> String? {
        let next = (all.firstIndex(of: id) ?? 0) + 1
        return next < all.count ? all[next] : nil
    }

    private func card(_ title: String, _ stored: Binding<ReviewAnswers.Card?>, _ questions: [Question], next: String?, text: String? = nil,
                      @ViewBuilder plays: (Binding<ReviewAnswers.Card>) -> some View) -> some View {
        let card = Binding { stored.wrappedValue ?? .init() } set: { new in
            var new = new
            new.at = .now
            stored.wrappedValue = new
            save()
        }
        return VStack(spacing: 10) {
            HStack {
                Button { page = nil; show = nil } label: { Image(systemName: "list.bullet") }
                Text(title).font(.headline)
                Spacer()
                Button("Next") { show = nil; page = next }
            }
            HStack { plays(card) }
            if volume < 0.1 { Text("The volume is down: turn it up before judging sound.").font(.caption).foregroundStyle(.orange) }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let text { Text(text).font(.callout).frame(maxWidth: .infinity, alignment: .leading) }
                    ForEach(questions, id: \.title) { question, options in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(question).font(.caption).foregroundStyle(.secondary)
                            Picker(question, selection: Binding { card.wrappedValue.ratings[question] ?? "" } set: { card.wrappedValue.ratings[question] = $0 }) {
                                ForEach(options, id: \.self) { Text($0).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }
                        // Judge only what has been seen or felt.
                        .disabled(card.wrappedValue.fullPlays == 0 && card.wrappedValue.touchPlays == 0)
                    }
                    TextField("Anything else?", text: card.note, axis: .vertical).textFieldStyle(.roundedBorder)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(16)
    }
}

extension ReviewView {
    /// What is played besides the shipped recipes: files of the repository, unchanged except for their ids.
    @MainActor struct Material {
        struct Interaction { let id: String; let answer: String }
        struct Scene { let id: String; let summary: String; let sound: Bool; let touch: Bool }
        struct Proposal { let id: String; let title: String; let proposedIsA: Bool; let why: String }

        static let shared = Material()

        let library: EffectLibrary
        let interactions: [Interaction]
        let scenes: [Scene]
        let proposals = [
            Proposal(id: "proposal.firecracker_burst", title: "Firecracker", proposedIsA: true,
                     why: "The crackle comes at the same moments, but the sparks fall differently. The file is 9% smaller."),
            Proposal(id: "proposal.battery_bolt", title: "Battery and bolt (draft)", proposedIsA: false, why: "Its lightning reaches the battery."),
        ]

        /// The scenes of P2 and P3 (docs/audit/EXPRESSIVE_CAPABILITY_AUDIT.md).
        private static let sceneIDs = ["bloom", "wings", "fan", "frost", "lotus", "splash", "rain", "rebirth", "portal", "flyin", "campfire", "flyby", "lagoon",
                                       "balloon", "pinata", "kite", "leash", "tail", "angler"]

        private init() {
            func read(_ name: String, _ ext: String = "json", in folder: String? = nil) -> Any {
                guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: folder), let data = try? Data(contentsOf: url),
                      let value = try? JSONSerialization.jsonObject(with: data) else { fatalError("\(name) is not in the app") }
                return value
            }
            func named(_ recipe: Any, _ id: String) -> Data {
                var recipe = recipe as! [String: Any]
                recipe["id"] = id
                return try! JSONSerialization.data(withJSONObject: recipe)
            }
            var recipes: [Data] = [], interactions: [Interaction] = [], scenes: [Scene] = []
            for item in read("interactions") as! [[String: Any]] {
                let recipe = item["recipe"] as! [String: Any], id = recipe["id"] as! String
                recipes.append(named(recipe, id))
                interactions.append(.init(id: id, answer: item["answer"] as! String))
            }
            for id in Self.sceneIDs {
                let recipe = read(id, in: "concepts") as! [String: Any]
                recipes.append(named(recipe, id))
                scenes.append(.init(id: id, summary: (recipe["meta"] as? [String: Any])?["summary"] as? String ?? "", sound: recipe["audio"] != nil, touch: recipe["haptics"] != nil))
            }
            recipes += [
                named(read("firecracker_burst_proposal.v5"), "proposal.firecracker_burst.a"),
                named(read("firecracker_burst.v5", in: "library"), "proposal.firecracker_burst.b"),
                named(read("ai.battery_bolt.v5"), "proposal.battery_bolt.a"),
                named(read("battery_bolt_proposal.v5"), "proposal.battery_bolt.b"),
            ]
            library = try! HaloFXProfiler.library(.haloEmoji, adding: recipes)
            self.interactions = interactions
            self.scenes = scenes
        }
    }
}
