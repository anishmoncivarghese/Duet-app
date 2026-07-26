import CryptoKit
import Foundation
import OSLog
import Security

protocol KeychainStoring: Sendable {
    func setPrivateKey(_ key: Curve25519.KeyAgreement.PrivateKey) throws
    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey
    func setSharedKey(_ key: SymmetricKey, partnershipID: UUID) throws
    func sharedKey(partnershipID: UUID) throws -> SymmetricKey
    func deleteAll() throws
}

enum KeychainStoreError: Error, Equatable, Sendable { case notFound, unhandled(OSStatus) }

/// Production Keychain-backed store. iCloud-synchronizable so private keys + shared keys
/// survive device wipes (and so the NSE can read shared keys via the shared access group).
final class KeychainStore: KeychainStoring, @unchecked Sendable {
    // Team-prefixed keychain access group — registered in the provisioning profile and
    // explicitly listed in keychain-access-groups. iOS 26 tightened enforcement: the old
    // "group.com.anishvarghese.Duet" app-group identifier no longer works as a Keychain
    // access group without explicit entitlement listing, causing silent write/read failures.
    static let accessGroup = "65UF42MSBU.com.anishvarghese.Duet"
    private static let privateKeyLabel = "com.anishvarghese.Duet.messaging.privateKey"
    private static let sharedKeyLabelPrefix = "com.anishvarghese.Duet.messaging.sharedKey"

    func setPrivateKey(_ key: Curve25519.KeyAgreement.PrivateKey) throws {
        try storeData(key.rawRepresentation, label: Self.privateKeyLabel)
    }

    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        let data = try fetchData(label: Self.privateKeyLabel)
        return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
    }

    func setSharedKey(_ key: SymmetricKey, partnershipID: UUID) throws {
        let data = key.withUnsafeBytes { Data($0) }
        try storeData(data, label: Self.sharedKeyLabelPrefix)
    }

    func sharedKey(partnershipID: UUID) throws -> SymmetricKey {
        let data = try fetchData(label: Self.sharedKeyLabelPrefix)
        return SymmetricKey(data: data)
    }

    func deleteAll() throws {
        // Purge from both the current group AND the legacy group so that
        // stale keys written before build 154 (which changed the access group
        // from "group.com.anishvarghese.Duet" to the team-prefixed group) are
        // cleared on unpair. Without this, ensureKeypairAndStamp short-circuits
        // and the next re-pair still can't read the private key.
        for group in [Self.accessGroup, "group.com.anishvarghese.Duet"] {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccessGroup as String: group,
                kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
            ]
            SecItemDelete(query as CFDictionary)
        }
    }

    private func storeData(_ data: Data, label: String) throws {
        // CRITICAL: a generic-password item's UNIQUENESS is {account, service, accessGroup,
        // synchronizable} — NOT label. Earlier code set neither account nor service, so the
        // solo private key, the pairing private key, and the shared key all collapsed to ONE
        // primary key; the 2nd write of any of them returned errSecDuplicateItem (-25299).
        // Solo mode writes its key first (at launch), so the pairing write then collided
        // immediately — the App Store reviewer's crash. Fix: give every key a DISTINCT
        // kSecAttrAccount (its label) so their primary keys no longer collide.
        let matchQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: Self.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrAccount as String: label
        ]
        SecItemDelete(matchQuery as CFDictionary)
        // Also clear any legacy item written under this label WITHOUT an account (pre-fix
        // builds), so a re-pair migrates cleanly. Sync-agnostic; label-only query.
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: Self.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrLabel as String: label
        ] as CFDictionary)
        // Device-local (non-synchronizable): avoids iCloud Keychain edge cases on iOS 26
        // where synchronizable SecItemAdd can fail silently. The NSE runs on the same device.
        let addAttrs: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: Self.accessGroup,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
            kSecAttrAccount as String: label,
            kSecAttrLabel as String: label,
            kSecValueData as String: data
        ]
        var status = SecItemAdd(addAttrs as CFDictionary, nil)
        if status == errSecDuplicateItem {
            // A same-account residual survived the delete (e.g. an iCloud-Keychain
            // synchronizable copy). Overwrite its value in place rather than throwing.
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
            kSecAttrAccessGroup as String: Self.accessGroup,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrLabel as String: label,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status != errSecItemNotFound else { throw KeychainStoreError.notFound }
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainStoreError.unhandled(status)
        }
        return data
    }
}
