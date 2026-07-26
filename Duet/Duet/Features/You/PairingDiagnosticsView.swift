import SwiftUI
import UIKit
import UserNotifications

/// Read-only troubleshooting screen for the pairing name/role bug.
///
/// Shows the live `Partnership` field values on THIS phone plus the persistent
/// `🔑PAIR` diagnostic log (`PairDiagLog`), which survives app relaunches so a
/// pairing flow spanning multiple launches is fully captured. A "Copy" button
/// exports everything as plain text so a non-technical user can paste it into a
/// message instead of fishing through Console.app.
///
/// This view only READS — it never mutates pairing state. "Clear log" wipes the
/// diagnostic buffer only (not pairing). RETAINED intentionally through
/// dogfooding (decision 2026-06-08); remove during sub-project #15 Polish —
/// NOT at the sp/14 merge.
struct PairingDiagnosticsView: View {
    let partnership: Partnership?
    @Environment(MessagingCoordinator.self) private var messaging: MessagingCoordinator?
    @Environment(StepCoordinator.self) private var step: StepCoordinator?
    @Environment(CalendarCoordinator.self) private var calendar: CalendarCoordinator?
    @State private var logLines: [String] = []
    @State private var notifAuth = "checking…"

    var body: some View {
        List {
            Section("Messaging notifications · this phone") {
                field("Notifications allowed", notifAuth)
                field("My record name", (messaging?.myUserRecordNamePublic ?? "").isEmpty ? "EMPTY ⚠️" : (messaging?.myUserRecordNamePublic ?? ""))
                field("Zone subscription", messaging?.lastZoneSubscriptionStatus ?? "— no coordinator")
                field("Ping subscription", messaging?.lastPingSubscriptionStatus ?? "— no coordinator")
                field("Ping write (last send)", messaging?.lastPingWriteStatus ?? "— no coordinator")
                field("Ping listen slot (mine)", messaging?.pingMySlotPublic ?? "— no coordinator")
                field("Ping write slot (partner's)", messaging?.pingPartnerSlotPublic ?? "— no coordinator")
            }
            Section("Calendar notifications · this phone") {
                field("Ping subscription", calendar?.lastPingSubscriptionStatus ?? "— no coordinator")
                field("Ping listen slot (mine)", calendar?.pingMySlotPublic ?? "— no coordinator")
            }
            Section("Step sync · this phone") {
                if let step {
                    ForEach(step.diagnosticRows(), id: \.0) { row in
                        field(row.0, row.1)
                    }
                } else {
                    Text("— Step coordinator not built (open the Step Counter once).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Keychain · this phone") {
                field("Pairing private key", keychainState(.pairingPrivate))
                field("Shared key", keychainState(.pairingShared))
                field("Solo private key", keychainState(.soloPrivate))
            }
            Section("Partnership fields · this phone") {
                if let p = partnership {
                    fieldRows(p)
                } else {
                    Text("No partnership row on this phone.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("🔑PAIR log · persistent") {
                if logLines.isEmpty {
                    Text("No 🔑PAIR entries yet. Tap “Clear log”, do the full unpair → re-pair, then come back here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(logLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            Section {
                Button {
                    UIPasteboard.general.string = exportText
                } label: {
                    Label("Copy all diagnostics", systemImage: "doc.on.doc")
                }
                Button(role: .destructive) {
                    PairDiagLog.clear()
                    logLines = []
                } label: {
                    Label("Clear log", systemImage: "trash")
                }
            } footer: {
                Text("Tap Copy, then paste it into a support message. “Clear log” only wipes this diagnostic list — it does not change pairing.")
            }
        }
        .navigationTitle("Pairing diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { logLines = PairDiagLog.dump() }
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            notifAuth = switch settings.authorizationStatus {
            case .authorized: "✅ Yes"
            case .denied: "❌ DENIED — enable in Settings ▸ MyDuet ▸ Notifications"
            case .provisional: "Provisional (quiet)"
            case .notDetermined: "Not asked yet"
            case .ephemeral: "Ephemeral"
            @unknown default: "Unknown"
            }
        }
    }

    // MARK: - Field rows

    @ViewBuilder
    private func fieldRows(_ p: Partnership) -> some View {
        field("Status", p.pairingStatusRaw)
        field("iAmPartnerA", "\(p.iAmPartnerA)")
        field("A name (partnerA)", p.partnerADisplayName ?? "— nil")
        field("B name (partnerB)", p.partnerBDisplayName ?? "— nil")
        field("My public key", p.myPublicKey.isEmpty ? "MISSING" : "present")
        field("Partner public key", (p.partnerPublicKey ?? Data()).isEmpty ? "MISSING" : "present")
        field("Zone owner", p.partnerZoneOwnerName.isEmpty ? "—" : p.partnerZoneOwnerName)
        field("Pending handshake", p.pendingHandshakeKey.isEmpty ? "—" : "present")
    }

    // MARK: - Keychain health

    private enum KeychainSlot { case pairingPrivate, pairingShared, soloPrivate }

    /// Reads the real keychain to confirm the key material survived pairing — directly
    /// surfaces the errSecDuplicateItem(-25299) class of bug that blocked "Show my QR".
    private func keychainState(_ slot: KeychainSlot) -> String {
        do {
            switch slot {
            case .pairingPrivate: _ = try KeychainStore().privateKey()
            case .pairingShared: _ = try KeychainStore().sharedKey(partnershipID: UUID())
            case .soloPrivate: _ = try SoloKeychainStore().privateKey()
            }
            return "✅ readable"
        } catch let e as KeychainStoreError {
            switch e {
            case .notFound: return "— not set"
            case .unhandled(let s): return "⚠️ error \(s)"
            }
        } catch {
            return "⚠️ error"
        }
    }

    private func field(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    // MARK: - Export

    private var exportText: String {
        var lines: [String] = ["=== MyDuet pairing diagnostics ==="]
        lines.append("--- messaging notifications ---")
        lines.append("notificationsAllowed=\(notifAuth)")
        lines.append("myRecordName=\((messaging?.myUserRecordNamePublic ?? "").isEmpty ? "EMPTY" : (messaging?.myUserRecordNamePublic ?? ""))")
        lines.append("zoneSubscription=\(messaging?.lastZoneSubscriptionStatus ?? "nil")")
        lines.append("pingSubscription=\(messaging?.lastPingSubscriptionStatus ?? "nil")")
        lines.append("pingWrite=\(messaging?.lastPingWriteStatus ?? "nil")")
        lines.append("pingListenSlot=\(messaging?.pingMySlotPublic ?? "nil")")
        lines.append("pingWriteSlot=\(messaging?.pingPartnerSlotPublic ?? "nil")")
        lines.append("calendarPingSubscription=\(calendar?.lastPingSubscriptionStatus ?? "nil")")
        lines.append("--- step sync ---")
        if let step {
            for row in step.diagnosticRows() { lines.append("\(row.0)=\(row.1)") }
        } else {
            lines.append("(step coordinator not built)")
        }
        lines.append("--- keychain ---")
        lines.append("pairingPrivateKey=\(keychainState(.pairingPrivate))")
        lines.append("sharedKey=\(keychainState(.pairingShared))")
        lines.append("soloPrivateKey=\(keychainState(.soloPrivate))")
        if let p = partnership {
            lines.append("status=\(p.pairingStatusRaw)")
            lines.append("iAmPartnerA=\(p.iAmPartnerA)")
            lines.append("A(partnerA)=\(p.partnerADisplayName ?? "nil")")
            lines.append("B(partnerB)=\(p.partnerBDisplayName ?? "nil")")
            lines.append("myPublicKey=\(p.myPublicKey.isEmpty ? "MISSING" : "present")")
            lines.append("partnerPublicKey=\((p.partnerPublicKey ?? Data()).isEmpty ? "MISSING" : "present")")
            lines.append("zoneOwner=\(p.partnerZoneOwnerName.isEmpty ? "nil" : p.partnerZoneOwnerName)")
            lines.append("pendingHandshakeKey=\(p.pendingHandshakeKey.isEmpty ? "nil" : "present")")
        } else {
            lines.append("(no partnership row)")
        }
        lines.append("--- 🔑PAIR log (persistent) ---")
        lines.append(contentsOf: logLines.isEmpty ? ["(none captured)"] : logLines)
        return lines.joined(separator: "\n")
    }
}
