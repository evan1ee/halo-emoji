#if os(WASI)
import FoundationEssentials
import WASILibc
#else
import Foundation
#endif
import HaloFXCore
import HaloFXLibrary
import HaloFXTestSupport

// Experiment: print the canonical plan hash of every catalogue configuration, one per line, for comparison
// with spec/conformance/plan_vectors_halo_emoji_v1.json.
if !HaloEmojiCatalogueBook.loadErrors.isEmpty { print("LOAD ERRORS \(HaloEmojiCatalogueBook.loadErrors)") }
// `--text <recipe> <configuration>` prints that one plan's canonical text.
let arguments = CommandLine.arguments
if arguments.count == 4, arguments[1] == "--text" {
    for (name, build) in HaloEmojiPlanVectors.configurations(arguments[2]) where name == arguments[3] {
        print(CanonicalPlan.text(build()))
    }
} else {
for effect in HaloEmojiPlanVectors.recipeIDs {
    for (name, build) in HaloEmojiPlanVectors.configurations(effect) {
        print("\(effect) \(name) \(CanonicalPlan.sha256(build()))")
    }
}
}
if arguments.count == 2, arguments[1] == "--sizes" { print("CGFloat \(MemoryLayout<CGFloat>.size) Int \(MemoryLayout<Int>.size)") }
