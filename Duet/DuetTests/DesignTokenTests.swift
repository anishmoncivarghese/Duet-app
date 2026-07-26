@testable import Duet
import SwiftUI
import Testing
import UIKit

struct DesignTokenTests {
    @Test func allColorTokensResolve() {
        // Each token must resolve to a named UIColor — proves the
        // asset catalog entry exists and the Swift name matches.
        for name in DColor.allAssetNames {
            let color = UIColor(named: name)
            #expect(color != nil, "Missing asset: \(name)")
        }
    }
}
