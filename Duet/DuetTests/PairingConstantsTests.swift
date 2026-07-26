@testable import Duet
import Foundation
import Testing

struct PairingConstantsTests {
    @Test func valuesAreSane() {
        #expect(PairingConstants.manualCodeLength == 9)
        #expect(PairingConstants.manualCodeTTL == 600)
        #expect(PairingConstants.rePairWindowDays == 30)
        #expect(PairingConstants.sharedZoneName == "Duet")
        #expect(PairingConstants.manualCodeRecordType == "ManualPairCode")
        #expect(PairingConstants.retryBackoff == [0.5, 1.5, 4.0])
    }
}
