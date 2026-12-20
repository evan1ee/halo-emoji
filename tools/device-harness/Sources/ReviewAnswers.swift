import Foundation

/// A person's review, saved after every answer. Every part added later is optional in the file, so older answers always load.
struct ReviewAnswers: Codable {
    struct Blind: Codable { var played: String; var answered: String; var choices: [String]; var at: Date? }
    struct Card: Codable {
        var ratings: [String: String] = [:]
        var note = ""
        var touchPlays = 0
        var fullPlays = 0
        /// The phone's volume at the last full play: at 0 nobody heard the sound that was rated.
        var volume: Double?
        var at: Date?
    }

    var blind: [Blind] = []
    var cards: [String: Card] = [:]
    var interactions: [Blind] = []
    var scenes: [String: Card] = [:]
    var proposals: [String: Card] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blind = try c.decodeIfPresent([Blind].self, forKey: .blind) ?? []
        cards = try c.decodeIfPresent([String: Card].self, forKey: .cards) ?? [:]
        interactions = try c.decodeIfPresent([Blind].self, forKey: .interactions) ?? []
        scenes = try c.decodeIfPresent([String: Card].self, forKey: .scenes) ?? [:]
        proposals = try c.decodeIfPresent([String: Card].self, forKey: .proposals) ?? [:]
    }

    /// The saved review. A file that cannot be read is set aside under another name, never replaced.
    static func load(_ file: URL) -> ReviewAnswers {
        guard let data = try? Data(contentsOf: file) else { return .init() }
        if let answers = try? JSONDecoder().decode(ReviewAnswers.self, from: data) { return answers }
        let aside = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.copyItem(at: file, to: aside)
        return .init()
    }

    func save(_ file: URL) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try? encoder.encode(self).write(to: file, options: .atomic)
    }
}
