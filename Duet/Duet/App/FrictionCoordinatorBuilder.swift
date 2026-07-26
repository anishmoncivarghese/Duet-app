import CloudKit
import SwiftData

extension DuetApp {
    @MainActor
    static func buildFrictionCoordinator(
        modelContext: ModelContext,
        messagingCoordinator mc: MessagingCoordinator?
    ) -> FrictionCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: log conflicts and write your side now; partner's slot fills after pairing.
        if p.pairingStatus == .solo {
            return FrictionCoordinator(
                modelContext: modelContext,
                gateway: SoloFrictionGateway(),
                myUserID: UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "",
                partnerDisplayName: "Partner"
            )
        }
        guard let mc, p.pairingStatus == .active else { return nil }

        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveFrictionGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
        return FrictionCoordinator(
            modelContext: modelContext,
            gateway: gateway,
            myUserID: mc.myUserRecordNamePublic,
            partnerDisplayName: partnerName
        )
    }
}
