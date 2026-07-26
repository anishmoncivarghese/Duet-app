@testable import Duet
import Foundation
import Testing

struct IdentityEntrySheetTests {
    @Test func saveDisabledWhenNameEmpty() {
        var model = IdentityEntryModel(initialDisplayName: "")
        #expect(model.canSave == false)
        model.displayName = "Alice"
        #expect(model.canSave == true)
    }

    @Test func trimsNameWhitespace() {
        var model = IdentityEntryModel(initialDisplayName: "")
        model.displayName = "  Alice  "
        #expect(model.normalizedName == "Alice")
    }
}
