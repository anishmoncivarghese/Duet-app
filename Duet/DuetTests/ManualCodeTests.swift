@testable import Duet
import Foundation
import Testing

struct ManualCodeTests {
    @Test func alphabetExcludesAmbiguousCharacters() {
        let alphabet = ManualCode.alphabet
        #expect(alphabet.count == 30)
        #expect(!alphabet.contains("I"))
        #expect(!alphabet.contains("L"))
        #expect(!alphabet.contains("O"))
        #expect(!alphabet.contains("U"))
        #expect(!alphabet.contains("0"))
        #expect(!alphabet.contains("1"))
    }

    @Test func deriveIsDeterministic() {
        let url = URL(string: "https://www.icloud.com/share/example1")!
        let a = ManualCode.derive(from: url)
        let b = ManualCode.derive(from: url)
        #expect(a == b)
        #expect(a.value.count == 9)
    }

    @Test func deriveUsesOnlyAllowedAlphabet() {
        let url = URL(string: "https://www.icloud.com/share/xyz")!
        let code = ManualCode.derive(from: url)
        for ch in code.value {
            #expect(ManualCode.alphabet.contains(ch))
        }
    }

    @Test func distinctUrlsProduceDistinctCodes() {
        var seen = Set<String>()
        for i in 0..<500 {
            let url = URL(string: "https://www.icloud.com/share/\(i)")!
            seen.insert(ManualCode.derive(from: url).value)
        }
        #expect(seen.count >= 495)
    }

    @Test func normalizeStripsWhitespaceAndDashes() {
        #expect(ManualCode.normalize("A7K-3M2-P9Q") == "A7K3M2P9Q")
        #expect(ManualCode.normalize("a7k 3m2 p9q") == "A7K3M2P9Q")
        #expect(ManualCode.normalize("  a7k3m2p9q  ") == "A7K3M2P9Q")
    }

    @Test func normalizeUppercases() {
        #expect(ManualCode.normalize("abcdefghj") == "ABCDEFGHJ")
    }

    @Test func normalizeFiltersExcludedCharacters() {
        // I, L, O, U, 0, 1 are stripped (not replaced)
        #expect(ManualCode.normalize("A7K3IM2LP9Q") == "A7K3M2P9Q")
        #expect(ManualCode.normalize("0A1O7U") == "A7")
    }

    @Test func normalizeEmptyStringReturnsEmpty() {
        #expect(ManualCode.normalize("") == "")
    }
}
