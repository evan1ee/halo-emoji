import Foundation
import HaloFXCore
import HaloFXTestSupport
import Testing

/// The canonical, quantised plan form and its SHA-256 (CROSS_PLATFORM_VALIDATION level 2). The committed vectors for the
/// shipped catalogue are checked by `HaloEmojiPlanVectorTests`.
@Suite("Canonical plan form")
struct PlanVectorTests {
    @Test("SHA-256 matches the FIPS 180-4 examples")
    func sha() {
        #expect(SHA256.hex(Array("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256.hex([]) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        let long = Array("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)
        #expect(SHA256.hex(long) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test("canonical form: quantised floats, sorted keys, string seeds")
    func canonical() {
        struct Sample { var b = 1.5; var a: UInt64 = 18_446_744_073_709_551_615; var c: Double? = nil; var d = [-0.000_01, 2.0 / 3.0] }
        #expect(CanonicalPlan.text(Sample()) == #"{"a":"18446744073709551615","b":6144,"c":null,"d":[0,2731]}"#)
    }

    @Test("an optional in PlanHash.omittedWhenNil is left out while empty, by both hashers")
    func omittedWhenNil() {
        struct Before { var a = 1.0 }
        struct After { var a = 1.0; var gust: Double? = nil }
        #expect(CanonicalPlan.text(After()) == CanonicalPlan.text(Before()))
        #expect(PlanHash.hash(After()) == PlanHash.hash(Before()))
        var set = After(); set.gust = 2
        #expect(CanonicalPlan.text(set) == #"{"a":4096,"gust":8192}"#)
        #expect(PlanHash.hash(set) != PlanHash.hash(Before()))
    }
}
