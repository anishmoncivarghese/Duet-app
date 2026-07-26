import CloudKit
import SwiftData

extension DuetApp {
    /// Returns a fully-built `JournalCoordinator` reusing the shared `MessageCryptoSession`
    /// from the already-built `MessagingCoordinator` — zero new key material.
    @MainActor
    // internal (not private) so DuetApp.swift can call Self.buildJournalCoordinator across files
    static func buildJournalCoordinator(
        modelContext: ModelContext,
        messagingCoordinator mc: MessagingCoordinator?
    ) -> JournalCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: encrypt with the solo self-ECDH session; SoloBackfill re-encrypts + pushes at pairing.
        if p.pairingStatus == .solo {
            guard let session = SoloCrypto.soloSession(partnershipID: p.id) else { return nil }
            let soloName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
            return JournalCoordinator(
                modelContext: modelContext,
                gateway: SoloJournalGateway(),
                cryptoSession: session,
                myUserID: UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "",
                myDisplayName: soloName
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
        let gateway = LiveJournalGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        return JournalCoordinator(
            modelContext: modelContext,
            gateway: gateway,
            cryptoSession: mc.cryptoSessionPublic,
            myUserID: mc.myUserRecordNamePublic,
            myDisplayName: myName
        )
    }
}
