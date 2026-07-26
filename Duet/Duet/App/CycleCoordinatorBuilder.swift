import CloudKit
import SwiftData

extension DuetApp {
    /// Builds a `CycleCoordinator` reusing the shared `MessageCryptoSession` from the
    /// already-built `MessagingCoordinator` — zero new key material. Mirrors
    /// `buildJournalCoordinator`.
    @MainActor
    // internal (not private) so DuetApp.swift can call Self.buildCycleCoordinator across files
    static func buildCycleCoordinator(
        modelContext: ModelContext,
        messagingCoordinator mc: MessagingCoordinator?
    ) -> CycleCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: own-cycle tracking with the solo crypto session; partner views stay gated in UI.
        if p.pairingStatus == .solo {
            guard let session = SoloCrypto.soloSession(partnershipID: p.id) else { return nil }
            let soloName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
            return CycleCoordinator(
                modelContext: modelContext,
                gateway: SoloCycleGateway(),
                cryptoSession: session,
                myUserID: UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "",
                myDisplayName: soloName,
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
        let gateway = LiveCycleGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
        return CycleCoordinator(
            modelContext: modelContext,
            gateway: gateway,
            cryptoSession: mc.cryptoSessionPublic,
            myUserID: mc.myUserRecordNamePublic,
            myDisplayName: myName,
            partnerDisplayName: partnerName
        )
    }
}
