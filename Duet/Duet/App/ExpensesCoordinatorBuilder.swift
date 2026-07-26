// Duet/Duet/Duet/App/ExpensesCoordinatorBuilder.swift
import CloudKit
import SwiftData

extension DuetApp {
    @MainActor
    static func buildExpensesCoordinator(modelContext: ModelContext) -> ExpensesCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: local-only gateway — full feature offline; SoloBackfill pushes rows at pairing.
        if p.pairingStatus == .solo {
            return ExpensesCoordinator(modelContext: modelContext, gateway: SoloExpensesGateway())
        }
        guard p.pairingStatus == .active else { return nil }
        let zoneOwner: String = (p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty)
            ? CKCurrentUserDefaultName : p.partnerZoneOwnerName
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveExpensesGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID, iAmInviter: p.iAmPartnerA)
        return ExpensesCoordinator(modelContext: modelContext, gateway: gateway)
    }
}
