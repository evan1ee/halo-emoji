import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// ADR-0033: what each Schema 5 field, time reference, ease, FX parameter and capability does to the compiled plan, by running
/// it. The result is `spec/conformance/expressive/evidence.json`, which the capability catalog grades from. A field that stops
/// playing, or an inert one that starts, changes the evidence and fails here. `HALO_WRITE_EXPRESSIVE=1` records it.
@Suite("Expressive conformance")
struct ExpressiveConformanceTests {
    static let url = ExpressiveProbes.directory.appendingPathComponent("evidence.json")

    /// `changes`: the played parts each probe changes (for `times`, where a reference plays unlike its seconds: empty is right); `refused` when the
    /// runtime will not play a recipe the validator accepts, `dropped` when it plays the rest without saying so.
    /// `identical`: capabilities of one group whose plans are the same, so a recipe cannot tell them apart.
    struct Evidence: Codable, Equatable {
        var comment = "Recorded by ExpressiveConformanceTests (HALO_WRITE_EXPRESSIVE=1); do not edit."
        var changes: [String: [String: [String]]] = [:]
        var identical: [[String]] = []
        enum CodingKeys: String, CodingKey { case comment = "$comment", changes, identical }
    }

    static func measure() async throws -> Evidence {
        let count = try ExpressiveProbes.Book().probes.count
        let workers = max(2, min(6, ProcessInfo.processInfo.activeProcessorCount / 2))
        typealias Row = (section: String, id: String, changes: [String], group: String?, plan: String)
        let rows = try await withThrowingTaskGroup(of: [Row].self) { group in
            for worker in 0..<workers {
                group.addTask {
                    let book = try ExpressiveProbes.Book()
                    return try stride(from: worker, to: count, by: workers).map { index in
                        let probe = book.probes[index]
                        // `a` is always playable; a `b` the runtime refuses is evidence too (the validator accepts them all).
                        var changes: Set<String> = [], plan = ""
                        for seed in probe.varies ? [7, 8, 9, 10, 11, 12] : [7] as [UInt64] {
                            let a = try book.script(probe, "a", seed: seed)
                            guard let b = try? book.script(probe, "b", seed: seed) else { return (probe.section, probe.id, ["refused"], nil, "") }
                            changes.formUnion(ExpressiveProbes.changes(a, b))
                            if let gone = try book.script(without: probe, seed: seed), ExpressiveProbes.changes(gone, b).isEmpty { changes = ["dropped"] }
                            plan += PlanHash.hash(ExpressiveProbes.parts(b))
                        }
                        return (probe.section, probe.id, changes.sorted(), probe.group, plan)
                    }
                }
            }
            return try await group.reduce(into: [Row]()) { $0 += $1 }
        }
        var evidence = Evidence()
        for row in rows { evidence.changes[row.section, default: [:]][row.id] = row.changes }
        evidence.identical = Dictionary(grouping: rows.filter { $0.group != nil }) { "\($0.group!) \($0.plan)" }.values
            .filter { $0.count > 1 }.map { $0.map(\.id).sorted() }.sorted { $0[0] < $1[0] }
        return evidence
    }

    /// The touches a phone's accelerometer measured (`felt.json`) are the ones the engine still plans; otherwise the recording
    /// says nothing about them and has to be made again (`-acceptance touches` in `tools/device-harness`).
    @Test("every measured touch is still planned as it was measured")
    func measuredTouchesAreCurrent() throws {
        struct Felt: Decodable {
            struct Plan: Decodable, Equatable { var t, intensity, sharpness, duration: Double; var kind: String }
            struct Touch: Decodable { var plan: [Plan] }
            var touches: [String: Touch]
        }
        let felt = try JSONDecoder().decode(Felt.self, from: Data(contentsOf: ExpressiveProbes.directory.appendingPathComponent("felt.json")))
        let book = try ExpressiveProbes.Book()
        #expect(!felt.touches.isEmpty)
        for (id, touch) in felt.touches {
            let probe = try #require(book.probes.first { $0.key == "capabilities/\(id)" })
            let now = try book.script(probe, "b").haptics
            #expect(now.count == touch.plan.count, "\(id)")
            for (a, b) in zip(now, touch.plan) {
let same = zip([a.time, a.sharpness, a.duration], [b.t, b.sharpness, b.duration]).allSatisfy { abs($0 - $1) < 1e-6 }
                // The phone played a varied send with another seed, which changes the strength a little.
                #expect("\(a.kind)" == b.kind && same && abs(a.intensity - b.intensity) < 0.15, "\(id): planned \(a), measured \(b)")
            }
        }
    }

    @Test("every probe plays as recorded")
    func evidenceIsCurrent() async throws {
        let found = try await Self.measure()
        if ProcessInfo.processInfo.environment["HALO_WRITE_EXPRESSIVE"] == "1" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try (encoder.encode(found) + Data("\n".utf8)).write(to: Self.url)
            return
        }
        let recorded = try JSONDecoder().decode(Evidence.self, from: Data(contentsOf: Self.url))
        for (section, rows) in found.changes {
            for (id, changes) in rows.sorted(by: { $0.key < $1.key }) where recorded.changes[section]?[id] != changes {
                Issue.record("\(section)/\(id) changes \(changes), recorded \(recorded.changes[section]?[id].map(String.init(describing:)) ?? "nothing")")
            }
        }
        #expect(Set(found.changes.flatMap { section, rows in rows.keys.map { "\(section)/\($0)" } })
            == Set(recorded.changes.flatMap { section, rows in rows.keys.map { "\(section)/\($0)" } }), "evidence lists other probes: record it again")
        #expect(found.identical == recorded.identical)
    }
}
