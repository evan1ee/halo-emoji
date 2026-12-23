import Foundation
import HaloFXCore
import HaloFXLibrary
import Synchronization
import Testing

@Suite("A library that reads its recipes on demand")
struct LazyLibraryTests {
    private final class Reads: Sendable {
        let ids = Mutex<[String]>([])
        var all: [String] { ids.withLock { $0 } }
    }

    private func library(_ ids: [String], reads: Reads, serving: @escaping @Sendable (String) -> String? = { $0 }) -> EffectLibrary {
        EffectLibrary(ids: ids) { id in
            reads.ids.withLock { $0.append(id) }
            return serving(id).flatMap { try? HaloEmojiCatalogueBook.read($0).get() }
        }
    }

    @Test("nothing is read until it is asked for, and then once, across copies and threads")
    func readsOnce() async {
        let reads = Reads()
        let original = library(["bomb_explosion", "warm_hug"], reads: reads)
        let copy = original
        #expect(original.ids == ["bomb_explosion", "warm_hug"])
        #expect(original.contains("warm_hug"))
        #expect(reads.all.isEmpty)

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<8 { group.addTask { #expect(original.definition("warm_hug")?.id == "warm_hug") } }
        }
        #expect(copy.definition("warm_hug") != nil)
        #expect(reads.all == ["warm_hug"])
    }

    @Test("a refused recipe, or one that names another id, plays nothing and is not read again")
    func refusedPlaysNothing() {
        let reads = Reads()
        let library = library(["missing", "renamed"], reads: reads) { $0 == "renamed" ? "warm_hug" : nil }
        for _ in 0..<2 {
            #expect(library.definition("missing") == nil)
            #expect(library.definition("renamed") == nil)
        }
        #expect(reads.all == ["missing", "renamed"])
        #expect(EffectScript(effect: "missing", seed: 1, size: CGSize(width: 390, height: 844), in: library).duration == 0)
    }
}
