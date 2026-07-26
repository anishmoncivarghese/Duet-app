// Duet/Duet/App/SoloMode.swift
//
// Infrastructure that lets every solo-viable feature run WITHOUT a partner:
//
// - `SoloKeychainStore`: a self-contained KeychainStoring implementation under
//   solo-specific labels. Deliberately does NOT touch `KeychainStore`'s items, so
//   the pairing flow's key material is completely unaffected by solo usage.
// - `SoloCrypto`: builds a `MessageCryptoSession` from a solo Curve25519 key via
//   self-ECDH (my private key against my own public key) — Journal and Period
//   tracker encrypt locally with zero new crypto code. At pairing, rows are
//   re-encrypted with the couple's shared key and pushed (see SoloBackfill).
// - `Solo*Gateway`: no-op gateway implementations. Saves/deletes succeed silently
//   (the local SwiftData write already happened in the coordinator), fetches
//   return nothing. After pairing, `SoloBackfill` pushes all local rows through
//   the real Live gateways.
import CryptoKit
import Foundation
import Security

// MARK: - Solo Keychain

/// Keychain store for solo-mode key material. Same access group and accessibility
/// as `KeychainStore`, but distinct labels — pairing keys and solo keys never collide.
final class SoloKeychainStore: KeychainStoring, @unchecked Sendable {
    private static let privateKeyLabel = "com.anishvarghese.Duet.solo.privateKey"
    private static let sharedKeyLabel = "com.anishvarghese.Duet.solo.sharedKey"

    func setPrivateKey(_ key: Curve25519.KeyAgreement.PrivateKey) throws {
        try storeData(key.rawRepresentation, label: Self.privateKeyLabel)
    }

    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        let data = try fetchData(label: Self.privateKeyLabel)
        return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
    }

    func setSharedKey(_ key: SymmetricKey, partnershipID: UUID) throws {
        let data = key.withUnsafeBytes { Data($0) }
        try storeData(data, label: Self.sharedKeyLabel)
    }

    func sharedKey(partnershipID: UUID) throws -> SymmetricKey {
        let data = try fetchData(label: Self.sharedKeyLabel)
        return SymmetricKey(data: data)
    }

    func deleteAll() throws {
        for label in [Self.privateKeyLabel, Self.sharedKeyLabel] {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccessGroup as String: KeychainStore.accessGroup,
                kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
                kSecAttrLabel as String: label
            ]
            SecItemDelete(query as CFDictionary)
        }
    }

    private func storeData(_ data: Data, label: String) throws {
        // Distinct kSecAttrAccount per label so solo keys get their OWN primary key and never
        // collide with each other or with the pairing keys (see KeychainStore.storeData — a
        // generic-password's uniqueness is {account, service, accessGroup, synchronizable},
        // not label). Without this the solo key written at launch makes the pairing write
        // throw errSecDuplicateItem (-25299).
        let matchQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: KeychainStore.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrAccount as String: label
        ]
        SecItemDelete(matchQuery as CFDictionary)
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: KeychainStore.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrLabel as String: label
        ] as CFDictionary)
        let addAttrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: KeychainStore.accessGroup,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecAttrAccount as String: label,
            kSecAttrLabel as String: label,
            kSecValueData as String: data
        ]
        var status = SecItemAdd(addAttrs as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let updateStatus = SecItemUpdate(
                matchQuery as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            )
            if updateStatus == errSecSuccess {
                status = errSecSuccess
            } else {
                SecItemDelete(matchQuery as CFDictionary)
                status = SecItemAdd(addAttrs as CFDictionary, nil)
            }
        }
        guard status == errSecSuccess else { throw KeychainStoreError.unhandled(status) }
    }

    private func fetchData(label: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: KeychainStore.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrLabel as String: label,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            throw status == errSecItemNotFound
                ? KeychainStoreError.notFound
                : KeychainStoreError.unhandled(status)
        }
        return data
    }
}

// MARK: - Solo crypto session

enum SoloCrypto {
    /// Marker that this install ever ran in solo mode — gates the one-time
    /// post-pairing backfill so long-paired installs never run it.
    static let everSoloKey = "duet.solo.everUsedSoloMode"

    /// Loads (or creates on first use) the solo private key and returns a crypto
    /// session keyed by self-ECDH. Journal/Cycle use it exactly like the paired session.
    static func soloSession(partnershipID: UUID) -> MessageCryptoSession? {
        let keychain = SoloKeychainStore()
        let priv: Curve25519.KeyAgreement.PrivateKey
        if let existing = try? keychain.privateKey() {
            priv = existing
        } else {
            let fresh = Curve25519.KeyAgreement.PrivateKey()
            guard (try? keychain.setPrivateKey(fresh)) != nil else { return nil }
            priv = fresh
        }
        return MessageCryptoSession(
            myPrivateKey: priv,
            partnerPublicKey: priv.publicKey,
            partnershipID: partnershipID,
            keychain: keychain
        )
    }

    /// Solo session WITHOUT creating keys — nil when this device never wrote solo data.
    /// Used by the post-pairing migration.
    static func existingSoloSession(partnershipID: UUID) -> MessageCryptoSession? {
        let keychain = SoloKeychainStore()
        guard let priv = try? keychain.privateKey() else { return nil }
        return MessageCryptoSession(
            myPrivateKey: priv,
            partnerPublicKey: priv.publicKey,
            partnershipID: partnershipID,
            keychain: keychain
        )
    }
}

// MARK: - Solo gateways (local-only no-ops)

struct SoloChoresGateway: ChoresGateway {
    func saveChore(_ env: ChoreEnvelope) async throws {}
    func saveChoreInstance(_ env: ChoreInstanceEnvelope) async throws {}
    func savePointsEntry(_ env: PointsEntryEnvelope) async throws {}
    func saveNudgeEvent(_ env: NudgeEventEnvelope) async throws {}
    func fetchChanges(since: Data?) async throws -> ChoresZoneChanges {
        ChoresZoneChanges(chores: [], instances: [], pointsEntries: [], nudgeEvents: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloCalendarGateway: CalendarGateway {
    func saveEvent(_ env: CalendarEventEnvelope) async throws {}
    func deleteEvent(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> CalendarZoneChanges {
        CalendarZoneChanges(upserted: [], deletedIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloShoppingGateway: ShoppingGateway {
    func saveList(_ env: ShoppingListEnvelope) async throws {}
    func saveItem(_ env: ShoppingItemEnvelope) async throws {}
    func deleteList(id: UUID) async throws {}
    func deleteItem(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> ShoppingZoneChanges {
        ShoppingZoneChanges(upsertedLists: [], upsertedItems: [], deletedListIDs: [], deletedItemIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloExpensesGateway: ExpensesGateway {
    func saveExpense(_ env: ExpenseEnvelope) async throws {}
    func deleteExpense(id: UUID) async throws {}
    func saveBudget(_ env: BudgetEnvelope) async throws {}
    func saveRecurring(_ env: RecurringExpenseEnvelope) async throws {}
    func deleteRecurring(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> ExpenseChangesResult {
        ExpenseChangesResult(upsertedExpenses: [], deletedExpenseIDs: [], upsertedBudgets: [],
                             upsertedRecurring: [], deletedRecurringIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloJournalGateway: JournalGateway {
    func saveEntry(_ env: JournalEntryEnvelope) async throws {}
    func deleteEntry(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> JournalChangesResult {
        JournalChangesResult(upserted: [], deletedIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloRewardsGateway: RewardsGateway {
    func saveItem(_ env: RewardItemEnvelope) async throws {}
    func deleteItem(id: UUID) async throws {}
    func saveRedemption(_ env: RewardRedemptionEnvelope, fulfilling: Bool) async throws {}
    func fetchChanges(since: Data?) async throws -> RewardsChangesResult {
        RewardsChangesResult(items: [], redemptions: [], deletedItemIDs: [], deletedRedemptionIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloCycleGateway: CycleGateway {
    func saveEvent(_ env: CycleEventEnvelope) async throws {}
    func saveSettings(_ env: CycleSettingsEnvelope) async throws {}
    func deleteEvent(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> CycleChangesResult {
        CycleChangesResult(upsertedEvents: [], upsertedSettings: [], deletedIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloRulesGateway: RulesGateway {
    func saveRule(_ env: RuleEnvelope) async throws {}
    func saveVersion(_ env: RuleVersionEnvelope) async throws {}
    func saveVersionsAtomically(_ envs: [RuleVersionEnvelope]) async throws {}
    func deleteRule(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> RulesZoneChanges {
        RulesZoneChanges(rules: [], versions: [], newToken: nil)
    }
    func fetchVersion(id: UUID) async throws -> RuleVersionEnvelope? { nil }
    func ensureVersionSubscription() async throws {}
}

struct SoloFrictionGateway: FrictionGateway {
    func saveConflict(_ env: ConflictEnvelope, myUserID: String, resolving: Bool) async throws {}
    func deleteConflict(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> ConflictChangesResult {
        ConflictChangesResult(upserted: [], deletedIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}

struct SoloStepGateway: StepGateway {
    func saveEntry(_ env: StepEntryEnvelope) async throws {}
    func fetchChanges(since: Data?) async throws -> StepChangesResult {
        StepChangesResult(upserted: [], deletedIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws {}
}
