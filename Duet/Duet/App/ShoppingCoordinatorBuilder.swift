import CloudKit
import SwiftData

extension DuetApp {
    /// Returns a fully-built `ShoppingCoordinator` for the active partnership.
    @MainActor
    // internal (not private) so DuetApp.swift can call Self.buildShoppingCoordinator across files
    static func buildShoppingCoordinator(modelContext: ModelContext) -> ShoppingCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: local-only gateway — full feature offline; SoloBackfill pushes rows at pairing.
        if p.pairingStatus == .solo {
            return ShoppingCoordinator(modelContext: modelContext, gateway: SoloShoppingGateway())
        }
        guard p.pairingStatus == .active else { return nil }

        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveShoppingGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        return ShoppingCoordinator(modelContext: modelContext, gateway: gateway)
    }
}
