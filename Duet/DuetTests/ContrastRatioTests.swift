@testable import Duet
import Testing

struct ContrastRatioTests {
    @Test func whiteOnBlackIs21to1() {
        let ratio = ContrastRatio.between(
            (1, 1, 1),
            (0, 0, 0)
        )
        #expect(abs(ratio - 21.0) < 0.01)
    }

    @Test func sameColorIs1to1() {
        let ratio = ContrastRatio.between((0.5, 0.5, 0.5), (0.5, 0.5, 0.5))
        #expect(abs(ratio - 1.0) < 0.001)
    }

    @Test func meetsAAForBodyTextReturnsTrueAt4_5() {
        let ratio = ContrastRatio.between((0.2, 0.2, 0.2), (1, 1, 1))
        #expect(ratio >= 4.5)
        #expect(ContrastRatio.meetsAA(ratio, largeText: false))
    }

    @Test func meetsAAForLargeTextReturnsTrueAt3() {
        let ratio: Double = 3.2
        #expect(ContrastRatio.meetsAA(ratio, largeText: true))
        #expect(!ContrastRatio.meetsAA(ratio, largeText: false))
    }
}
