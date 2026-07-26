import CloudKit
import SwiftData

extension DuetApp {
    @MainActor
    static func buildRewardsCoordinator(modelContext: ModelContext) -> RewardsCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: local-only gateway — menu + own-points wallet work offline.
        if p.pairingStatus == .solo {
            return RewardsCoordinator(modelContext: modelContext, gateway: SoloRewardsGateway(),
                                      iAmPartnerA: true, partnerDisplayName: "Partner")
        }
        guard p.pairingStatus == .active else { return nil }
        let zoneOwner = (p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty) ? CKCurrentUserDefaultName : p.partnerZoneOwnerName
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveRewardsGateway(container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
                                         zoneID: zoneID, iAmInviter: p.iAmPartnerA)
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
        return RewardsCoordinator(modelContext: modelContext, gateway: gateway,
                                  iAmPartnerA: p.iAmPartnerA, partnerDisplayName: partnerName)
    }
}
