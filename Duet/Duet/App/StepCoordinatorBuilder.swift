// Duet/Duet/Duet/App/StepCoordinatorBuilder.swift
import CloudKit
import SwiftData

extension DuetApp {
    /// Builds a StepCoordinator for the active partnership.
    @MainActor
    // internal (not private) so DuetApp.swift can call Self.buildStepCoordinator across files
    static func buildStepCoordinator(
        modelContext: ModelContext,
        messagingCoordinator mc: MessagingCoordinator?
    ) -> StepCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: own steps from HealthKit; partner card stays gated in UI.
        if p.pairingStatus == .solo {
            let soloName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
            return StepCoordinator(
                modelContext: modelContext,
                gateway: SoloStepGateway(),
                myUserID: UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "",
                myDisplayName: soloName,
                partnerDisplayName: "Partner",
                iAmPartnerA: true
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
        let gateway = LiveStepGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
        return StepCoordinator(
            modelContext: modelContext,
            gateway: gateway,
            myUserID: mc.myUserRecordNamePublic,
            myDisplayName: myName,
            partnerDisplayName: partnerName,
            iAmPartnerA: p.iAmPartnerA
        )
    }
}
